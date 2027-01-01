import Application
import Domain
import Infrastructure
import XCTest

let data = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
  ".build/data")
final class Tests: XCTestCase {
  func testMissingRomanVowelInSentence() throws {
    let engine = try Engine(data)
    let roman = try Roman(data.appendingPathComponent("roman.tsv"))
    for (raw, expected) in [
      ("tyttoshitataipo", "ちょっとしたタイポ"),
      ("tyttoshitataipohadounikashitekureru", "ちょっとしたタイポはどうにかしてくれる"),
      ("tyttotetsudattehoshii.", "ちょっと手伝ってほしい．"),
      ("chttoshitataipo", "ちょっとしたタイポ"),
    ] {
      let reading = roman.parse(raw, final: true)
      let r = engine.convert(reading)
      print("repair", reading, r.words.prefix(3))
      XCTAssertEqual(r.words.first, expected)
      XCTAssertTrue(r.words.contains(reading))
      XCTAssertEqual(r.lengths.reduce(0, +), reading.count)
    }
    for input in ["APIをつかう", "swiftでかく", "きょうはty", "ty"] {
      XCTAssertTrue(engine.convert(input).words.first?.contains(where: { $0.isASCII }) == true)
    }
  }
  func testDoubleNConsumesBothKeysBeforeVowels() throws {
    let roman = try Roman(data.appendingPathComponent("roman.tsv"))
    for (raw, expected) in [
      ("han", "はn"), ("hann", "はん"), ("hanne", "はんえ"), ("hannei", "はんえい"),
      ("hannnei", "はんねい"), ("konnichiha", "こんいちは"), ("konnnichiha", "こんにちは"),
      ("sinnya", "しんや"), ("han'ei", "はんえい"),
      ("kanna", "かんあ"), ("kannna", "かんな"), ("genninn", "げんいん"),
    ] {
      XCTAssertEqual(roman.parse(raw), expected, raw)
    }
    XCTAssertEqual(roman.parse("han", final: true), "はん")
    let result = try Engine(data).convert(roman.parse("hannei", final: true))
    XCTAssertTrue(result.words.prefix(5).contains("反映"))
  }

  func testRoman() throws {
    let r = try Roman(data.appendingPathComponent("roman.tsv"))
    for (k, v) in [
      "kanji": "かんじ", "nn": "ん", "n": "n", "ny": "ny", "gakkou": "がっこう", "konnnichiha": "こんにちは",
      "int a": "いんt あ", "maccha": "まっちゃ",
    ] {
      XCTAssertEqual(r.parse(k), v, k)
    }
    XCTAssertEqual(r.parse("hon", final: true), "ほん")
  }
  func testFullWidthPunctuationBeforeAndAfterConversion() throws {
    let roman = try Roman(data.appendingPathComponent("roman.tsv"))
    let model = try Engine(data)
    XCTAssertEqual(roman.parse(",.?!()"), "，．？！（）")
    XCTAssertEqual(roman.parse("a!?(i)"), "あ！？（い）")
    XCTAssertEqual(roman.parse(":#%&/"), "：＃％＆・")
    XCTAssertEqual(roman.parse("/"), "・")
    XCTAssertEqual(roman.parse("z/"), "・")
    XCTAssertEqual(roman.parse("a/i", final: true), "あ・い")
    XCTAssertEqual(roman.parse("ra-men[]"), "らーめん「」")
    XCTAssertEqual(model.convert("？！（）").words.first, "？！（）")
    XCTAssertTrue(model.convert("ほんとう？！").words.allSatisfy { $0.hasSuffix("？！") })
    XCTAssertEqual(roman.parse("nihon."), "にほん．")
    let reading = roman.parse("kyouha,iitenkidesu.", final: true)
    XCTAssertEqual(reading, "きょうは，いいてんきです．")
    let converted = model.convert(reading)
    XCTAssertEqual(converted.lengths.reduce(0, +), reading.count)
    XCTAssertTrue(converted.words.contains("今日は，いい天気です．"), "\(converted.words.prefix(5))")
    for word in converted.words {
      XCTAssertEqual(word.filter { "，．、。".contains($0) }, "，．")
    }
    for mark in ["，", "．"] { XCTAssertEqual(model.convert(mark).words.first, mark) }
  }
  func testEngine() throws {
    let engine = try Engine(data)
    for (k, v) in [
      ("きょうはいいてんきです", "今日はいい天気です"), ("にほんご", "日本語"), ("かんじ", "漢字"), ("いんたーふぇいす", "インターフェイス"),
      ("はし", "橋"),
    ] {
      let start = Date()
      let r = engine.convert(k)
      print(k, r.words.prefix(5), r.lengths, Date().timeIntervalSince(start) * 1000)
      XCTAssertTrue(r.words.contains(v))
      XCTAssertEqual(r.lengths.reduce(0, +), k.count)
    }
  }
}

final class CompositionTests: XCTestCase {
  func testTabVisitsAllRangesAndKeepsOtherChoices() {
    var c = Composition()
    c.insert("kyouhaiitenki")
    c.start(
      Segment("きょうはいいてんき", ["今日はいい天気"]), lengths: [3, 1, 2, 3],
      paths: ["今日はいい天気": [(3, "今日"), (1, "は"), (2, "いい"), (3, "天気")]])
    var calls = [String]()
    func resolve(_ key: String, _ prefix: String) -> Segment {
      calls.append(prefix + "|" + key)
      return Segment(key, key == "いい" ? ["良い", "いい"] : [key])
    }
    c.move(1, resize: false, resolve: resolve)
    XCTAssertEqual(calls, ["今日|は"])
    XCTAssertEqual(c.surface, "今日はいい天気")
    c.move(1, resize: false, resolve: resolve)
    c.cycle(1)
    XCTAssertEqual(c.surface, "今日は良い天気")
    c.move(1, resize: false, resolve: resolve)
    XCTAssertEqual(calls.last, "今日は良い|てんき")
    c.move(1, resize: false, resolve: resolve)
    XCTAssertEqual(c.active?.key, "きょう")
    c.move(1, resize: true, resolve: resolve)
    XCTAssertEqual(c.parts.map(\.key), ["きょうは", "いい", "てんき"])
    c.move(1, resize: false, resolve: resolve)
    XCTAssertEqual(c.active?.value, "良い")
    c.move(-1, resize: false, resolve: resolve)
    c.move(-1, resize: false, resolve: resolve)
    XCTAssertEqual(c.active?.key, "てんき")
  }

  func testBoundaryMovesOneKanaAndPreservesUnrelatedRanges() {
    var c = Composition()
    c.insert("kyouhaiitenki")
    c.start(
      Segment("きょうはいいてんき", ["今日はいい天気"]), lengths: [3, 1, 2, 3],
      paths: ["今日はいい天気": [(3, "今日"), (1, "は"), (2, "いい"), (3, "天気")]])
    func resolve(_ key: String, _ context: String) -> Segment { Segment(key, [key]) }
    c.move(-1, resize: false, resolve: resolve)
    c.move(-1, resize: true, resolve: resolve)
    XCTAssertEqual(c.parts.map(\.key), ["きょう", "は", "いい", "てん", "き"])
    c.move(1, resize: true, resolve: resolve)
    c.move(1, resize: true, resolve: resolve)
    XCTAssertEqual(c.active?.key, "てんき")
    c.move(1, resize: false, resolve: resolve)
    for key in ["きょ", "き", "き", "きょ", "きょう"] {
      c.move(c.active!.key.count >= key.count ? -1 : 1, resize: true, resolve: resolve)
      XCTAssertEqual(c.active?.key, key)
      XCTAssertEqual(c.parts.map(\.key).joined(), "きょうはいいてんき")
      XCTAssertEqual(c.parts.last?.value, "てんき")
    }
  }

  func testTabUsesSelectedSpellingAndFallsBackToAlignedWords() {
    for (steps, expected) in [(0, "今日は良い天気"), (1, "今日は良い天気"), (2, "今日はいい天気")] {
      var c = Composition()
      c.insert("kyouhaiitenki")
      c.start(
        Segment("きょうはいいてんき", ["きょうはイイ天気", "今日は良い天気", "今日はいい天気"]),
        lengths: [3, 1, 5],
        paths: [
          "今日は良い天気": [(3, "今日"), (1, "は"), (2, "良い"), (3, "天気")],
          "今日はいい天気": [(4, "今日は"), (2, "いい"), (3, "天気")],
        ])
      c.cycle(steps)
      var calls = 0
      c.move(1, resize: false) { key, _ in
        calls += 1
        return Segment(key, [key])
      }
      XCTAssertEqual(calls, 1)
      XCTAssertEqual(c.surface, expected)
      XCTAssertEqual(c.active?.key, steps == 2 ? "いい" : "は")
    }
  }

  func testResizeAndNavigate() {
    var c = Composition()
    c.insert("nihongo")
    c.start(Segment("にほんご", ["日本語"]), lengths: [3, 1])
    func resolve(_ key: String, _ context: String) -> Segment { Segment(key, [key]) }
    c.move(1, resize: false, resolve: resolve)
    XCTAssertEqual(c.active?.key, "ご")
    c.move(-1, resize: false, resolve: resolve)
    c.move(-1, resize: true, resolve: resolve)
    XCTAssertEqual(c.parts.map(\.key), ["にほ", "んご"])
    c.move(1, resize: true, resolve: resolve)
    XCTAssertEqual(c.surface, "にほんご")
    c.cancel()
    c.move(-1, resize: false, resolve: resolve)
    c.erase(forward: false)
    c.insert("k")
    XCTAssertEqual(c.raw, "nihonko")
  }
  func testHistory() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let h = History(url)
    h.update("はし", "橋")
    h.flush()
    let other = History(url)
    XCTAssertEqual(other.ranked("はし", ["箸", "橋"]), ["橋", "箸"])
    other.update("はし", "橋", remove: true)
    other.flush()
    XCTAssertEqual(History(url).ranked("はし", ["箸"]), ["箸"])
  }
}

final class SessionTests: XCTestCase {
  func testLearningAndCorrection() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let history = History(dir.appendingPathComponent("history.zst"))
    let engine = try Engine(data)
    let session = Session(
      try Roman(data.appendingPathComponent("roman.tsv")), history, ConversionService { engine })
    session.insert("nihonxgo")
    session.convert("")
    XCTAssertTrue(session.state.active!.choices.contains("日本語"))
    session.cancel()
    XCTAssertEqual(session.displayed, "にほんxご")
    session.reset()
    session.insert("hashi")
    session.convert("")
    let i = try XCTUnwrap(session.state.active?.choices.firstIndex(of: "箸"))
    XCTAssertTrue(session.select(i + 1))
    XCTAssertEqual(session.commit(), "箸")
    session.insert("hashi")
    session.convert("")
    XCTAssertEqual(session.displayed, "箸")
    session.forget()
    XCTAssertNotEqual(session.displayed, "箸")
    history.flush()
  }
}

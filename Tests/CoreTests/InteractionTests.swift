import Application
import Domain
import Infrastructure
import XCTest

private final class MemoryHistory: LearningRepository {
  var memory = Learning()
  func ranked(_ key: String, _ candidates: [String]) -> [String] {
    memory.ranked(key, candidates)
  }
  func update(_ key: String, _ word: String, remove: Bool) {
    memory.update(key, word, remove: remove)
  }
}

private final class Stub: Converter {
  let gate = DispatchSemaphore(value: 0)
  let began = DispatchSemaphore(value: 0)
  let pause: Bool
  private(set) var calls = [String]()
  init(_ pause: Bool = false) { self.pause = pause }
  func convert(_ reading: String, before: String) -> ResultSet {
    if reading == "はし" {
      calls.append(before)
      if pause {
        began.signal()
        _ = gate.wait(timeout: .now() + 3)
      }
      return ResultSet(words: ["橋", "箸", "端"], lengths: [2])
    }
    return ResultSet(words: [reading], lengths: [reading.count])
  }
}

final class InteractionTests: XCTestCase {
  private func session(_ engine: Stub = Stub()) throws -> Session {
    Session(
      try Roman(data.appendingPathComponent("roman.tsv")), MemoryHistory(),
      ConversionService { engine })
  }

  func testPartialConversionWithRealDictionaryAndReopen() throws {
    let model = try Engine(data)
    let s = Session(
      try Roman(data.appendingPathComponent("roman.tsv")), MemoryHistory(),
      ConversionService { model })
    s.insert("kyouhaiitenkidesu")
    s.convert("")
    let sentence = s.displayed
    s.move(1, resize: false, context: "")
    let keys = s.state.parts.map(\.key)
    XCTAssertGreaterThan(keys.count, 2)
    XCTAssertEqual(keys.joined(), "きょうはいいてんきです")
    XCTAssertEqual(s.displayed, sentence)
    let committed = s.commit()
    XCTAssertTrue(s.reopen())
    XCTAssertEqual(s.displayed, committed)
    XCTAssertEqual(s.state.active?.key, keys.last)
    XCTAssertGreaterThan(s.state.active!.choices.count, 1)
    XCTAssertEqual(s.restore(), committed)
  }

  func testShiftLeftFromReadingStartsFineConversion() throws {
    let s = try session()
    s.insert("kyou")
    s.move(-1, resize: true, context: "")
    XCTAssertEqual(s.state.parts.map(\.key), ["きょ", "う"])
    s.move(-1, resize: true, context: "")
    XCTAssertEqual(s.state.parts.map(\.key), ["き", "ょう"])
    s.cancel()
    XCTAssertEqual(s.displayed, "きょう")
  }

  func testBackspaceRemovesVisibleKanaNotOneRomanKey() throws {
    let s = try session()
    for (raw, steps) in [
      ("tesuto", ["てす", "て", ""]),
      ("shi", [""]),
      ("kya", ["き", ""]),
      ("gakkou", ["がっこ", "がっ", "が", ""]),
      ("hannei", ["はんえ", "はん", "は", ""]),
      ("konnnichiha", ["こんにち", "こんに", "こん", "こ", ""]),
      ("tesut", ["てす", "て", ""]),
      ("tesuto!", ["てすと", "てす", "て", ""]),
    ] {
      s.insert(raw)
      for expected in steps {
        s.erase(forward: false)
        XCTAssertEqual(s.displayed, expected, raw)
      }
      s.reset()
    }
  }
  func testForwardDeleteAndCursorFollowDisplayedCharacters() throws {
    let s = try session()
    s.insert("tesuto")
    s.move(-1, resize: false, context: "")
    XCTAssertEqual(s.caret, 2)
    s.erase(forward: true)
    XCTAssertEqual(s.displayed, "てす")
    s.move(-1, resize: false, context: "")
    s.erase(forward: false)
    XCTAssertEqual(s.displayed, "す")
    s.reset()
    s.insert("kya")
    s.move(-1, resize: false, context: "")
    XCTAssertEqual(s.caret, 1)
    XCTAssertEqual(s.displayed, "きゃ")
    s.erase(forward: true)
    XCTAssertEqual(s.displayed, "き")
  }
  func testBackspaceDuringConversionRestoresReadingThenDeletesKana() throws {
    let s = try session()
    s.insert("tesuto")
    s.convert("")
    s.erase(forward: false)
    XCTAssertEqual(s.displayed, "てすと")
    s.erase(forward: false)
    XCTAssertEqual(s.displayed, "てす")
  }

  func testContextSurvivesConsecutiveTerminalCommitsOnly() {
    var context = LeftContext()
    context.record(before: "", value: "机", caret: 0)
    let desk = context.resolve(document: nil, caret: 0, sameClient: true)
    XCTAssertEqual(desk, "机")
    context.record(before: desk, value: "の", caret: 0)
    XCTAssertEqual(context.resolve(document: "", caret: 0, sameClient: true), "机の")
    XCTAssertEqual(
      context.resolve(document: nil, caret: 0, sameClient: false, hasSelection: true), "")
    XCTAssertEqual(context.resolve(document: nil, caret: 6, sameClient: true), "")
    XCTAssertEqual(context.resolve(document: "前の行\n食卓の", caret: 0, sameClient: true), "食卓の")
    XCTAssertEqual(context.resolve(document: "机の\n", caret: 0, sameClient: true), "")
  }

  func testTerminalCommitAndPreviewAcrossProxyChange() throws {
    let history = MemoryHistory()
    history.update("はし", "箸", remove: false)
    history.update("はし", "橋", remove: false)
    let model = try Engine(data)
    let s = Session(
      try Roman(data.appendingPathComponent("roman.tsv")), history, ConversionService { model })
    var context = LeftContext()
    s.insert("tsukueno")
    s.convert("")
    context.record(before: "", value: s.commit(), caret: 0)
    for pos: Int? in [nil, 0] {
      let left = context.resolve(document: nil, caret: pos, sameClient: false)
      XCTAssertEqual(left, "机の")
      s.insert("hashi")
      let ready = expectation(description: "terminal preview")
      s.predict(left) { rows in
        XCTAssertEqual(rows.first, "端")
        ready.fulfill()
      }
      wait(for: [ready], timeout: 3)
      s.convert(left)
      XCTAssertEqual(s.displayed, "端")
      s.reset()
    }
    context.record(before: "", value: "机の", caret: 12)
    XCTAssertEqual(context.resolve(document: nil, caret: 12, sameClient: false), "")
    context = LeftContext()
    XCTAssertEqual(context.resolve(document: nil, caret: 0, sameClient: false), "")
  }

  func testRealModelContextBeatsUnrelatedHistory() throws {
    let history = MemoryHistory()
    history.update("はし", "箸", remove: false)
    let model = try Engine(data)
    let s = Session(
      try Roman(data.appendingPathComponent("roman.tsv")), history, ConversionService { model })
    for (context, expected) in [("机の", "端"), ("川に架かる", "橋"), ("食卓の", "箸")] {
      s.insert("hashi")
      let ready = expectation(description: context)
      s.predict(context) { rows in
        XCTAssertEqual(rows.first, expected)
        XCTAssertLessThanOrEqual(rows.count, 5)
        ready.fulfill()
      }
      wait(for: [ready], timeout: 3)
      s.convert(context)
      XCTAssertEqual(s.commit(), expected)
    }
    s.insert("hashi")
    s.convert("机の")
    XCTAssertEqual(s.displayed, "端")
  }

  func testPreviewLimitsOnlyTheUnselectedList() throws {
    struct Many: Converter {
      func convert(_ reading: String, before: String) -> ResultSet {
        ResultSet(words: (1...12).map { "候補\($0)" }, lengths: [reading.count])
      }
    }
    let s = Session(
      try Roman(data.appendingPathComponent("roman.tsv")), MemoryHistory(),
      ConversionService { Many() })
    s.insert("kana")
    let ready = expectation(description: "five suggestions")
    s.predict("") { rows in
      XCTAssertEqual(rows, ["候補1", "候補2", "候補3", "候補4", "候補5"])
      ready.fulfill()
    }
    wait(for: [ready], timeout: 2)
    s.convert("")
    XCTAssertEqual(s.state.active?.choices.count, 12)
    XCTAssertTrue(s.select(9))
    s.convert("")
    XCTAssertEqual(s.displayed, "候補10")
    XCTAssertTrue(s.select(3))
    XCTAssertEqual(s.displayed, "候補12")
  }

  func testPreviewSpaceAndWrap() throws {
    let s = try session()
    s.insert("hashi")
    let done = expectation(description: "preview")
    s.predict("川の") { choices in
      XCTAssertTrue(Thread.isMainThread)
      XCTAssertEqual(choices, ["橋", "箸", "端"])
      XCTAssertNil(s.state.active)
      XCTAssertEqual(s.displayed, "はし")
      done.fulfill()
    }
    wait(for: [done], timeout: 2)
    s.convert("川の")
    XCTAssertEqual(s.displayed, "橋")
    s.convert("")
    XCTAssertEqual(s.displayed, "箸")
    s.convert("")
    XCTAssertEqual(s.displayed, "端")
    s.convert("")
    XCTAssertEqual(s.displayed, "橋")
    s.cancel()
    XCTAssertEqual(s.displayed, "はし")
  }

  func testSpaceUsesInFlightPreviewAndPreservesFollowingRaw() throws {
    let engine = Stub(true)
    let s = try session(engine)
    s.insert("hashi")
    s.predict("川の") { _ in XCTFail("promoted preview must not redraw") }
    XCTAssertEqual(engine.began.wait(timeout: .now() + 2), .success)
    let ready = expectation(description: "converted")
    s.request("川の") {
      XCTAssertEqual(s.commit(), "橋")
      XCTAssertEqual(s.state.raw, "wotukau")
      XCTAssertEqual(s.displayed, "をつかう")
      ready.fulfill()
    }
    s.typeAhead("wotukau")
    XCTAssertEqual(s.displayed, "はしをつかう")
    engine.gate.signal()
    wait(for: [ready], timeout: 2)
    XCTAssertEqual(engine.calls, ["川の"])
  }

  func testSecondSpaceDuringInferenceAdvancesOnce() throws {
    let engine = Stub(true)
    let s = try session(engine)
    s.insert("hashi")
    let done = expectation(description: "second candidate")
    s.request("") {
      XCTAssertEqual(s.displayed, "箸")
      XCTAssertEqual(s.state.active?.index, 1)
      done.fulfill()
    }
    s.stepWhileWaiting(1)
    engine.gate.signal()
    wait(for: [done], timeout: 2)
  }

  func testLateResultsCannotMutateNewEditOrNewContext() throws {
    let engine = Stub(true)
    let s = try session(engine)
    s.insert("hashi")
    s.request("川の") { XCTFail("stale conversion") }
    XCTAssertEqual(engine.began.wait(timeout: .now() + 2), .success)
    s.reset()
    s.insert("hashi")
    engine.gate.signal()
    let ready = expectation(description: "second edit")
    s.predict("食卓の") { _ in ready.fulfill() }
    engine.gate.signal()
    wait(for: [ready], timeout: 2)
    XCTAssertEqual(engine.calls, ["川の", "食卓の"])
    XCTAssertEqual(s.displayed, "はし")
    XCTAssertFalse(s.state.converting)
  }

  func testReopenAndRestoreWithUnfinishedSuffix() throws {
    let s = try session()
    s.insert("hashi")
    s.convert("川の")
    XCTAssertEqual(s.commit(), "橋")
    s.insert("wotuk")
    XCTAssertTrue(s.reopen())
    XCTAssertEqual(s.displayed, "橋をつk")
    s.convert("")
    XCTAssertEqual(s.displayed, "箸をつk")
    XCTAssertEqual(s.restore(), "橋")
    XCTAssertEqual(s.state.raw, "wotuk")
    XCTAssertTrue(s.reopen())
    s.convert("")
    XCTAssertEqual(s.commit(), "箸")
    XCTAssertEqual(s.state.raw, "wotuk")
    XCTAssertEqual(s.previous, "箸")
    s.reset()
    XCTAssertFalse(s.reopen())
  }

  func testContextPreferenceBeatsGlobalHistoryAndCanBeForgotten() throws {
    let s = try session()
    s.insert("hashi")
    s.convert("川の")
    _ = s.commit()
    s.insert("hashi")
    s.convert("食卓の")
    s.convert("")
    XCTAssertEqual(s.commit(), "箸")
    s.insert("hashi")
    s.convert("川の")
    XCTAssertEqual(s.displayed, "橋")
    s.forget()
    XCTAssertEqual(s.displayed, "箸")
  }
}

extension InteractionTests {
  func testLatinPanelStaysAtRunStartWhileTypingAndEditing() throws {
    let s = try session()
    s.beginLatin()
    XCTAssertEqual(s.literalStart, 0)
    s.insert("Git")
    XCTAssertEqual(s.literalStart, 0)
    s.endLatin(space: false)
    s.insert("aaa")
    s.beginLatin()
    XCTAssertEqual(s.literalStart, "Gitあああ".utf16.count)
    s.insert("Hub")
    s.move(-1, resize: false, context: "")
    s.erase(forward: false)
    XCTAssertEqual(s.literalStart, "Gitあああ".utf16.count)
    XCTAssertEqual(s.caret, 7)
    XCTAssertEqual(s.displayed, "GitあああHb")
  }

  func testLatinPanelAfterConvertedTextUsesSurfaceLength() throws {
    let s = try session()
    s.insert("hashi")
    s.convert("")
    s.beginLatin()
    s.insert("API")
    XCTAssertEqual(s.displayed, "橋API")
    XCTAssertEqual(s.literalStart, 1)
  }

  func testLatinSpaceTabAndCommit() throws {
    let s = try session()
    s.insert("kono")
    s.beginLatin()
    s.insert("Swift")
    XCTAssertEqual(s.displayed, "このSwift")
    s.endLatin(space: true)
    XCTAssertFalse(s.latin)
    s.insert("de")
    XCTAssertEqual(s.displayed, "このSwift で")
    s.beginLatin()
    s.insert("github.com/v1?x=2&y=3")
    s.endLatin(space: false)
    s.insert("wo")
    XCTAssertEqual(s.commit(), "このSwift でgithub.com/v1?x=2&y=3を")
    XCTAssertFalse(s.mixed)
    XCTAssertNil(s.previous)
  }

  func testLatinCancelRestoresConversionAndOnlyKanaIsLearned() throws {
    let h = MemoryHistory()
    let s = Session(
      try Roman(data.appendingPathComponent("roman.tsv")), h, ConversionService { Stub() })
    s.insert("hashi")
    s.convert("")
    s.convert("")
    s.beginLatin()
    s.insert("ignored")
    s.cancel()
    XCTAssertEqual(s.displayed, "箸")
    XCTAssertEqual(s.state.active?.index, 1)
    s.beginLatin()
    s.insert("API")
    XCTAssertEqual(h.ranked("はし", []), [])
    XCTAssertEqual(s.commit(), "箸API")
    XCTAssertEqual(h.ranked("はし", []), ["箸"])
    XCTAssertEqual(h.ranked("API", []), [])
    XCTAssertFalse(s.latin)
  }

  func testLatinInMiddleAndBackspace() throws {
    let s = try session()
    s.insert("konode")
    s.move(-1, resize: false, context: "")
    s.beginLatin()
    s.insert("Swft")
    s.move(-1, resize: false, context: "")
    s.move(-1, resize: false, context: "")
    s.insert("i")
    XCTAssertEqual(s.displayed, "このSwiftで")
    XCTAssertEqual(s.literalStart, 2)
    XCTAssertEqual(s.caret, 5)
    s.cancel()
    XCTAssertEqual(s.displayed, "こので")
    XCTAssertEqual(s.caret, 2)
    s.beginLatin()
    s.insert("x")
    s.endLatin(space: true)
    s.erase(forward: false)
    XCTAssertEqual(s.displayed, "このxで")
    s.erase(forward: false)
    XCTAssertFalse(s.mixed)
    XCTAssertEqual(s.commit(), "こので")
  }

  func testLatinIsNotConvertedOrCorrected() throws {
    let engine = Stub()
    let s = try session(engine)
    s.beginLatin()
    s.insert("ty")
    s.endLatin(space: false)
    s.insert("hashi")
    s.convert("")
    XCTAssertEqual(engine.calls, ["ty"])
    XCTAssertEqual(s.commit(), "ty橋")
    s.beginLatin()
    s.insert("C++")
    s.reset()
    XCTAssertFalse(s.mixed)
    XCTAssertEqual(s.displayed, "")
  }

  func testShiftTapRejectsChordAndHold() {
    var t = ShiftTap()
    XCTAssertFalse(t.changed(key: 56, down: true, time: 1))
    XCTAssertTrue(t.changed(key: 56, down: false, time: 1.1))
    XCTAssertFalse(t.changed(key: 60, down: true, time: 2))
    t.cancel()
    XCTAssertFalse(t.changed(key: 60, down: false, time: 2.1))
    XCTAssertFalse(t.changed(key: 56, down: true, time: 3))
    XCTAssertFalse(t.changed(key: 56, down: false, time: 4))
  }
}

extension InteractionTests {
  func testSlackEmojiAliasesAndSequences() throws {
    let catalog = try EmojiCatalog(file: data.appendingPathComponent("emoji.tsv"))
    for (name, value) in [
      ("smile", "😄"), ("thumbsup", "👍"), ("+1", "👍"), ("-1", "👎"), ("heart", "❤️"),
      ("flag-jp", "🇯🇵"), ("jp", "🇯🇵"), ("female-technologist", "👩‍💻"),
      ("100", "💯"), ("white_check_mark", "✅"), ("TADA", "🎉"), ("thinking_face", "🤔"),
    ] {
      let s = try session()
      s.beginEmoji()
      s.editEmoji(name, catalog: catalog)
      XCTAssertEqual(s.emoji?.choices.first?.value, value, name)
      s.finishEmoji()
      XCTAssertEqual(s.displayed, value)
      XCTAssertEqual(s.caret, value.utf16.count)
      XCTAssertFalse(s.latin)
      XCTAssertEqual(s.commit(), value)
    }
  }

  func testEmojiCompletionCancellationAndJapanese() throws {
    let catalog = try EmojiCatalog(file: data.appendingPathComponent("emoji.tsv"))
    let s = try session()
    s.insert("hashi")
    s.convert("")
    s.convert("")
    s.beginEmoji()
    s.editEmoji("smi", catalog: catalog)
    XCTAssertEqual(s.displayed, "箸:smi")
    XCTAssertEqual(s.emoji?.choices.count, 5)
    s.cancelEmoji()
    XCTAssertEqual(s.state.active?.index, 1)
    s.beginEmoji()
    s.editEmoji("smi", catalog: catalog)
    s.stepEmoji(1)
    s.stepEmoji(1)
    let selected = try XCTUnwrap(s.emoji?.choices[1].value)
    s.finishEmoji(pick: true)
    s.insert("desu")
    XCTAssertEqual(s.commit(), "箸" + selected + "です")
    XCTAssertNil(s.emoji)
  }

  func testEmojiPunctuationUnknownAndABC() throws {
    let catalog = try EmojiCatalog(file: data.appendingPathComponent("emoji.tsv"))
    let s = try session()
    s.insert("rei")
    s.beginEmoji()
    XCTAssertEqual(s.commit(), "れい：")
    s.beginEmoji()
    s.editEmoji("not_a_real_emoji", catalog: catalog)
    s.finishEmoji()
    XCTAssertEqual(s.commit(), ":not_a_real_emoji:")
    s.beginLatin()
    s.insert("GitHub")
    s.beginEmoji()
    s.editEmoji("rocket", catalog: catalog)
    s.finishEmoji()
    XCTAssertTrue(s.latin)
    XCTAssertEqual(s.caret, 8)
    s.erase(forward: false)
    XCTAssertEqual(s.commit(), "GitHub")
  }

  func testAdjacentEmojiAndBackspace() throws {
    let catalog = try EmojiCatalog(file: data.appendingPathComponent("emoji.tsv"))
    let s = try session()
    s.insert("ii")
    for name in ["+1", "heart"] {
      s.beginEmoji()
      s.editEmoji(name, catalog: catalog)
      s.finishEmoji()
    }
    XCTAssertEqual(s.displayed, "いい👍❤️")
    s.erase(forward: false)
    XCTAssertEqual(s.displayed, "いい👍")
    s.erase(forward: false)
    XCTAssertEqual(s.displayed, "いい")
  }
}

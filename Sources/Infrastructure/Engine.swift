import Application
// Confined to the conversion queue. SQLite and ZenzInfer reuse state across keys.
import Domain
import Foundation
import SQLite3
import ZenzInfer

public final class Engine: Converter {
  private let model: ZenzEngine
  private var db: OpaquePointer?
  private var query: OpaquePointer?
  private let matrix: Data
  private let roman: Roman
  public init(_ dir: URL) throws {
    roman = try Roman(dir.appendingPathComponent("roman.tsv"))
    model = try ZenzEngine(modelPath: dir.appendingPathComponent("model.gguf").path)
    matrix = try Data(contentsOf: dir.appendingPathComponent("costs.bin"), options: .alwaysMapped)
    guard
      sqlite3_open_v2(dir.appendingPathComponent("lex.db").path, &db, SQLITE_OPEN_READONLY, nil)
        == SQLITE_OK,
      sqlite3_prepare_v2(
        db, "SELECT l,r,c,v FROM lex WHERE k=? ORDER BY c LIMIT 96", -1, &query, nil) == SQLITE_OK
    else { throw CocoaError(.fileReadCorruptFile) }
  }
  deinit {
    sqlite3_finalize(query)
    sqlite3_close(db)
  }
  struct Path {
    let cost: Int, right: Int
    let pieces: WordPath
    var value: String { pieces.map(\.word).joined() }
  }
  private struct Entry {
    let left: Int, right: Int, cost: Int, value: String
  }
  private var lexicon = [String: [Entry]]()
  private func entries(_ key: String) -> [Entry] {
    if let hit = lexicon[key] { return hit }
    sqlite3_reset(query)
    sqlite3_bind_text(query, 1, key, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    var rows = [Entry]()
    while sqlite3_step(query) == SQLITE_ROW {
      rows.append(
        Entry(
          left: Int(sqlite3_column_int(query, 0)), right: Int(sqlite3_column_int(query, 1)),
          cost: Int(sqlite3_column_int(query, 2)),
          value: String(cString: sqlite3_column_text(query, 3))))
    }
    if lexicon.count >= 4096 { lexicon.removeAll(keepingCapacity: true) }
    lexicon[key] = rows
    return rows
  }
  private func lattice(_ input: String, cancelled: () -> Bool) -> [Path] {
    let chars = Array(input)
    var states = Array(repeating: [Path](), count: chars.count + 1)
    states[0] = [Path(cost: 0, right: 0, pieces: [])]
    return matrix.withUnsafeBytes { bytes in
      let m = bytes.bindMemory(to: UInt16.self)
      let size = Int(m[0])
      func transition(_ r: Int, _ l: Int) -> Int { Int(m[1 + r * size + l]) }
      for i in chars.indices {
        if cancelled() { return [] }
        let beam = states[i].sorted { $0.cost < $1.cost }.prefix(12)
        func extend(_ n: Int, _ l: Int, _ r: Int, _ cost: Int, _ word: String) {
          for prev in beam {
            states[i + n].append(
              Path(
                cost: prev.cost + cost + transition(prev.right, l), right: r,
                pieces: prev.pieces + [(n, word)]))
          }
        }
        extend(1, 0, 0, 13000, String(chars[i]))
        var key = ""
        for j in i..<min(i + 24, chars.count) {
          key.append(chars[j])
          for e in entries(key).prefix(key == input ? 96 : 10) {
            extend(j - i + 1, e.left, e.right, e.cost, e.value)
          }
        }
      }
      return states.last!.sorted {
        $0.cost + transition($0.right, 0) < $1.cost + transition($1.right, 0)
      }
    }
  }

  // Only consider one broken syllable followed by kana. A dictionary entry
  // must cover both the repair and neighbouring kana, never just the repair.
  private func repaired(_ input: String, cancelled: () -> Bool) -> String? {
    let chars = Array(input)
    guard let start = chars.firstIndex(where: { $0.isASCII && $0.isLetter }) else { return nil }
    let fragment = String(chars[start...].prefix { "bcdfghjklmpqrstvwxyz".contains($0) })
    let end = start + fragment.count
    guard (1...2).contains(fragment.count), end < chars.count,
      ("ぁ"..."ゖ").contains(chars[end]),
      !chars[end...].contains(where: { $0.isASCII && $0.isLetter })
    else { return nil }
    var best: (cost: Int, text: String)?
    var options = "aiueo".map { roman.parse(fragment + String($0), final: true) }
    if fragment.count == 1 && start > 0 { options.append("") }
    for kana in options where kana.allSatisfy({ ("ぁ"..."ゖ").contains($0) }) {
      if cancelled() { return nil }
      let candidate = Array(chars[..<start]) + Array(kana) + Array(chars[end...])
      let stop = start + kana.count
      for a in max(0, start - 6)...start {
        if kana.isEmpty && a == start { continue }
        let shortest = max(stop + 1, a + 3, a + kana.count + 2)
        let longest = min(candidate.count, a + 10)
        guard shortest <= longest else { continue }
        for b in shortest...longest {
          let key = String(candidate[a..<b])
          guard let word = entries(key).first, word.cost < 6000 else { continue }
          let cost = word.cost - 500 * (b - a - kana.count)
          if best == nil || cost < best!.cost { best = (cost, String(candidate)) }
        }
      }
    }
    return best?.text
  }

  public func convert(_ reading: String, before: String = "") -> ResultSet {
    convert(reading, before: before, cancelled: { false })!
  }

  public func convert(_ reading: String, before: String, cancelled: () -> Bool) -> ResultSet? {
    guard !cancelled() else { return nil }
    // Mozc and Zenz expect Japanese punctuation. Both forms are one
    // character wide, so segment lengths also apply to the original reading.
    let original = reading.replacingOccurrences(of: "，", with: "、")
      .replacingOccurrences(of: "．", with: "。")
    let repair = repaired(original, cancelled: cancelled)
    guard !cancelled() else { return nil }
    let input = repair ?? original
    let punctuation = "，．？！（）"
    let marks = reading.filter { punctuation.contains($0) }
    var words = [String]()
    func add(_ s: String) {
      var word = s.replacingOccurrences(of: "、", with: "，")
        .replacingOccurrences(of: "。", with: "．")
      if !marks.isEmpty {
        for (ascii, wide) in zip(",.?!()", punctuation) where word.contains(ascii) {
          word = word.replacingOccurrences(of: String(ascii), with: String(wide))
        }
        if word.filter({ punctuation.contains($0) }) != marks { return }
      }
      if !word.isEmpty && !words.contains(word) { words.append(word) }
    }
    guard !reading.isEmpty, reading.count <= 80 else {
      return ResultSet(words: [reading], lengths: [reading.count])
    }
    if input.allSatisfy({ ("ぁ"..."ゖ").contains($0) || "ー、。？！（）".contains($0) }),
      let prediction = try? model.convert(
        reading: input, before: before.isEmpty ? nil : String(before.suffix(20)),
        maxTokens: min(96, reading.count * 3 + 8)),
      prediction.count <= reading.count * 2 + 2, !prediction.contains("\n")
    {
      add(prediction)
    }
    guard !cancelled() else { return nil }
    let contextualWord = before.isEmpty ? nil : words.first
    // A stray consonant can survive transliteration. Offer a correction
    // only when the remaining kana form an exact Mozc dictionary entry.
    let kana = reading.filter { !($0.isASCII && $0.isLetter) }
    if repair == nil, kana.count >= 3, reading.count == kana.count + 1,
      kana.allSatisfy({ ("ぁ"..."ゖ").contains($0) || $0 == "ー" })
    {
      for p in lattice(kana, cancelled: cancelled).filter({ $0.pieces.count == 1 }).prefix(3) {
        add(p.value)
      }
    }
    let paths = lattice(input, cancelled: cancelled)
    guard !cancelled() else { return nil }
    // For the same spelling prefer the finer dictionary path. Reuse the
    // existing candidate scan rather than searching the entire lattice again.
    let aligned = input.count == reading.count
    var partitions = [String: WordPath]()
    for p in paths {
      let value = p.value
      add(value)
      if aligned {
        let word =
          marks.isEmpty
          ? value
          : value.replacingOccurrences(of: "、", with: "，")
            .replacingOccurrences(of: "。", with: "．")
        if p.pieces.count > (partitions[word]?.count ?? 0) {
          partitions[word] =
            marks.isEmpty
            ? p.pieces
            : p.pieces.map {
              (
                $0.length,
                $0.word.replacingOccurrences(of: "、", with: "，")
                  .replacingOccurrences(of: "。", with: "．")
              )
            }
        }
      }
      if words.count >= 45 { break }
    }
    add(reading)
    add(reading.applyingTransform(.hiraganaToKatakana, reverse: false) ?? reading)
    let fallback = aligned ? paths.first?.pieces : nil
    let pieces = words.first.flatMap { partitions[$0] } ?? fallback
    return ResultSet(
      words: words, lengths: pieces?.map(\.length) ?? [reading.count], paths: partitions,
      contextualWord: contextualWord
    )
  }
}

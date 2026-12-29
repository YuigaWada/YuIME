import Application
import Foundation

public struct Roman: Transliterator {
  private var map = [String: (String, Int)]()
  private var width = 0
  private var spelling = [Character: String]()
  public init(_ url: URL) throws {
    for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
      let f = line.split(separator: "\t")
      guard f.count >= 2 else { continue }
      map[String(f[0])] = (String(f[1]), f[0].count - (f.count > 2 ? f[2].count : 0))
      if f.count == 2, f[1].count == 1, let kana = f[1].first, spelling[kana] == nil {
        spelling[kana] = String(f[0])
      }
      width = max(width, f[0].count)
    }
    // Override the imported table without changing raw keystrokes (F10).
    for scalar in UInt32(33)...126 {
      let symbol = UnicodeScalar(scalar)!
      if CharacterSet.alphanumerics.contains(symbol) { continue }
      let key = String(symbol)
      // Preserve the Japanese long vowel, wave dash and corner brackets.
      if "-~[]".contains(key) { continue }
      map[key] = (String(UnicodeScalar(scalar + 0xFEE0)!), 1)
    }
  }

  // Keep the original keystrokes so editing a syllable can change its neighbours.
  public func parse(_ raw: String, final: Bool = false) -> String {
    var out = ""
    scan(raw, final: final) { text, _ in out += text }
    return out
  }

  // Report the consumed keys, including the shared consonant rule in kk -> っk.
  private func scan(_ raw: String, final: Bool, emit: (String, Int) -> Void) {
    var rest = raw[...]
    while let ch = rest.first {
      if rest.hasPrefix("nn"), let next = rest.dropFirst(2).first, "aiueoy".contains(next) {
        emit("ん", 1)
        rest = rest.dropFirst()
        continue
      }
      let start = rest.startIndex
      var n = rest.prefix(width).count
      while n > 0 {
        if let (s, size) = map[String(rest.prefix(n))] {
          if n == 1 && ch == "n" && ((!final && rest.dropFirst().isEmpty) || rest.hasPrefix("ny")) { break }
          emit(s, size)
          rest = rest.dropFirst(size)
          break
        }
        n -= 1
      }
      if start == rest.startIndex {
        emit(String(ch), 1)
        rest = rest.dropFirst()
      }
    }
  }

  public func edit(_ raw: String, cursor: Int, forward: Bool, deleting: Bool)
    -> (raw: String, cursor: Int)
  {
    var tokens = [(text: String, start: Int, end: Int)]()
    var offset = 0
    scan(raw, final: false) { text, n in
      tokens.append((text, offset, offset + n))
      offset += n
    }
    guard
      let index = tokens.firstIndex(where: {
        forward ? $0.end > cursor : $0.end >= cursor && $0.start < cursor
      })
    else { return (raw, cursor) }
    let token = tokens[index]
    if !deleting && token.text.count == 1 {
      return (raw, forward ? token.end : token.start)
    }
    // A digraph like kya has no raw boundary between き and ゃ.
    // Re-encode only the split syllable, keeping other key sequences intact.
    var left = String(raw.prefix(token.start))
    var right = String(raw.dropFirst(token.end))
    if token.text.count > 1 {
      let chars = Array(token.text)
      let cut = forward ? 1 : chars.count - 1
      func keys(_ part: ArraySlice<Character>) -> String {
        part.map { spelling[$0] ?? String($0) }.joined()
      }
      left += keys(chars[..<(cut - (forward && deleting ? 1 : 0))])
      right = keys(chars[(cut + (!forward && deleting ? 1 : 0))...]) + right
    }
    // The preceding っ or ん may rely on a key we just removed.
    if index > 0 && left.count == token.start {
      let prev = tokens[index - 1]
      if prev.end - prev.start == 1 && (prev.text == "っ" || prev.text == "ん") {
        left = String(raw.prefix(prev.start)) + (prev.text == "っ" ? "xtu" : "n'")
      }
    }
    return (left + right, left.count)
  }
}

public struct ResultSet {
  public let words: [String]
  public let lengths: [Int]
  public let contextualWord: String?
  public init(words: [String], lengths: [Int], contextualWord: String? = nil) {
    self.contextualWord = contextualWord
    self.words = words
    self.lengths = lengths
  }
}

public struct Segment {
  public let key: String
  public private(set) var choices: [String]
  public private(set) var index = 0
  public var value: String { choices[index] }
  public init(_ key: String, _ candidates: [String]) {
    self.key = key
    choices = candidates.isEmpty ? [key] : candidates
  }
  mutating func step(_ d: Int) {
    index = ((index + d) % choices.count + choices.count) % choices.count
  }
  mutating func removeSelected() {
    choices.remove(at: index)
    if choices.isEmpty { choices = [key] }
    index = 0
  }
}

public struct Composition {
  public private(set) var raw = ""
  public private(set) var cursor = 0
  public private(set) var parts = [Segment]()
  public private(set) var focus = 0
  public mutating func reopen() {
    guard converting else { return }
    focus = parts.count - 1
  }
  private var lengths = [Int]()
  public init() {}
  public var converting: Bool { !parts.isEmpty }
  public var active: Segment? { converting ? parts[focus] : nil }
  public var prefix: String { parts.prefix(focus).map(\.value).joined() }
  public var surface: String { parts.map(\.value).joined() }
  public mutating func applyEdit(_ edit: (raw: String, cursor: Int)) {
    guard !converting, (0...edit.raw.count).contains(edit.cursor) else { return }
    raw = edit.raw
    cursor = edit.cursor
  }
  public mutating func insert(_ s: String) {
    guard !converting else { return }
    raw.insert(contentsOf: s, at: raw.index(raw.startIndex, offsetBy: cursor))
    cursor += s.count
  }
  public mutating func cancel() {
    if !converting {
      self = Composition()
      return
    }
    parts = []
    focus = 0
    lengths = []
  }
  public mutating func erase(forward: Bool) {
    if converting {
      cancel()
      return
    }
    let i = cursor - (forward ? 0 : 1)
    if i >= 0, i < raw.count {
      raw.remove(at: raw.index(raw.startIndex, offsetBy: i))
      cursor = i
    }
  }
  public mutating func start(_ segment: Segment, lengths: [Int] = []) {
    guard !raw.isEmpty else { return }
    parts = [segment]
    focus = 0
    self.lengths = lengths
  }
  public mutating func cycle(_ d: Int) {
    if converting {
      parts[focus].step(d)
    }
  }
  public mutating func select(number: Int) -> Bool {
    guard let p = active, (1...9).contains(number) else { return false }
    let i = p.index / 9 * 9 + number - 1
    guard i < p.choices.count else { return false }
    cycle(i - p.index)
    return true
  }
  public mutating func forget() { if converting { parts[focus].removeSelected() } }
  // Repartition the unconfirmed suffix, preserving earlier selections.
  public mutating func move(_ d: Int, resize: Bool, resolve: (String, String) -> Segment) {
    guard let current = active else {
      cursor = max(0, min(raw.count, cursor + d))
      return
    }
    if resize || (parts.count == 1 && lengths.count > 1) {
      let tail = parts.dropFirst(focus).map(\.key).joined()
      let n = resize ? current.key.count + d : lengths[0]
      guard n > 0, n <= tail.count else { return }
      let before = prefix
      parts.removeSubrange(focus...)
      let first = resolve(String(tail.prefix(n)), before)
      parts.append(first)
      if n < tail.count { parts.append(resolve(String(tail.dropFirst(n)), before + first.value)) }
    }
    if !resize { focus = ((focus + d) % parts.count + parts.count) % parts.count }
  }
}

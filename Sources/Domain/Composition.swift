public typealias WordPath = [(length: Int, word: String)]

public struct ResultSet {
  public let words: [String]
  public let lengths: [Int]
  public let paths: [String: WordPath]
  public let contextualWord: String?
  public init(
    words: [String], lengths: [Int], paths: [String: WordPath] = [:], contextualWord: String? = nil
  ) {
    self.paths = paths
    self.contextualWord = contextualWord
    self.words = words
    self.lengths = lengths
  }
}

public struct Segment {
  public let key: String
  public private(set) var choices: [String]
  public private(set) var index = 0
  fileprivate var needsCandidates = false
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
  public mutating func reopen(resolve: (String, String) -> Segment) {
    guard converting else { return }
    focus = parts.count - 1
    loadCandidates(resolve)
  }
  private var lengths = [Int]()
  private var paths = [String: WordPath]()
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
    paths = [:]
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
  public mutating func start(
    _ segment: Segment, lengths: [Int] = [], paths: [String: WordPath] = [:]
  ) {
    guard !raw.isEmpty else { return }
    parts = [segment]
    focus = 0
    self.lengths = lengths
    self.paths = paths
  }

  // Choose boundaries after Space has selected a spelling, not before.
  private mutating func split(_ segment: Segment, resolve: (String, String) -> Segment) {
    // A model-only spelling has no reliable reading alignment. Fall back
    // to the highest-ranked aligned candidate instead of running Zenz for
    // every piece of a long sentence on the first Tab.
    var path = paths[segment.value]
    if path == nil, !paths.isEmpty {
      for word in segment.choices {
        if let candidate = paths[word] {
          path = candidate
          break
        }
      }
    }
    let sizes = path?.map(\.length) ?? lengths
    guard sizes.count > 1 else { return }
    var rest = segment.key[...]
    var chunks = [Segment]()
    var before = ""
    for (i, n) in sizes.enumerated() {
      guard n > 0, let end = rest.index(rest.startIndex, offsetBy: n, limitedBy: rest.endIndex)
      else { return }
      let key = String(rest[..<end])
      if let path {
        var chunk = Segment(key, [path[i].word])
        chunk.needsCandidates = true
        chunks.append(chunk)
      } else {
        // Converters that return only reading lengths have no surface hints.
        let chunk = resolve(key, before)
        chunks.append(chunk)
        before += chunk.value
      }
      rest = rest[end...]
    }
    if rest.isEmpty { parts = chunks }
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
  // Expand the candidate list only on first focus, keeping the spelling from
  // the whole-sentence path. Tab should never run inference for every word.
  private mutating func loadCandidates(_ resolve: (String, String) -> Segment) {
    let current = parts[focus]
    guard current.needsCandidates else { return }
    let options = resolve(current.key, prefix).choices
    parts[focus] = Segment(current.key, [current.value] + options.filter { $0 != current.value })
  }

  public mutating func move(_ d: Int, resize: Bool, resolve: (String, String) -> Segment) {
    guard let current = active else {
      cursor = max(0, min(raw.count, cursor + d))
      return
    }
    guard d == -1 || d == 1 else { return }
    if !resize {
      if !paths.isEmpty || !lengths.isEmpty {
        split(current, resolve: resolve)
        paths = [:]
        lengths = []
      }
      focus = (focus + d + parts.count) % parts.count
      loadCandidates(resolve)
      return
    }

    // Move the right boundary by one reading character. Never re-rank
    // untouched ranges, even when a one-character neighbour disappears.
    let next = focus + 1
    let hasNext = next < parts.count
    let n = current.key.count + d
    guard n > 0, d < 0 || hasNext else { return }
    let combined = current.key + (hasNext ? parts[next].key : "")
    let before = prefix
    let first = resolve(String(combined.prefix(n)), before)
    var changed = [first]
    if n < combined.count {
      changed.append(resolve(String(combined.dropFirst(n)), before + first.value))
    }
    parts.replaceSubrange(focus..<(hasNext ? next + 1 : next), with: changed)
    lengths = []
    paths = [:]
  }
}

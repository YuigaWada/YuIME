public struct EmojiCatalog {
  public struct Entry {
    public let name: String
    public let value: String
    public var label: String { "\(value)  :\(name):" }
  }
  private let entries: [Entry]
  public init(_ map: [String: String]) {
    entries = map.map { Entry(name: $0.key, value: $0.value) }.sorted { $0.name < $1.name }
  }
  public func matches(_ prefix: String, limit: Int) -> [Entry] {
    guard !prefix.isEmpty else { return [] }
    let key = prefix.lowercased()
    var low = 0
    var high = entries.count
    while low < high {
      let mid = (low + high) / 2
      if entries[mid].name < key { low = mid + 1 } else { high = mid }
    }
    return Array(entries[low...].prefix(limit).prefix { $0.name.hasPrefix(key) })
  }
}

public struct EmojiDraft {
  public let wasLatin: Bool
  public private(set) var name = ""
  public private(set) var choices = [EmojiCatalog.Entry]()
  public private(set) var index: Int?
  public init(wasLatin: Bool) { self.wasLatin = wasLatin }
  public var text: String { name.isEmpty && !wasLatin ? "：" : ":" + name }
  public var exact: String? {
    choices.first.flatMap { $0.name == name.lowercased() ? $0.value : nil }
  }
  public static func accepts(_ s: String) -> Bool {
    s.count == 1
      && s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "+-_".contains($0)) }
  }
  public mutating func update(_ text: String, catalog: EmojiCatalog, limit: Int) {
    name = text
    index = nil
    choices = catalog.matches(name, limit: limit)
  }
  public mutating func step(_ delta: Int) {
    guard !choices.isEmpty else { return }
    index = ((index ?? (delta > 0 ? -1 : 0)) + delta + choices.count) % choices.count
  }
}

public struct Learning: Codable {
  public init() {}
  private struct Entry: Codable {
    let key: String
    var choices: [String]
  }
  private var entries = [Entry]()
  public func ranked(_ key: String, _ candidates: [String]) -> [String] {
    let learned = entries.first { $0.key == key }?.choices ?? []
    return learned + candidates.filter { !learned.contains($0) }
  }
  public mutating func update(_ key: String, _ word: String, remove: Bool = false) {
    guard !key.isEmpty, key.count <= 80, word.count <= 180 else { return }
    var choices = [String]()
    if let i = entries.firstIndex(where: { $0.key == key }) {
      choices = entries.remove(at: i).choices.filter { $0 != word }
    }
    if !remove { choices.insert(word, at: 0) }
    if !choices.isEmpty {
      entries.insert(Entry(key: key, choices: Array(choices.prefix(5))), at: 0)
    }
    if entries.count > 5000 { entries.removeLast() }
  }
}

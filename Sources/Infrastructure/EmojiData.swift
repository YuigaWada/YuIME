import Domain
import Foundation

extension EmojiCatalog {
  public init(file: URL) throws {
    var map = [String: String]()
    for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
      let pair = line.split(separator: "\t", maxSplits: 1)
      guard pair.count == 2 else { throw CocoaError(.fileReadCorruptFile) }
      map[String(pair[0])] = String(pair[1])
    }
    self.init(map)
  }
}

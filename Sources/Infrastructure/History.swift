import Application
import CZstd
import Domain
import Foundation

public final class History: LearningRepository {
  private var learning = Learning()
  private let url: URL
  private let writer = DispatchQueue(label: "dev.yuiga.Yui.history", qos: .utility)

  public init(_ url: URL) {
    self.url = url
    guard let data = try? Data(contentsOf: url) else { return }
    data.withUnsafeBytes { src in
      let size = ZSTD_getFrameContentSize(src.baseAddress, src.count)
      guard size > 0 && size < 32 * 1024 * 1024 else { return }
      var buffer = Data(count: Int(size))
      let n = buffer.withUnsafeMutableBytes {
        ZSTD_decompress($0.baseAddress, $0.count, src.baseAddress, src.count)
      }
      if n == size, let decoded = try? JSONDecoder().decode(Learning.self, from: buffer) {
        learning = decoded
      }
    }
  }
  public func ranked(_ key: String, _ candidates: [String]) -> [String] {
    learning.ranked(key, candidates)
  }
  public func update(_ key: String, _ word: String, remove: Bool = false) {
    learning.update(key, word, remove: remove)
    writer.async { [learning, url] in
      do {
        let raw = try JSONEncoder().encode(learning)
        var data = Data(count: ZSTD_compressBound(raw.count))
        let n = raw.withUnsafeBytes { src in
          data.withUnsafeMutableBytes {
            ZSTD_compress($0.baseAddress, $0.count, src.baseAddress, src.count, 1)
          }
        }
        guard ZSTD_isError(n) == 0 else { return }
        data.count = n
        try FileManager.default.createDirectory(
          at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
          attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
      } catch { NSLog("Yui: history write failed") }
    }
  }
  public func flush() { writer.sync {} }
}

import Domain
import Foundation

public protocol Converter {
  func convert(_ reading: String, before: String) -> ResultSet
  func convert(_ reading: String, before: String, cancelled: () -> Bool) -> ResultSet?
}
extension Converter {
  public func convert(_ reading: String, before: String, cancelled: () -> Bool) -> ResultSet? {
    cancelled() ? nil : convert(reading, before: before)
  }
}

struct Query: Hashable {
  let reading: String
  let before: String
  init(_ reading: String, _ before: String) {
    self.reading = reading
    self.before = String(before.suffix(20))
  }
}

// The model is serial. Publishing the result and checking for an already
// completed preview never require a round trip through that queue.
final class Conversion {
  let query: Query
  private let lock = NSLock()
  private let ready = DispatchGroup()
  private var stopped = false
  private var output: ResultSet?
  init(_ query: Query) {
    self.query = query
    ready.enter()
  }
  var cancelled: Bool { lock.withLock { stopped } }
  func cancel() { lock.withLock { stopped = true } }
  func finish(_ value: ResultSet?) {
    lock.withLock { output = value }
    ready.leave()
  }
  var result: ResultSet? { lock.withLock { output } }
  func notify(_ block: @escaping () -> Void) { ready.notify(queue: .main, execute: block) }
  func wait() -> ResultSet {
    ready.wait()
    return result ?? ResultSet(words: [query.reading], lengths: [query.reading.count])
  }
}

public final class ConversionService {
  private let worker = DispatchQueue(label: "dev.yuiga.Yui.convert", qos: .userInitiated)
  private var engine: Converter?
  private var cache = [(Query, ResultSet)]()
  public init(make: @escaping () -> Converter?) {
    worker.async {
      self.engine = make()
      _ = self.engine?.convert("あ", before: "")
    }
  }
  func submit(_ query: Query) -> Conversion {
    let job = Conversion(query)
    worker.async {
      guard !job.cancelled else {
        job.finish(nil)
        return
      }
      if let i = self.cache.firstIndex(where: { $0.0 == query }) {
        let hit = self.cache.remove(at: i)
        self.cache.append(hit)
        job.finish(hit.1)
        return
      }
      let r = self.engine?.convert(
        query.reading, before: query.before, cancelled: { job.cancelled })
      if let r, !job.cancelled {
        if self.cache.count >= 24 { self.cache.removeFirst() }
        self.cache.append((query, r))
      }
      job.finish(r)
    }
    return job
  }
}

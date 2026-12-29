import Application
import Domain
import Foundation
import Infrastructure
import XCTest

private final class EmptyHistory: LearningRepository {
  func ranked(_ key: String, _ candidates: [String]) -> [String] { candidates }
  func update(_ key: String, _ word: String, remove: Bool) {}
}

final class TimingTests: XCTestCase {
  func testSpaceLatency() throws {
    guard ProcessInfo.processInfo.environment["YUI_BENCH"] == "1" else {
      throw XCTSkip("YUI_BENCH=1 swift test -c release --filter TimingTests")
    }
    let roman = try Roman(data.appendingPathComponent("roman.tsv"))
    let model = try Engine(data)
    let service = ConversionService { model }
    let session = Session(roman, EmptyHistory(), service)
    session.insert("arigatou")
    session.convert("")
    session.reset()
    let phrases = [
      "nihongo", "kyouhaiitenkidesu", "konnnichiha", "kanji", "atarashiipurojekuto",
      "toukyoudaigaku", "hashi", "kakuninshite", "denshaninoru", "inta-feisu",
      "ashitanoasahayaku", "yoroshikuonegaishimasu",
    ]
    for interval in [0, 40] {
      var keys = [Double]()
      var spaces = [Double]()
      for (index, phrase) in phrases.enumerated() {
        let context = interval == 0 ? "前半の例、" : "後半の例、"
        for ch in phrase {
          let t = DispatchTime.now().uptimeNanoseconds
          session.insert(String(ch))
          session.predict(context)
          keys.append(Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6)
          if interval > 0 { Thread.sleep(forTimeInterval: Double(interval) / 1000) }
        }
        let t = DispatchTime.now().uptimeNanoseconds
        session.convert(context)
        spaces.append(Double(DispatchTime.now().uptimeNanoseconds - t) / 1e6)
        print("OUTPUT", interval, index, session.displayed)
        session.reset()
      }
      for (kind, times) in [("key", keys), ("space", spaces)] {
        let a = times.sorted()
        print(
          "BENCH", interval, kind, a.count, "median", (a[(a.count - 1) / 2] + a[a.count / 2]) / 2,
          "p95", a[(a.count * 95 - 1) / 100])
      }
    }
  }
}

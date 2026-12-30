import Foundation
import Presentation
import XCTest

final class PanelTests: XCTestCase {
  func testDefaultsAndPartialConfig() throws {
    let defaults = try JSONDecoder().decode(PanelPreferences.self, from: Data("{}".utf8))
    XCTAssertEqual(defaults.theme, .neobrutalism)
    XCTAssertTrue(defaults.compact && defaults.numbers)
    XCTAssertFalse(defaults.hints)
    XCTAssertEqual(defaults.appearance, .system)
    let standard = try JSONDecoder().decode(
      PanelPreferences.self,
      from: Data(#"{"theme":"standard","appearance":"dark","compact":false}"#.utf8))
    XCTAssertEqual(standard.theme, .standard)
    XCTAssertEqual(standard.appearance, .dark)
    XCTAssertTrue(standard.numbers)
    XCTAssertFalse(standard.compact)
  }

  @MainActor func testReloadAfterEditAndReplace() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let file = dir.appendingPathComponent("config.json")
    let config = PanelConfig(file: file)
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    for (theme, options) in [
      (PanelTheme.standard, Data.WritingOptions.atomic), (.classic, []), (.neobrutalism, .atomic),
    ] {
      let applied = expectation(description: theme.rawValue)
      let token = NotificationCenter.default.addObserver(
        forName: PanelConfig.changed, object: nil, queue: .main
      ) { _ in
        applied.fulfill()
      }
      try Data("{\"theme\":\"\(theme.rawValue)\"}".utf8).write(to: file, options: options)
      await fulfillment(of: [applied], timeout: 2)
      NotificationCenter.default.removeObserver(token)
      XCTAssertEqual(config.current.theme, theme)
    }
    try Data("{".utf8).write(to: file)
    try await Task.sleep(nanoseconds: 100_000_000)
    XCTAssertEqual(config.current.theme, .neobrutalism)
  }

  func testScaledNineRowsAndCaretAlignment() throws {
    let prefs = try JSONDecoder().decode(PanelPreferences.self, from: Data("{}".utf8))
    XCTAssertEqual(prefs.scale, 0.8)
    let layout = PanelLayout(
      theme: prefs.theme, compact: prefs.compact, numbered: true, segmented: false,
      rowCount: 9, desiredWidth: 284, screenWidth: 1440, scale: prefs.scale)
    XCTAssertEqual(layout.rowHeight * layout.scale, 24)
    XCTAssertEqual(layout.size, CGSize(width: 232, height: 262))
    let frame = layout.frame(
      anchor: CGRect(x: 400, y: 500, width: 0, height: 18),
      area: CGRect(x: 0, y: 0, width: 1440, height: 900))
    XCTAssertEqual(frame.minX + layout.textOffset * layout.scale, 400, accuracy: 0.5)
    XCTAssertEqual(frame.maxY, 492)
    XCTAssertEqual(
      try JSONDecoder().decode(PanelPreferences.self, from: Data(#"{"scale":1}"#.utf8)).scale, 1)
    XCTAssertThrowsError(
      try JSONDecoder().decode(PanelPreferences.self, from: Data(#"{"scale":0}"#.utf8)))
  }

  func testGeometry() {
    let area = CGRect(x: -1280, y: 20, width: 1280, height: 900)
    for theme in [PanelTheme.neobrutalism, .standard] {
      for compact in [true, false] {
        let layout = PanelLayout(
          theme: theme, compact: compact, numbered: true, segmented: true, rowCount: 9,
          desiredWidth: 760, screenWidth: area.width)
        XCTAssertEqual(layout.rowHeight, compact ? 30 : 37)
        let anchor = CGRect(x: -680, y: 760, width: 0, height: 18)
        let frame = layout.frame(anchor: anchor, area: area)
        XCTAssertEqual(frame.minX + layout.textOffset, anchor.minX, accuracy: 0.5)
        XCTAssertEqual(frame.maxY, anchor.minY - 10)
        let bottom = CGRect(x: -8, y: 21, width: 0, height: 18)
        let above = layout.frame(anchor: bottom, area: area)
        XCTAssertTrue(area.contains(above))
        XCTAssertGreaterThan(above.minY, bottom.maxY)
      }
    }
  }
}

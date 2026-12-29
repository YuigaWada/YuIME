import CoreGraphics
import Presentation
import XCTest

final class AnchorTests: XCTestCase {
  let screens = [
    CGRect(x: 0, y: 0, width: 1440, height: 900),
    CGRect(x: -1440, y: 0, width: 1440, height: 900),
  ]
  let point = CGRect(x: 640, y: 720, width: 0, height: 18)
  func testInlineOffsetIgnoresCommittedPrefix() {
    for offset in [0, 2] {
      let result = CandidateAnchor.resolve(
        offset: offset, screens: screens,
        line: {
          XCTAssertEqual($0, offset)
          return self.point
        },
        marked: {
          XCTFail()
          return NSRange()
        },
        selection: {
          XCTFail()
          return NSRange()
        },
        caret: { _ in
          XCTFail()
          return .zero
        })
      XCTAssertEqual(result, point)
    }
  }

  func testDocumentFallbackUsesMarkedStartPlusSegmentOffset() {
    let start = "google imeが".utf16.count
    let result = CandidateAnchor.resolve(
      offset: 2, screens: screens, line: { _ in .zero },
      marked: { NSRange(location: start, length: 3) }, selection: { NSRange() },
      caret: {
        XCTAssertEqual($0, NSRange(location: start + 2, length: 0))
        return self.point
      })
    XCTAssertEqual(result, point)
  }

  func testMissingMarkAndSecondScreen() {
    let other = CGRect(x: -502, y: 200, width: 0, height: 20)
    let result = CandidateAnchor.resolve(
      offset: 0, screens: screens, line: { _ in .zero },
      marked: { NSRange(location: NSNotFound, length: 0) },
      selection: { NSRange(location: 14, length: 0) },
      caret: {
        XCTAssertEqual($0.location, 14)
        return other
      })
    XCTAssertEqual(result, other)
  }

  func testMissingCoordinatesDoNotPlacePanelAtOrigin() {
    XCTAssertNil(
      CandidateAnchor.resolve(
        offset: 0, screens: screens, line: { _ in .zero },
        marked: { NSRange() }, selection: { NSRange() },
        caret: { _ in CGRect(x: 0, y: 0, width: 1, height: 18) }))
  }
}

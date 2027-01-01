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

  func testShiftBeforeTypingUsesSelectedInsertionPoint() {
    let result = CandidateAnchor.resolve(
      offset: 0, screens: screens, insertionOnly: true,
      line: { _ in
        XCTFail("No character exists yet")
        return .zero
      },
      marked: { NSRange(location: NSNotFound, length: 0) },
      selection: { NSRange(location: 34, length: 0) },
      caret: {
        XCTAssertEqual($0, NSRange(location: 34, length: 0))
        return self.point
      })
    XCTAssertEqual(result, point)
  }

  func testShiftAfterKanaAvoidsPastEndAndLeftEdge() {
    let result = CandidateAnchor.resolve(
      offset: 3, screens: screens, insertionOnly: true, allowEdge: false,
      line: {
        XCTAssertEqual($0, 0)
        return self.point
      },
      marked: { NSRange(location: 8, length: 3) },
      selection: { NSRange(location: 11, length: 0) },
      caret: {
        XCTAssertEqual($0.location, 11)
        return CGRect(x: 0, y: 720, width: 0, height: 18)
      })
    XCTAssertEqual(result, point)
  }

  func testShiftAfterKanaUsesInlineBaselineUntilFirstLatinCharacter() {
    let previous = CGRect(x: 600, y: 720, width: 26, height: 30)
    for y in [750, 720, 690] {
      let result = CandidateAnchor.resolve(
        offset: 2, screens: screens, insertionOnly: true,
        line: {
          XCTAssertEqual($0, 1)
          return previous
        }, marked: { NSRange(location: 8, length: 2) },
        selection: { NSRange(location: 10, length: 0) },
        caret: { _ in CGRect(x: 626, y: y, width: 0, height: 30) })
      XCTAssertEqual(result, CGRect(x: 626, y: min(y, 720), width: 0, height: 30))
    }
  }

  func testABCAtScreenEdgeWaitsForLayout() {
    for x in [0, -1440] {
      let edge = CGRect(x: x, y: 280, width: 0, height: 18)
      func locate(_ allowEdge: Bool, _ caret: CGRect) -> CGRect? {
        CandidateAnchor.resolve(
          offset: 0, screens: screens, allowEdge: allowEdge,
          line: { _ in edge }, marked: { NSRange(location: 9, length: 1) },
          selection: { NSRange(location: 10, length: 0) }, caret: { _ in caret })
      }
      XCTAssertNil(locate(false, .zero))
      XCTAssertEqual(locate(true, edge), edge)
      XCTAssertEqual(locate(false, point), point)
    }
  }

  func testMissingCoordinatesDoNotPlacePanelAtOrigin() {
    XCTAssertNil(
      CandidateAnchor.resolve(
        offset: 0, screens: screens, line: { _ in .zero },
        marked: { NSRange() }, selection: { NSRange() },
        caret: { _ in CGRect(x: 0, y: 0, width: 1, height: 18) }))
  }
}

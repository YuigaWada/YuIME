import CoreGraphics
import Foundation

public enum CandidateAnchor {
  // IMK attributes take an offset into marked text. firstRect instead
  // takes a document range. Keep those coordinate systems separate.
  public static func resolve(
    offset: Int, screens: [CGRect], line: (Int) -> CGRect,
    marked: () -> NSRange, selection: () -> NSRange, caret: (NSRange) -> CGRect
  ) -> CGRect? {
    func valid(_ rect: CGRect) -> Bool {
      guard rect.origin != .zero, rect.width.isFinite, rect.height.isFinite else { return false }
      return screens.contains { $0.contains(rect.origin) }
    }
    let inline = line(offset)
    if valid(inline) { return inline }
    let range = marked()
    var start: Int?
    if range.location != NSNotFound, range.location >= 0, offset < Int.max - range.location {
      start = range.location + offset
      let rect = caret(NSRange(location: range.location + offset, length: 0))
      if valid(rect) { return rect }
    }
    let pos = selection().location
    if pos != NSNotFound, pos >= 0, pos != start {
      let rect = caret(NSRange(location: pos, length: 0))
      if valid(rect) { return rect }
    }
    if offset != 0 {
      let first = line(0)
      if valid(first) { return first }
    }
    return nil
  }
}

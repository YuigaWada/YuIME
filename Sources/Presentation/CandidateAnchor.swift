import CoreGraphics
import Foundation

public enum CandidateAnchor {
  // IMK attributes take an offset into marked text. firstRect instead
  // takes a document range. Keep those coordinate systems separate.
  public static func resolve(
    offset: Int, screens: [CGRect], insertionOnly: Bool = false, allowEdge: Bool = true,
    line: (Int) -> CGRect,
    marked: () -> NSRange, selection: () -> NSRange, caret: (NSRange) -> CGRect
  ) -> CGRect? {
    // Some clients transiently return x=0 with a plausible line height.
    // Prefer corroborating geometry and allow a real screen edge after layout.
    var edge: CGRect?
    func usable(_ rect: CGRect) -> Bool {
      guard rect.origin != .zero, rect.width.isFinite, rect.width >= 0,
        rect.height.isFinite, rect.height > 0,
        let screen = screens.first(where: { $0.contains(rect.origin) })
      else { return false }
      if rect.minX == screen.minX {
        if edge == nil { edge = rect }
        return false
      }
      return true
    }
    // An empty ABC run has a valid insertion point but no character at
    // its end. Do not ask the client for attributes past the last character.
    if !insertionOnly {
      let inline = line(offset)
      if usable(inline) { return inline }
    }
    let range = marked()
    var start: Int?
    if range.location != NSNotFound, range.location >= 0, offset < Int.max - range.location {
      start = range.location + offset
      let rect = caret(NSRange(location: range.location + offset, length: 0))
      if usable(rect) { return rect }
    }
    let pos = selection().location
    if pos != NSNotFound, pos >= 0, pos != start {
      let rect = caret(NSRange(location: pos, length: 0))
      if usable(rect) { return rect }
    }
    if offset != 0 || insertionOnly {
      let first = line(0)
      if usable(first) { return first }
    }
    return allowEdge ? edge : nil
  }
}

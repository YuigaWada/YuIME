import AppKit
import ImageIO
import Presentation

// One artwork for the settings preview, candidate window and macOS input source.
@MainActor
enum YuIcon {
  private static let size = NSSize(width: 128, height: 128)
  private static var cached: (path: String, image: NSImage)?

  static func image(for path: String) -> NSImage {
    if path == PanelPreferences.defaultIcon {
      cached = nil
      return logo
    }
    if let cached, cached.path == path { return cached.image }
    let image = load(path) ?? logo
    cached = (path, image)
    return image
  }

  static func load(_ path: String, pixels: Int = 128) -> NSImage? {
    let file = (path as NSString).expandingTildeInPath
    guard file.hasPrefix("/") else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: pixels,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: file) as CFURL, nil),
      let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { return nil }
    let image = NSImage(cgImage: bitmap, size: .zero)
    return NSImage(size: size, flipped: false) { bounds in
      let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
      let w = image.size.width * scale
      let h = image.size.height * scale
      image.draw(
        in: NSRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h))
      return true
    }
  }

  static let logo = NSImage(size: size, flipped: false) { _ in
    let ink = NSColor(srgbRed: 0.098, green: 0.098, blue: 0.071, alpha: 1)
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let transform = NSAffineTransform()
    transform.translateX(by: 61, yBy: 67)
    transform.rotate(byDegrees: 7)
    transform.concat()
    let rect = NSRect(x: -51, y: -51, width: 102, height: 102)
    ink.setFill()
    NSBezierPath(roundedRect: rect.offsetBy(dx: 7, dy: -7), xRadius: 15, yRadius: 15).fill()
    let face = NSBezierPath(roundedRect: rect, xRadius: 15, yRadius: 15)
    NSColor(srgbRed: 1, green: 0.894, blue: 0.27, alpha: 1).setFill()
    face.fill()
    ink.setStroke()
    face.lineWidth = 6
    face.stroke()
    let text = NSAttributedString(
      string: "ゆ",
      attributes: [
        .font: NSFont.systemFont(ofSize: 72, weight: .black), .foregroundColor: ink,
      ])
    text.draw(at: NSPoint(x: -text.size().width / 2, y: -text.size().height / 2))
    return true
  }
}

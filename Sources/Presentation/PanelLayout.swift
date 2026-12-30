import CoreGraphics
import Foundation

public enum PanelTheme: String, Codable, CaseIterable {
  case neobrutalism = "Neobrutalism"
  case standard = "Standard"
  case classic = "Classic"
}

public struct PanelLayout {
  public let size: CGSize
  public let scale: CGFloat
  public let rowHeight: CGFloat
  public let header: CGFloat
  public let shadow: CGFloat
  public let textOffset: CGFloat
  public let footer: CGFloat
  public let inset: CGFloat
  public let numbered: Bool

  public init(
    theme: PanelTheme, compact: Bool, numbered: Bool, segmented: Bool,
    rowCount: Int, desiredWidth: CGFloat, screenWidth: CGFloat, scale: CGFloat = 1
  ) {
    let neo = theme == .neobrutalism
    self.numbered = numbered
    self.scale = scale
    shadow = neo ? 5 : 0
    inset = neo ? 7.5 : 5
    rowHeight = compact ? 30 : 37
    header = segmented ? 46 : 0
    footer = neo ? 37 : 33
    textOffset = inset + (neo ? 10 : 9) + (numbered ? 24 : 0)
    let width = min(screenWidth / scale, min(560, max(284, ceil(desiredWidth))) + shadow)
    let height = inset + header + rowHeight * CGFloat(rowCount) + 5 + footer + (neo ? 2.5 : 5)
    size = CGSize(width: ceil(width * scale), height: ceil((height + shadow) * scale))
  }

  public func frame(anchor: CGRect, area: CGRect) -> CGRect {
    let x = min(area.maxX - size.width, max(area.minX, anchor.minX - textOffset * scale))
    let below = anchor.minY - size.height - 10 * scale
    let y = below >= area.minY ? below : anchor.maxY + 10 * scale
    return CGRect(
      x: x.rounded(), y: min(area.maxY - size.height, max(area.minY, y)).rounded(),
      width: size.width, height: size.height)
  }
}

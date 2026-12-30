import AppKit
import Presentation

extension NSColor {
  fileprivate convenience init(hex: Int) {
    self.init(
      srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
}

private struct Palette {
  let paper, ink, muted, line, accent, selected, badge, footer: NSColor
  let edge = NSColor(hex: 0x161612)
  init(neo: Bool, dark: Bool) {
    if neo {
      paper = NSColor(hex: dark ? 0x282825 : 0xfffdf4)
      ink = dark ? NSColor(hex: 0xfffcf2) : edge
      muted = NSColor(hex: dark ? 0xd5d4ce : 0x56544b)
      line = edge
      accent = edge
      selected = NSColor(hex: 0xffe445)
      badge = NSColor(hex: 0xa9ebce)
      footer = NSColor(hex: 0xf2eedf)
    } else {
      paper = NSColor(hex: dark ? 0x222428 : 0xffffff)
      ink = NSColor(hex: dark ? 0xf1f2f5 : 0x212326)
      muted = NSColor(hex: dark ? 0xa1a5ae : 0x737780)
      line = NSColor(hex: dark ? 0x35383e : 0xe4e5e7)
      accent = NSColor(hex: dark ? 0xa1b3ff : 0x4059c7)
      selected = NSColor(hex: dark ? 0x343f64 : 0xe9edff)
      badge = selected
      footer = paper
    }
  }
}

final class CandidateView: NSView {
  struct Row {
    let word: String
    let detail: String
  }
  private static let mark = Bundle.main.url(forResource: "Yui", withExtension: "icns").flatMap {
    NSImage(contentsOf: $0)
  }
  private static let hints = [
    "構成": "全体の組み立て", "校正": "誤字を直す", "公正": "公平な判断", "厚生": "生活の向上",
    "更生": "立ち直る", "後世": "のちの時代", "恒星": "自ら光る星", "攻勢": "攻める勢い", "鋼製": "鋼で作る",
    "鑑賞": "芸術を味わう", "観賞": "見て楽しむ", "干渉": "他人に関わる", "感傷": "物思いに沈む",
    "緩衝": "衝撃を和らげる", "完勝": "完全に勝つ", "環礁": "環状のサンゴ礁", "橋": "川を渡る",
    "箸": "食事に使う", "端": "ものの端",
  ]
  private static func hint(_ word: String) -> String {
    if let value = hints[word] { return value }
    if word.allSatisfy({ ("ァ"..."ヿ").contains($0) }) { return "カタカナ" }
    if word.allSatisfy({ ("ぁ"..."ゖ").contains($0) }) { return "ひらがな" }
    return ""
  }
  let layout: PanelLayout
  let neo: Bool
  private let rows: [Row]
  private let selected: Int?
  private let reading: String
  private let right: String
  private let focus: Candidates.Focus?
  private let latin: Bool

  override var isFlipped: Bool { true }
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  init(
    items: [String], selected: Int?, reading: String, focus: Candidates.Focus?,
    emojiNames: [String]?, literal: String?, prefs: PanelPreferences, screenWidth: CGFloat
  ) {
    let neo = prefs.theme == .neobrutalism
    let emoji = emojiNames != nil
    let numbered = literal == nil && !emoji && prefs.numbers
    let first = (selected ?? 0) / 9 * 9
    self.neo = neo
    self.focus = focus
    self.selected = selected.map { $0 - first } ?? (emoji ? 0 : nil)
    self.latin = literal != nil
    self.reading = literal != nil ? "Space　空白を挿入" : reading
    if literal != nil {
      right = "Tab　日本語へ"
    } else if emoji {
      right = "Tab　補完"
    } else if let selected {
      right = "\(selected + 1) / \(items.count)"
    } else {
      right = "Space　変換"
    }

    let rows: [Row]
    if let literal {
      rows = [Row(word: literal, detail: "")]
    } else {
      rows = items.indices.dropFirst(first).prefix(9).map { i in
        let detail = emojiNames.map { ":\($0[i]):" } ?? (prefs.hints ? Self.hint(items[i]) : "")
        return Row(word: items[i], detail: detail)
      }
    }
    self.rows = rows
    let wordFont = NSFont.systemFont(ofSize: 16, weight: neo ? .heavy : .semibold)
    let detailFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    var desired: CGFloat = 284
    for row in rows {
      let text = Self.width(row.word, wordFont)
      let extra = row.detail.isEmpty ? 0 : Self.width(row.detail, detailFont) + 15
      desired = max(desired, text + extra + 44 + (numbered ? 24 : 0) + (literal == nil ? 0 : 56))
    }
    if let focus { desired = max(desired, Self.width(focus.words.joined(), wordFont) + 54) }
    layout = PanelLayout(
      theme: prefs.theme, compact: prefs.compact, numbered: numbered,
      segmented: focus != nil, rowCount: rows.count, desiredWidth: desired,
      screenWidth: screenWidth, scale: prefs.scale
    )
    super.init(frame: CGRect(origin: .zero, size: layout.size))
    // Draw text and shapes in logical units at the window's backing resolution.
    bounds.size = CGSize(
      width: layout.size.width / layout.scale, height: layout.size.height / layout.scale)
  }
  required init?(coder: NSCoder) { fatalError() }

  private static func width(_ value: String, _ font: NSFont) -> CGFloat {
    ceil((value as NSString).size(withAttributes: [.font: font]).width)
  }

  private func text(
    _ value: String, _ font: NSFont, _ color: NSColor, x: CGFloat, y: CGFloat,
    width: CGFloat, align: NSTextAlignment = .left,
    truncate: NSLineBreakMode = .byTruncatingTail
  ) {
    guard width > 0, !value.isEmpty else { return }
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineBreakMode = truncate
    let attributes: [NSAttributedString.Key: Any] = [
      .font: font, .foregroundColor: color, .paragraphStyle: style,
    ]
    let string = value as NSString
    let h = ceil(string.size(withAttributes: attributes).height)
    string.draw(
      in: CGRect(x: x, y: (y - h / 2).rounded(), width: width, height: h + 2),
      withAttributes: attributes)
  }

  private func box(
    _ rect: CGRect, _ radius: CGFloat, _ color: NSColor, border: NSColor? = nil,
    thickness: CGFloat = 1
  ) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    color.setFill()
    path.fill()
    if let border {
      NSGraphicsContext.saveGraphicsState()
      path.addClip()
      border.setStroke()
      path.lineWidth = thickness * 2
      path.stroke()
      NSGraphicsContext.restoreGraphicsState()
    }
  }

  private func drawFocus(_ focus: Candidates.Focus, _ palette: Palette, width: CGFloat) {
    let font = NSFont.systemFont(ofSize: 15, weight: neo ? .semibold : .regular)
    let bold = NSFont.boldSystemFont(ofSize: 15)
    let left = focus.words.prefix(focus.index).joined()
    let word = focus.words[focus.index]
    let right = focus.words.dropFirst(focus.index + 1).joined()
    let x = layout.inset + 8
    let y = layout.inset + 19
    let space = width - x * 2
    let before = Self.width(left, font)
    let after = Self.width(right, font)
    let active = min(Self.width(word, bold) + 14, space - min(before, 45) - min(after, 45))
    let leading = min(before, max((space - active) / 2, space - active - after))
    text(left, font, palette.ink, x: x, y: y, width: leading, truncate: .byTruncatingHead)
    box(
      CGRect(x: x + leading, y: y - 13, width: active, height: 26), neo ? 3 : 5, palette.selected,
      border: neo ? palette.edge : nil, thickness: 1.5)
    text(
      word, bold, palette.accent, x: x + leading + 5, y: y, width: active - 10, align: .center,
      truncate: .byTruncatingMiddle)
    text(right, font, palette.ink, x: x + leading + active, y: y, width: space - leading - active)
    box(
      CGRect(
        x: layout.inset, y: layout.inset + 39, width: width - 2 * layout.inset, height: neo ? 2 : 1),
      0, palette.line)
  }

  override func draw(_ dirtyRect: NSRect) {
    let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    let p = Palette(neo: neo, dark: dark)
    let card = CGRect(
      x: 0, y: 0, width: bounds.width - layout.shadow, height: bounds.height - layout.shadow)
    let w = card.width
    let radius: CGFloat = neo ? 5 : 12
    if neo { box(card.offsetBy(dx: 5, dy: 5), radius, p.edge) }
    box(card, radius, p.paper)
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: card, xRadius: radius, yRadius: radius).addClip()
    if let focus { drawFocus(focus, p, width: w) }
    let inset = layout.inset
    let rh = layout.rowHeight
    for (i, row) in rows.enumerated() {
      let r = CGRect(
        x: inset, y: inset + layout.header + CGFloat(i) * rh, width: w - 2 * inset, height: rh)
      let active = i == selected
      if active {
        box(r, neo ? 3 : 7, p.selected, border: neo ? p.edge : nil, thickness: 2)
        if !neo { box(CGRect(x: inset, y: r.midY - 8.5, width: 3, height: 17), 1.5, p.accent) }
      }
      var x = layout.textOffset
      if layout.numbered {
        let f = NSFont.monospacedDigitSystemFont(
          ofSize: neo ? 12 : 11, weight: active || neo ? .bold : .regular)
        text(
          String(i + 1), f, active ? p.accent : p.muted, x: x - 24, y: r.midY, width: 13,
          align: .center)
      }
      if latin {
        box(
          CGRect(x: x, y: r.midY - 11.5, width: 41, height: 23), neo ? 3 : 5, p.badge,
          border: neo ? p.edge : nil, thickness: 1.5)
        text(
          "ABC", .monospacedSystemFont(ofSize: 12, weight: .bold), p.accent, x: x, y: r.midY,
          width: 41, align: .center)
        x += 52
      }
      let f = NSFont.systemFont(
        ofSize: 16, weight: neo ? (active ? .heavy : .semibold) : (active ? .semibold : .regular))
      let space = w - inset - 12 - x
      let detail = NSFont.systemFont(
        ofSize: 11, weight: neo ? (active ? .heavy : .medium) : .regular)
      let tail = row.detail.isEmpty ? 0 : min(space - 42, Self.width(row.detail, detail) + 3)
      text(
        row.word, f, active ? p.accent : p.ink, x: x, y: r.midY,
        width: space - tail - (tail > 0 ? 11 : 0))
      text(
        row.detail, detail, neo && active ? p.edge : p.muted, x: x + space - tail, y: r.midY,
        width: tail, align: .right)
    }
    let top = inset + layout.header + CGFloat(rows.count) * rh + 5
    if neo { box(CGRect(x: 0, y: top, width: w, height: card.height - top), 0, p.footer) }
    box(CGRect(x: neo ? 0 : 10, y: top, width: w - (neo ? 0 : 20), height: neo ? 2 : 1), 0, p.line)
    let mid = top + layout.footer / 2 + 1
    let footColor = neo ? p.edge : p.muted
    let footFont =
      neo ? NSFont.monospacedSystemFont(ofSize: 11, weight: .bold) : NSFont.systemFont(ofSize: 11)
    let iconSide: CGFloat = 22.5
    let icon = CGRect(x: 11, y: mid - iconSide / 2, width: iconSide, height: iconSide)
    let readingX = icon.maxX + 6
    Self.mark?.draw(
      in: icon, from: .zero, operation: .sourceOver,
      fraction: 1, respectFlipped: true, hints: nil)
    let rw = Self.width(right, footFont) + 3
    text(
      reading, footFont, footColor, x: readingX, y: mid, width: w - readingX - 26 - rw,
      truncate: .byTruncatingMiddle
    )
    text(right, footFont, footColor, x: w - 15 - rw, y: mid, width: rw, align: .right)
    NSGraphicsContext.restoreGraphicsState()
    box(card, radius, .clear, border: neo ? p.edge : p.line, thickness: neo ? 2.5 : 1)
  }
}

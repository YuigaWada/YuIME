import AppKit
import Presentation

extension Candidates {
  func layoutClassic(
    _ items: [String], _ selected: Int?, _ rect: NSRect, focus: Focus? = nil, emoji: Bool = false,
    latin: Bool = false, prefs: PanelPreferences
  ) {
    let screen = NSScreen.screens.first { $0.frame.contains(rect.origin) } ?? NSScreen.main
    guard let area = screen?.visibleFrame else { return }
    let page = (selected ?? 0) / 9 * 9
    let rows = items.dropFirst(page).prefix(9)
    let font = NSFont.systemFont(ofSize: 14, weight: .medium)
    let longest = rows.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
    let headerFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
    func measure(_ text: String) -> CGFloat {
      let field = NSTextField(labelWithString: text)
      field.font = headerFont
      return ceil(field.fittingSize.width) + 2
    }
    let desired = focus.map { measure($0.words.joined(separator: " ｜ ")) + 104 } ?? 0
    let width =
      latin ? 215 : min(area.width / prefs.scale, min(560, max(292, longest + 116, desired)))
    let header: CGFloat = focus == nil ? 0 : 34
    let lineHeight: CGFloat = prefs.compact ? 20 : 27
    let h = latin ? 28 : CGFloat(rows.count) * lineHeight + 22 + header
    let size = NSSize(width: ceil(width * prefs.scale), height: ceil(h * prefs.scale))
    let x = max(area.minX, min(rect.minX, area.maxX - size.width))
    let proposed = rect.minY - size.height >= area.minY ? rect.minY - size.height : rect.maxY
    let y = max(area.minY, min(area.maxY - size.height, proposed))
    setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: false)
    let v = NSView(frame: NSRect(origin: .zero, size: size))
    v.bounds.size = NSSize(width: width, height: h)
    v.wantsLayer = true
    v.layer?.backgroundColor = NSColor.white.cgColor
    v.layer?.borderWidth = 1
    v.layer?.borderColor = NSColor.gray.cgColor
    func label(_ t: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ color: NSColor, _ f: NSFont)
    {
      let l = NSTextField(labelWithString: t)
      l.font = f
      l.textColor = color
      l.lineBreakMode = .byTruncatingTail
      l.frame = NSRect(x: x, y: y, width: w, height: 19)
      v.addSubview(l)
    }
    if latin {
      label("ABC", 8, 5, 42, .systemBlue, .boldSystemFont(ofSize: 14))
      label("Space で空白　Tab で日本語", 50, 4, width - 52, .darkGray, .systemFont(ofSize: 12))
      contentView = v
      return
    }
    if let focus {
      let left = focus.words.prefix(focus.index).joined(separator: "｜")
      let word = focus.words[focus.index]
      let right = focus.words.dropFirst(focus.index + 1).joined(separator: "｜")
      let available = width - 86
      let leading = left.isEmpty ? 0 : min(measure(left) + 6, available * 0.24)
      let trailing = right.isEmpty ? 0 : min(measure(right) + 6, available * 0.24)
      let active = min(measure(word) + 12, available - leading - trailing)
      let spare = available - active - leading - trailing
      let leftWidth = min(measure(left) + 6, leading + spare / 2)
      let start = left.isEmpty ? 8 : 8 + leftWidth
      let highlight = NSView(frame: NSRect(x: start, y: h - 29, width: active, height: 23))
      highlight.wantsLayer = true
      highlight.layer?.backgroundColor =
        NSColor(red: 0.08, green: 0.35, blue: 0.72, alpha: 1).cgColor
      highlight.layer?.cornerRadius = 4
      v.addSubview(highlight)
      func piece(
        _ text: String, _ x: CGFloat, _ w: CGFloat, _ mode: NSLineBreakMode, selected: Bool = false
      ) {
        guard !text.isEmpty else { return }
        let l = NSTextField(labelWithString: text)
        l.font = headerFont
        l.textColor = selected ? .white : .darkGray
        l.lineBreakMode = mode
        l.frame = NSRect(x: x, y: h - 27, width: w, height: 19)
        v.addSubview(l)
      }
      piece(left, 8, leftWidth, .byTruncatingHead)
      piece(word, start + 6, active - 10, .byTruncatingMiddle, selected: true)
      piece(right, start + active + 5, width - start - active - 74, .byTruncatingTail)
      label(
        "文節 \(focus.index + 1)/\(focus.words.count)", width - 65, h - 27, 62, .darkGray,
        .systemFont(ofSize: 12))
    }
    for (i, s) in rows.enumerated() {
      let base = h - header - CGFloat(i + 1) * lineHeight - 1
      let y = base + (lineHeight - 20) / 2
      if i + page == selected {
        let bar = NSView(frame: NSRect(x: 1, y: base, width: width - 2, height: lineHeight))
        bar.wantsLayer = true
        bar.layer?.backgroundColor = NSColor(red: 0.85, green: 0.93, blue: 1, alpha: 1).cgColor
        bar.layer?.borderWidth = 1
        bar.layer?.borderColor = NSColor.systemBlue.withAlphaComponent(0.45).cgColor
        v.addSubview(bar)
      }
      if prefs.numbers { label(String(i + 1), 8, y + 1, 20, .darkGray, font) }
      label(s, prefs.numbers ? 31 : 9, y + 1, (emoji ? width - 40 : width - 110), .black, font)
      if s.allSatisfy({ ("ァ"..."ヿ").contains($0) }) {
        label("カタカナ", min(width - 74, longest + 39), y, 70, .gray, .systemFont(ofSize: 12))
      }
    }
    let line = NSBox(frame: NSRect(x: 1, y: 21, width: width - 2, height: 1))
    line.boxType = .separator
    v.addSubview(line)
    if let mark {
      let icon = NSImageView(frame: NSRect(x: 8, y: 2, width: 17, height: 17))
      icon.image = mark
      icon.imageScaling = .scaleProportionallyUpOrDown
      icon.setAccessibilityLabel("Yui")
      v.addSubview(icon)
    }
    let hint =
      focus != nil
      ? "Tab で移動　⇧← → で範囲変更" : selected == nil ? "Space で変換" : "control+fn+delete で履歴から削除"
    label(emoji ? "Tab で補完　Space で選択" : hint, 33, 0, width - 88, .darkGray, .systemFont(ofSize: 11))
    let counter = selected.map { "\($0+1)/\(items.count)" } ?? "\(items.count) 件"
    label(counter, width - 51, 1, 50, .darkGray, .systemFont(ofSize: 12))
    contentView = v
  }
}

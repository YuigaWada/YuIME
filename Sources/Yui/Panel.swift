import AppKit
import InputMethodKit
import Presentation

final class Candidates: NSPanel {
  init() {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    level = .popUpMenu
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    isOpaque = true
    hasShadow = true
    hidesOnDeactivate = false
    ignoresMouseEvents = true
    appearance = NSAppearance(named: .aqua)
    backgroundColor = .white
  }

  private var lastAnchor: NSRect?
  private var revision = 0
  private var latin = false
  private var emoji = false
  private let mark = Bundle.main.url(forResource: "Yui", withExtension: "icns").flatMap {
    NSImage(contentsOf: $0)
  }
  struct Focus {
    let words: [String]
    let index: Int
  }
  private var focus: Focus?

  override func orderOut(_ sender: Any?) {
    revision += 1
    lastAnchor = nil
    focus = nil
    super.orderOut(sender)
  }

  func show(
    _ items: [String], _ selected: Int?, _ client: IMKTextInput, _ offset: Int, focus: Focus? = nil,
    latin: Bool = false, emoji: Bool = false
  ) {
    self.latin = latin
    self.emoji = emoji
    self.focus = focus
    revision += 1
    locate(items, selected, client, offset, attempt: 0)
  }

  private func locate(
    _ items: [String], _ selected: Int?, _ client: IMKTextInput,
    _ offset: Int, attempt: Int
  ) {
    let screens = NSScreen.screens.map(\.frame)
    let rect = CandidateAnchor.resolve(
      offset: offset, screens: screens,
      line: { index in
        var line = NSRect.zero
        _ = client.attributes(forCharacterIndex: index, lineHeightRectangle: &line)
        return line
      },
      marked: { client.markedRange() }, selection: { client.selectedRange() },
      caret: { client.firstRect(forCharacterRange: $0, actualRange: nil) })
    if let rect {
      lastAnchor = rect
    } else if attempt < 3 {
      // Web views may publish geometry only after the next layout pass.
      let ticket = revision
      DispatchQueue.main.asyncAfter(deadline: .now() + [0.016, 0.04, 0.08][attempt]) {
        [weak self, weak target = client as AnyObject] in
        guard let self, self.revision == ticket, let target = target as? IMKTextInput else {
          return
        }
        self.locate(items, selected, target, offset, attempt: attempt + 1)
      }
    }
    guard let anchor = lastAnchor else { return }
    layoutRows(items, selected, anchor, focus: focus, emoji: emoji, latin: latin)
    orderFrontRegardless()
  }

  func layoutRows(
    _ items: [String], _ selected: Int?, _ rect: NSRect, focus: Focus? = nil, emoji: Bool = false,
    latin: Bool = false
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
    let width = latin ? 215 : min(area.width, min(560, max(292, longest + 116, desired)))
    let header: CGFloat = focus == nil ? 0 : 34
    let h = latin ? 28 : CGFloat(rows.count) * 20 + 22 + header
    let x = max(area.minX, min(rect.minX, area.maxX - width))
    let proposed = rect.minY - h >= area.minY ? rect.minY - h : rect.maxY
    let y = max(area.minY, min(area.maxY - h, proposed))
    setFrame(NSRect(x: x, y: y, width: width, height: h), display: false)
    let v = NSView(frame: NSRect(x: 0, y: 0, width: width, height: h))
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
      let y = h - header - CGFloat(i + 1) * 20 - 1
      if i + page == selected {
        let bar = NSView(frame: NSRect(x: 1, y: y, width: width - 2, height: 20))
        bar.wantsLayer = true
        bar.layer?.backgroundColor = NSColor(red: 0.85, green: 0.93, blue: 1, alpha: 1).cgColor
        bar.layer?.borderWidth = 1
        bar.layer?.borderColor = NSColor.systemBlue.withAlphaComponent(0.45).cgColor
        v.addSubview(bar)
      }
      label(String(i + 1), 8, y + 1, 20, .darkGray, font)
      label(s, 31, y + 1, width - 110, .black, font)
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

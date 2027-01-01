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
    isOpaque = false
    hasShadow = true
    hidesOnDeactivate = false
    ignoresMouseEvents = true
    backgroundColor = .clear
    NotificationCenter.default.addObserver(
      self, selector: #selector(refresh(_:)),
      name: PanelConfig.changed, object: nil)
  }

  private var lastAnchor: NSRect?
  private var revision = 0
  private var lastContent: Content?
  private struct Content {
    let items: [String]
    let selected: Int?
    let reading: String
    let focus: Focus?
    let emojiNames: [String]?
    let literal: String?
  }
  @objc private func refresh(_ notification: Notification) {
    guard isVisible, let data = lastContent, let anchor = lastAnchor else { return }
    drawPanel(data, anchor, prefs: PanelConfig.shared.current)
  }
  struct Focus {
    let words: [String]
    let index: Int
  }

  override func orderOut(_ sender: Any?) {
    revision += 1
    lastAnchor = nil
    lastContent = nil
    super.orderOut(sender)
  }

  func show(
    _ items: [String], _ selected: Int?, _ client: IMKTextInput, _ offset: Int, focus: Focus? = nil,
    reading: String = "", emojiNames: [String]? = nil, literal: String? = nil
  ) {
    lastContent = Content(
      items: items, selected: selected, reading: reading, focus: focus, emojiNames: emojiNames,
      literal: literal)
    revision += 1
    locate(client, offset, attempt: 0)
  }

  private func locate(
    _ client: IMKTextInput,
    _ offset: Int, attempt: Int
  ) {
    let screens = NSScreen.screens.map(\.frame)
    let delays = [0.016, 0.04, 0.08]
    let latin = lastContent?.literal
    let rect = CandidateAnchor.resolve(
      offset: offset, screens: screens, insertionOnly: latin?.isEmpty == true,
      allowEdge: latin == nil || (attempt == delays.count && lastAnchor == nil),
      line: { index in
        var line = NSRect.zero
        _ = client.attributes(forCharacterIndex: index, lineHeightRectangle: &line)
        return line
      },
      marked: { client.markedRange() }, selection: { client.selectedRange() },
      caret: { client.firstRect(forCharacterRange: $0, actualRange: nil) })
    if let rect {
      lastAnchor = rect
    } else if attempt < delays.count {
      // Web views may publish geometry only after the next layout pass.
      let ticket = revision
      DispatchQueue.main.asyncAfter(deadline: .now() + delays[attempt]) {
        [weak self, weak target = client as AnyObject] in
        guard let self, self.revision == ticket, let target = target as? IMKTextInput else {
          return
        }
        self.locate(target, offset, attempt: attempt + 1)
      }
    }
    guard let anchor = lastAnchor, let data = lastContent else { return }
    drawPanel(data, anchor, prefs: PanelConfig.shared.current)
    orderFrontRegardless()
  }

  func layoutRows(
    _ items: [String], _ selected: Int?, _ rect: NSRect, focus: Focus? = nil,
    reading: String, emojiNames: [String]? = nil, literal: String? = nil,
    prefs: PanelPreferences
  ) {
    drawPanel(
      Content(
        items: items, selected: selected, reading: reading, focus: focus, emojiNames: emojiNames,
        literal: literal), rect, prefs: prefs)
  }

  private func drawPanel(_ data: Content, _ rect: NSRect, prefs: PanelPreferences) {
    let classic = prefs.theme == .classic
    hasShadow = prefs.theme != .neobrutalism
    isOpaque = classic
    backgroundColor = classic ? .white : .clear
    switch classic ? .light : prefs.appearance {
    case .system: appearance = nil
    case .light: appearance = NSAppearance(named: .aqua)
    case .dark: appearance = NSAppearance(named: .darkAqua)
    }
    if classic {
      let items =
        data.emojiNames.map { names in zip(data.items, names).map { "\($0)  :\($1):" } }
        ?? data.items
      layoutClassic(
        items, data.selected, rect, focus: data.focus, emoji: data.emojiNames != nil,
        latin: data.literal != nil, prefs: prefs)
      return
    }
    let screen = NSScreen.screens.first { $0.frame.contains(rect.origin) } ?? NSScreen.main
    guard let area = screen?.visibleFrame else { return }
    let view = CandidateView(
      items: data.items, selected: data.selected, reading: data.reading, focus: data.focus,
      emojiNames: data.emojiNames, literal: data.literal, prefs: prefs, screenWidth: area.width)
    setFrame(view.layout.frame(anchor: rect, area: area), display: false)
    contentView = view
    view.needsDisplay = true
    invalidateShadow()
  }
}

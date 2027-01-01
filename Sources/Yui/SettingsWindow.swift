import AppKit
import Presentation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class SettingsWindow: NSPanel {
  static let shared = SettingsWindow()

  private init() {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 856, height: 604),
      styleMask: [.titled, .closable, .nonactivatingPanel, .fullSizeContentView],
      backing: .buffered, defer: false)
    title = "YuIME の設定"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    isMovableByWindowBackground = true
    let host = NSHostingView(rootView: SettingsView())
    host.sizingOptions = []
    contentView = host
    center()
  }

  override var canBecomeKey: Bool { true }

  func showSettings() {
    if !isVisible { center() }
    makeKeyAndOrderFront(nil)
    orderFrontRegardless()
  }
}

// Reuse the actual IME renderer, including Classic's AppKit labels and icon.
private struct SamplePanel: NSViewRepresentable {
  let preferences: PanelPreferences
  let selected: Int?
  static let words = ["橋", "箸", "端", "はし", "ハシ"]

  final class Host: NSView {
    let renderer = Candidates()
    override func layout() {
      super.layout()
      guard let panel = subviews.first else { return }
      panel.setFrameOrigin(
        NSPoint(
          x: round((bounds.width - panel.frame.width) / 2),
          y: round((bounds.height - panel.frame.height) / 2)))
    }
  }

  func makeNSView(context: Context) -> Host { Host() }
  func updateNSView(_ view: Host, context: Context) {
    let panel = view.renderer
    panel.layoutRows(Self.words, selected, .zero, reading: "はし", prefs: preferences)
    guard let rows = panel.contentView else { return }
    panel.contentView = nil
    rows.appearance = panel.appearance ?? NSApp.effectiveAppearance
    view.subviews = [rows]
    view.needsLayout = true
  }
}

extension Color {
  fileprivate init(rgb: Int) {
    self.init(
      .sRGB, red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255, opacity: 1)
  }
  fileprivate static let ink = Color(rgb: 0x191912)
  fileprivate static let paper = Color(rgb: 0xfffef9)
  fileprivate static let lemon = Color(rgb: 0xffe445)
  fileprivate static let mintKey = Color(rgb: 0xa9ebce)
  fileprivate static let lavender = Color(rgb: 0xc4b3ff)
}

private struct Dots: View {
  let color: Color
  var body: some View {
    Canvas { context, size in
      for x in stride(from: 8.0, to: size.width, by: 17) {
        for y in stride(from: 8.0, to: size.height, by: 17) {
          context.fill(
            Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(color))
        }
      }
    }.allowsHitTesting(false)
  }
}

extension View {
  fileprivate func outlined(_ fill: Color, shadow: CGFloat = 2, radius: CGFloat = 5) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius)
    return background(fill, in: shape)
      .overlay(shape.strokeBorder(Color.ink, lineWidth: 2).allowsHitTesting(false))
      .background(shape.fill(Color.ink).offset(x: shadow, y: shadow))
  }
}

private struct KeyStyle: ButtonStyle {
  var fill: Color = .paper
  var small = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: small ? 12 : 13, weight: .bold)).fixedSize()
      .padding(.horizontal, small ? 8 : 12).frame(height: 32)
      .outlined(configuration.isPressed ? .lemon : fill, shadow: configuration.isPressed ? 0 : 2)
      .offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
      .contentShape(Rectangle())
  }
}

private struct SwitchStyle: ToggleStyle {
  func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack {
        configuration.label
        Spacer()
        RoundedRectangle(cornerRadius: 3).fill(Color.ink).frame(width: 16, height: 16)
          .frame(width: 36, alignment: configuration.isOn ? .trailing : .leading)
          .padding(5).outlined(configuration.isOn ? .lemon : Color(rgb: 0xe7e4da), shadow: 1)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityValue(configuration.isOn ? "オン" : "オフ")
  }
}

private struct SettingsView: View {
  private let config = PanelConfig.shared
  @State private var prefs =
    CommandLine.arguments.contains("--preview-settings")
    ? PanelPreferences.defaults : PanelConfig.shared.current
  @State private var selection: Int? = 0
  @State private var dragging = false
  @State private var error = false
  @State private var invalidImage = false
  @State private var confirmReset = false
  private let appearances: [(PanelPreferences.Appearance, String)] =
    [(.system, "自動"), (.light, "ライト"), (.dark, "ダーク")]

  private func chooseIcon() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.png, .jpeg, .webP, .heic, .tiff, .gif]
    picker.prompt = "選択"
    picker.message = IconInstaller.fixedBundleIcon ? "候補欄の画像を選んでください。" : "候補欄、メニューバー、アプリで共通の画像を選んでください。"
    picker.beginSheetModal(for: SettingsWindow.shared) { result in
      guard result == .OK, let url = picker.url else { return }
      guard YuIcon.load(url.path) != nil else {
        invalidImage = true
        return
      }
      prefs.icon = url.path
    }
  }

  private func save() {
    guard !dragging, prefs != config.current else { return }
    do { try config.save(prefs) } catch {
      prefs = config.current
      self.error = true
    }
  }

  var body: some View {
    VStack(spacing: 20) {
      HStack(spacing: 13) {
        Text("ゆ").font(.system(size: 26, weight: .black)).frame(width: 42, height: 42)
          .outlined(.lemon, shadow: 3, radius: 7).rotationEffect(.degrees(-7))
        Text("YuIME").font(.system(size: 30, weight: .black)).tracking(-1)
        Rectangle().frame(width: 2, height: 24).padding(.horizontal, 4)
        Text("入力と表示の設定").font(.system(size: 19, weight: .heavy))
        Spacer()
        HStack(spacing: 7) {
          Circle().fill(Color.mintKey).frame(width: 11, height: 11).overlay(
            Circle().strokeBorder(Color.ink, lineWidth: 1.5))
          Text("自動保存").font(.system(size: 12, weight: .bold))
        }
      }
      HStack(spacing: 0) {
        controls.frame(width: 394)
        Rectangle().frame(width: 2)
        preview
      }.clipShape(RoundedRectangle(cornerRadius: 9)).outlined(.paper, shadow: 5, radius: 9)
      HStack {
        Button {
          NSWorkspace.shared.open(config.file)
        } label: {
          Label("設定ファイルを開く", systemImage: "doc.text")
        }.buttonStyle(KeyStyle())
        Spacer()
        Button("初期設定に戻す") { confirmReset = true }.buttonStyle(KeyStyle())
      }
    }.padding(.horizontal, 30).padding(.top, 38).padding(.bottom, 26)
      .foregroundStyle(Color.ink)
      .background(Dots(color: Color(rgb: 0xdad6c9)).background(Color(rgb: 0xf7f4eb)))
      .ignoresSafeArea()
      .environment(\.colorScheme, .light)
      .onChange(of: prefs) { save() }
      .onReceive(NotificationCenter.default.publisher(for: PanelConfig.changed)) { _ in
        if !dragging { prefs = config.current }
      }
      .alert("初期設定に戻しますか？", isPresented: $confirmReset) {
        Button("キャンセル", role: .cancel) {}
        Button("戻す") { prefs = .defaults }
      } message: {
        Text("表示とアイコンを初期化します。学習履歴は保持されます。")
      }
      .alert("画像を読み込めませんでした", isPresented: $invalidImage) {
        Button("閉じる", role: .cancel) {}
      } message: {
        Text("別の画像ファイルを選択してください。")
      }
      .alert("設定を保存できませんでした", isPresented: $error) {
        Button("閉じる", role: .cancel) {}
      } message: {
        Text("config.json の内容と書き込み権限を確認してください。")
      }
  }

  private var controls: some View {
    VStack(spacing: 0) {
      HStack {
        Text("テーマ")
        Spacer()
        ForEach(PanelTheme.allCases, id: \.self) { theme in
          Button(theme.rawValue) { prefs.theme = theme }
            .buttonStyle(KeyStyle(fill: prefs.theme == theme ? .lemon : .paper, small: true))
            .accessibilityAddTraits(prefs.theme == theme ? .isSelected : [])
        }
      }.frame(maxHeight: .infinity)
      Divider()
      HStack {
        Text("外観")
        Spacer()
        ForEach(appearances, id: \.0) { item in
          Button(item.1) { prefs.appearance = item.0 }
            .buttonStyle(KeyStyle(fill: prefs.appearance == item.0 ? .lemon : .paper))
            .accessibilityAddTraits(prefs.appearance == item.0 ? .isSelected : [])
        }
      }.frame(maxHeight: .infinity).disabled(prefs.theme == .classic).opacity(
        prefs.theme == .classic ? 0.45 : 1)
      Divider()
      HStack {
        Text("表示倍率")
        Spacer()
        Slider(
          value: Binding(get: { prefs.scale }, set: { prefs.scale = ($0 * 20).rounded() / 20 }),
          in: 0.5...2
        ) {
          Text("表示倍率")
        } onEditingChanged: { editing in
          dragging = editing
          if !editing { save() }
        }.labelsHidden().frame(width: 158).tint(Color.ink)
        Text("\(Int((prefs.scale*100).rounded()))%").monospacedDigit().frame(
          width: 48, alignment: .trailing)
      }.frame(maxHeight: .infinity)
      Divider()
      Toggle("コンパクト表示", isOn: $prefs.compact).frame(maxHeight: .infinity)
      Divider()
      Toggle("候補番号", isOn: $prefs.numbers).frame(maxHeight: .infinity)
      Divider()
      Toggle("語義のヒント", isOn: $prefs.hints).frame(maxHeight: .infinity)
        .disabled(prefs.theme == .classic).opacity(prefs.theme == .classic ? 0.45 : 1)
      Divider()
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 1) {
          Text("アイコン")
          Text(IconInstaller.fixedBundleIcon ? "候補欄" : "候補欄・メニューバー").font(.system(size: 10, weight: .medium))
        }
        Spacer()
        Image(nsImage: YuIcon.image(for: prefs.icon))
          .resizable().scaledToFit().frame(width: 28, height: 28)
          .help(prefs.icon == PanelPreferences.defaultIcon ? "ゆ" : prefs.icon)
        Button("画像を選択…", action: chooseIcon).buttonStyle(KeyStyle())
        Button("ゆに戻す") { prefs.icon = PanelPreferences.defaultIcon }
          .buttonStyle(KeyStyle()).disabled(prefs.icon == PanelPreferences.defaultIcon)
          .opacity(prefs.icon == PanelPreferences.defaultIcon ? 0.45 : 1)
      }.frame(maxHeight: .infinity)
    }.font(.system(size: 14, weight: .bold)).toggleStyle(SwitchStyle())
      .padding(.horizontal, 24).padding(.vertical, 12)
  }

  private var preview: some View {
    VStack(spacing: 0) {
      HStack {
        ForEach([0xffb1c6, 0xffe445, 0xa9ebce], id: \.self) { rgb in
          Circle().fill(Color(rgb: rgb)).frame(width: 12, height: 12)
            .overlay(Circle().strokeBorder(Color.ink, lineWidth: 1.5))
        }
        Spacer()
      }.overlay(Text("プレビュー").font(.system(size: 14, weight: .heavy)))
        .padding(.horizontal, 18).frame(height: 46).background(Color.paper)
      Rectangle().frame(height: 2)
      GeometryReader { geo in
        let available = max(1, geo.size.height - 16)
        let fit = max(
          0.1, min(1, (geo.size.width - 32) / (300 * prefs.scale), available / (250 * prefs.scale)))
        SamplePanel(preferences: prefs, selected: selection)
          .frame(width: geo.size.width / fit, height: geo.size.height / fit)
          .scaleEffect(fit).frame(width: geo.size.width, height: geo.size.height)
          .overlay(alignment: .bottomTrailing) {
            if fit < 1 {
              Text("縮小プレビュー").font(.system(size: 10, weight: .bold))
                .padding(4).background(Color.paper).padding(6)
            }
          }
      }
      HStack(spacing: 12) {
        Button("入力中") { selection = nil }.buttonStyle(
          KeyStyle(fill: selection == nil ? .lemon : .paper))
        Button("Space  次の候補") {
          selection = selection.map { ($0 + 1) % SamplePanel.words.count } ?? 0
        }
        .buttonStyle(KeyStyle(fill: selection == nil ? .paper : .lemon))
        .keyboardShortcut(.space, modifiers: [])
      }.padding(.bottom, 22)
    }.background(Dots(color: Color(rgb: 0x9988cf)).background(Color.lavender))
  }
}

import AppKit
import Application
import Domain
import Infrastructure
import InputMethodKit
import Presentation

let app = NSApplication.shared
let resources = Bundle.main.resourceURL!
let emojiCatalog = try EmojiCatalog(file: resources.appendingPathComponent("emoji.tsv"))
let roman = try Roman(resources.appendingPathComponent("roman.tsv"))
if CommandLine.arguments.count == 3,
  [
    "--preview", "--preview-typing", "--preview-segment", "--preview-emoji", "--preview-typo",
    "--preview-latin",
  ]
  .contains(
    CommandLine.arguments[1])
{
  let panel = Candidates()
  var prefs = PanelPreferences()
  let env = ProcessInfo.processInfo.environment
  if let theme = env["YUI_PREVIEW_THEME"].flatMap(PanelTheme.init(rawValue:)) {
    prefs.theme = theme
  }
  prefs.appearance = env["YUI_PREVIEW_DARK"] == "1" ? .dark : .light
  prefs.compact = env["YUI_PREVIEW_FULL"] != "1"
  prefs.hints = env["YUI_PREVIEW_HINTS"] == "1"
  let input: String
  switch CommandLine.arguments[1] {
  case "--preview-segment":
    input = "今日はいい天気"
    panel.layoutRows(
      ["はいい天気", "は良い天気", "はイイ天気", "は好い天気", "は良い転機"], 0, .zero,
      focus: .init(words: ["今日", "はいい天気"], index: 1), reading: "はいいてんき", prefs: prefs)
  case "--preview-latin":
    input = roman.parse("kono") + "git"
    panel.layoutRows([], nil, .zero, reading: "", literal: "git", prefs: prefs)
  case "--preview-typo":
    input = roman.parse("tyttoshitataipo")
    let result = try Engine(resources).convert(input)
    panel.layoutRows(
      Array(result.words.prefix(Session.previewLimit)), nil, .zero, reading: input, prefs: prefs)
  case "--preview-emoji":
    input = ":smi"
    let rows = emojiCatalog.matches("smi", limit: Session.previewLimit)
    panel.layoutRows(
      rows.map(\.value), nil, .zero, reading: input, emojiNames: rows.map(\.name), prefs: prefs)
  default:
    let typing = CommandLine.arguments[1] == "--preview-typing"
    input = typing ? "はし" : "橋"
    panel.layoutRows(
      ["箸", "橋", "端", "はし", "ハシ"], typing ? nil : 1, .zero, reading: "はし", prefs: prefs)
  }

  // Include a sample marked string above the real candidate panel.
  let rows = panel.contentView!
  let size = NSSize(width: rows.frame.width + 32, height: rows.frame.height + 66)
  panel.contentView = nil
  panel.setContentSize(size)
  let view = NSView(frame: NSRect(origin: .zero, size: size))
  panel.contentView = view
  view.wantsLayer = true
  view.layer?.backgroundColor = NSColor(srgbRed: 0.15, green: 0.17, blue: 0.20, alpha: 1).cgColor
  rows.setFrameOrigin(NSPoint(x: 16, y: 16))
  view.addSubview(rows)
  let line = NSTextField(
    labelWithAttributedString: NSAttributedString(
      string: input,
      attributes: [
        .font: NSFont.systemFont(ofSize: 18), .foregroundColor: NSColor.white,
        .underlineStyle: NSUnderlineStyle.single.rawValue,
      ]))
  line.sizeToFit()
  line.setFrameOrigin(NSPoint(x: 15, y: size.height - 37))
  view.addSubview(line)
  view.layoutSubtreeIfNeeded()
  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
  view.cacheDisplay(in: view.bounds, to: bitmap)
  try bitmap.representation(using: .png, properties: [:])!.write(
    to: URL(fileURLWithPath: CommandLine.arguments[2]))
  exit(0)
}
_ = PanelConfig.shared
let history = History(
  FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Yui/history.zst"))
let service = ConversionService {
  do { return try Engine(resources) } catch {
    NSLog("Yui: engine initialization failed %@", String(describing: error))
    return nil
  }
}
let server = IMKServer(
  name: Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
  bundleIdentifier: Bundle.main.bundleIdentifier!)
app.run()
history.flush()

import AppKit
import Application
import Domain
import Infrastructure
import InputMethodKit

let app = NSApplication.shared
let resources = Bundle.main.resourceURL!
let emojiCatalog = try EmojiCatalog(file: resources.appendingPathComponent("emoji.tsv"))
let roman = try Roman(resources.appendingPathComponent("roman.tsv"))
if CommandLine.arguments.count == 3,
  ["--preview", "--preview-typing", "--preview-segment"].contains(CommandLine.arguments[1])
{
  let panel = Candidates()
  if CommandLine.arguments[1] == "--preview-segment" {
    panel.layoutRows(
      ["はいい天気", "は良い天気", "はイイ天気"], 0, .zero,
      focus: .init(words: ["今日", "はいい天気"], index: 1))
  } else {
    panel.layoutRows(
      ["インターフェイス", "インターン", "インターネット"], CommandLine.arguments[1] == "--preview" ? 0 : nil, .zero)
  }
  let view = panel.contentView!
  view.layoutSubtreeIfNeeded()
  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
  view.cacheDisplay(in: view.bounds, to: bitmap)
  try bitmap.representation(using: .png, properties: [:])!.write(
    to: URL(fileURLWithPath: CommandLine.arguments[2]))
  exit(0)
}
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

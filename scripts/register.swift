import Carbon
import Foundation

let bundle = "dev.yuiga.inputmethod.YuiMac"
let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Input Methods/YuiMac.app")
func property(_ source: TISInputSource, _ key: CFString) -> String {
  guard let value = TISGetInputSourceProperty(source, key) else { return "" }
  return String(describing: Unmanaged<AnyObject>.fromOpaque(value).takeUnretainedValue())
}
func sources() -> [TISInputSource] {
  let list = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
  return list.filter { property($0, kTISPropertyBundleID) == bundle }
}
func report() {
  let current = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
  print("Current:", property(current, kTISPropertyInputSourceID))
  for item in sources() {
    print(
      property(item, kTISPropertyInputSourceID), property(item, kTISPropertyLocalizedName),
      "enabled", property(item, kTISPropertyInputSourceIsEnabled), "selectable",
      property(item, kTISPropertyInputSourceIsSelectCapable))
  }
}
report()
if CommandLine.arguments.contains("--install") {
  let status = TISRegisterInputSource(url as CFURL)
  print("Registration:", status)
  for item in sources() where property(item, kTISPropertyInputSourceIsEnabled) != "1" {
    print("Enable", property(item, kTISPropertyInputSourceID), TISEnableInputSource(item))
  }
  report()
}
let enabled = TISCreateInputSourceList(nil, false).takeRetainedValue() as! [TISInputSource]
let parentEnabled = enabled.contains {
  property($0, kTISPropertyInputSourceID) == bundle
    && property($0, kTISPropertyInputSourceIsEnabled) == "1"
}
let ready =
  parentEnabled
  && enabled.contains {
    property($0, kTISPropertyInputSourceID) == bundle + ".Japanese"
      && property($0, kTISPropertyInputSourceIsSelectCapable) == "1"
  }
print("Yui available:", ready)
if !ready {
  print("システム設定のキーボードで Hiragana (Yui) を追加してください。表示されない場合は再ログインしてください。")
  exit(1)
}

import AppKit
import Presentation

extension YuiController {
  override func menu() -> NSMenu! {
    let menu = NSMenu(title: "YuIME")
    menu.addItem(
      withTitle: "YuIME の設定…", action: #selector(openSettings(_:)), keyEquivalent: "")
    menu.addItem(
      withTitle: "設定ファイルを開く…", action: #selector(openPanelConfig(_:)), keyEquivalent: "")
    return menu
  }
  @objc private func openSettings(_ sender: Any) {
    DispatchQueue.main.async { SettingsWindow.shared.showSettings() }
  }
  @objc private func openPanelConfig(_ sender: Any) {
    NSWorkspace.shared.open(PanelConfig.shared.file)
  }
}

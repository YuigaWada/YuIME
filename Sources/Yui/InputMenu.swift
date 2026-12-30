import AppKit
import Presentation

extension YuiController {
  override func menu() -> NSMenu! {
    let menu = NSMenu(title: "Yui")
    menu.addItem(
      withTitle: "Yui の設定を開く…", action: #selector(openPanelConfig(_:)), keyEquivalent: "")
    return menu
  }
  @objc private func openPanelConfig(_ sender: Any) {
    NSWorkspace.shared.open(PanelConfig.shared.file)
  }
}

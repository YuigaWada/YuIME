import AppKit
import Carbon
import Presentation

@MainActor
enum IconInstaller {
  // Replacing a signed resource would invalidate the Developer ID signature.
  static let fixedBundleIcon = Bundle.main.object(forInfoDictionaryKey: "YuIMEFixedBundleIcon") as? Bool == true

  static let installed = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Input Methods/YuiMac.app")

  private static func run(_ path: String, _ arguments: [String]) throws {
    let tool = Process()
    tool.executableURL = URL(fileURLWithPath: path)
    tool.arguments = arguments
    try tool.run()
    tool.waitUntilExit()
    guard tool.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
  }

  static func write(_ image: NSImage, to resources: URL) throws {
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: folder) }

    func raster(_ pixels: Int) throws -> NSBitmapImageRep {
      guard
        let rep = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
          colorSpaceName: .deviceRGB,
          bytesPerRow: 0, bitsPerPixel: 0), let context = NSGraphicsContext(bitmapImageRep: rep)
      else { throw CocoaError(.fileWriteUnknown) }
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      NSGraphicsContext.current = context
      context.imageInterpolation = .high
      image.draw(
        in: NSRect(x: 0, y: 0, width: pixels, height: pixels), from: .zero, operation: .copy,
        fraction: 1)
      context.flushGraphics()
      return rep
    }
    for side in [16, 32, 128, 256, 512] {
      for factor in [1, 2] {
        let name = "icon_\(side)x\(side)" + (factor == 1 ? "" : "@2x") + ".png"
        guard let png = try raster(side * factor).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: folder.appendingPathComponent(name))
      }
    }
    try run(
      "/usr/bin/iconutil",
      ["-c", "icns", folder.path, "-o", resources.appendingPathComponent("Yui.icns").path])
    let menu = try raster(36)
    menu.size = NSSize(width: 18, height: 18)
    guard let tiff = menu.tiffRepresentation else { throw CocoaError(.fileWriteUnknown) }
    try tiff.write(to: resources.appendingPathComponent("menu.tiff"), options: .atomic)
  }

  // Never modify a running executable or the distributable build in place.
  static func install(from source: URL) throws {
    guard !fixedBundleIcon else { throw CocoaError(.fileWriteNoPermission) }
    let fm = FileManager.default
    try fm.createDirectory(
      at: installed.deletingLastPathComponent(), withIntermediateDirectories: true)
    let staging = try RunningBundle.stagingDirectory()
    var swapped = false
    defer {
      if swapped {
        try? Data().write(to: staging.appendingPathComponent("retired"))
        RunningBundle.discardIfUnused(staging)
      } else {
        try? fm.removeItem(at: staging)
      }
    }
    let copy = staging.appendingPathComponent(installed.lastPathComponent)
    try run("/usr/bin/codesign", ["--verify", "--strict", source.path])
    try fm.copyItem(at: source, to: copy)
    let path = PanelConfig.shared.current.icon
    let image =
      path == PanelPreferences.defaultIcon
      ? YuIcon.logo : YuIcon.load(path, pixels: 1024) ?? YuIcon.logo
    try write(image, to: copy.appendingPathComponent("Contents/Resources"))
    try run("/usr/bin/codesign", ["--force", "--sign", "-", copy.path])
    try run("/usr/bin/codesign", ["--verify", "--strict", copy.path])
    if fm.fileExists(atPath: installed.path) {
      guard renamex_np(copy.path, installed.path, UInt32(RENAME_SWAP)) == 0 else {
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
      }
      swapped = true
    } else {
      try fm.moveItem(at: copy, to: installed)
    }
    try run(
      "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister",
      ["-f", installed.path])
    guard TISRegisterInputSource(installed as CFURL) == noErr else {
      throw CocoaError(.fileWriteUnknown)
    }
  }

  // Use a separate process so signing and icon conversion never block typing.
  private static var updating = false
  private static var repeatUpdate = false
  static func refresh() {
    guard !fixedBundleIcon else { return }
    if updating {
      repeatUpdate = true
      return
    }
    let exe = installed.appendingPathComponent("Contents/MacOS/Yui")
    guard FileManager.default.isExecutableFile(atPath: exe.path) else { return }
    let task = Process()
    task.executableURL = exe
    task.arguments = ["--install-local"]
    task.terminationHandler = { process in
      DispatchQueue.main.async {
        updating = false
        if repeatUpdate {
          repeatUpdate = false
          refresh()
        } else if process.terminationStatus != 0 {
          showError()
        }
      }
    }
    do {
      try task.run()
      updating = true
    } catch { showError() }
  }

  private static func showError() {
    let alert = NSAlert()
    alert.messageText = "メニューバーのアイコンを更新できませんでした"
    alert.informativeText = "設定は保存済みです。make install で再インストールしてください。"
    alert.beginSheetModal(for: SettingsWindow.shared)
  }
}

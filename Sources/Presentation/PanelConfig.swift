import Darwin
import Foundation

// Watch the directory so atomic file replacements also reload the settings.
public final class PanelConfig {
  public static let shared = PanelConfig(
    file: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      ".config/yui/config.json"))
  public static let changed = Notification.Name("YuiPanelConfigChanged")
  public let file: URL
  public private(set) var current = PanelPreferences()
  private var source: DispatchSourceFileSystemObject?
  private var fileSource: DispatchSourceFileSystemObject?
  deinit {
    fileSource?.cancel()
    source?.cancel()
  }
  public init(file: URL) {
    self.file = file
    let directory = file.deletingLastPathComponent()
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      if !FileManager.default.fileExists(atPath: file.path) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(current).write(to: file, options: .withoutOverwriting)
      }
    } catch { NSLog("Yui: unable to create config: %@", error.localizedDescription) }
    let fd = open(directory.path, O_EVTONLY)
    if fd >= 0 {
      let watcher = DispatchSource.makeFileSystemObjectSource(
        fileDescriptor: fd,
        eventMask: [.write, .rename, .extend, .attrib], queue: .main)
      watcher.setCancelHandler { close(fd) }
      watcher.setEventHandler { [weak self] in self?.watchFile() }
      source = watcher
      watcher.resume()
    }
    watchFile()
  }

  private func watchFile() {
    fileSource?.cancel()
    fileSource = nil
    let fd = open(file.path, O_EVTONLY)
    guard fd >= 0 else { return }
    let watcher = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd, eventMask: [.write, .extend, .attrib], queue: .main)
    watcher.setEventHandler { [weak self] in self?.reload() }
    watcher.setCancelHandler { close(fd) }
    fileSource = watcher
    watcher.resume()
    reload()
  }

  private func reload() {
    do {
      let next = try JSONDecoder().decode(PanelPreferences.self, from: Data(contentsOf: file))
      guard next != current else { return }
      current = next
      NotificationCenter.default.post(name: Self.changed, object: nil)
    } catch { NSLog("Yui: keeping previous config: %@", error.localizedDescription) }
  }
}

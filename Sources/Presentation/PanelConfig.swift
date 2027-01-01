import Darwin
import Foundation

// Watch the directory so atomic file replacements also reload the settings.
public final class PanelConfig {
  public static let shared = PanelConfig(
    file: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      ".config/yui/config.json"))
  public static let changed = Notification.Name("YuiPanelConfigChanged")
  public let file: URL
  public private(set) var current = PanelPreferences.defaults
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

  // Merge only edited keys so another editor's changes and unknown keys survive.
  public func save(_ next: PanelPreferences) throws {
    let data = try Data(contentsOf: file)
    let decoder = JSONDecoder()
    _ = try decoder.decode(PanelPreferences.self, from: data)
    guard var json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { throw CocoaError(.propertyListReadCorrupt) }
    func fields(_ prefs: PanelPreferences) throws -> [String: NSObject] {
      let encoded = try JSONEncoder().encode(prefs)
      guard let dict = try JSONSerialization.jsonObject(with: encoded) as? [String: NSObject]
      else { throw CocoaError(.propertyListWriteInvalid) }
      return dict
    }
    let old = try fields(current)
    for (key, value) in try fields(next) where value != old[key] {
      json[key] = value
    }
    let encoded = try JSONSerialization.data(
      withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    let validated = try decoder.decode(PanelPreferences.self, from: encoded)
    try encoded.write(to: file, options: .atomic)
    publish(validated)
  }

  private func publish(_ next: PanelPreferences) {
    guard next != current else { return }
    current = next
    NotificationCenter.default.post(name: Self.changed, object: self)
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
      publish(next)
    } catch { NSLog("Yui: keeping previous config: %@", error.localizedDescription) }
  }
}

import Darwin
import Foundation

// macOS resolves a live process's executable by inode when it authorizes
// services such as NSOpenPanel. After a swap keep that signed bundle intact
// until every process using it has exited.
enum RunningBundle {
  private static let directory = FileManager.default.urls(
    for: .cachesDirectory, in: .userDomainMask
  )[0].appendingPathComponent("dev.yuiga.inputmethod.YuiMac/versions", isDirectory: true)

  static func retainExecutable() throws -> FileHandle {
    guard let url = Bundle.main.executableURL else { throw CocoaError(.fileNoSuchFile) }
    let handle = try FileHandle(forReadingFrom: url)
    guard flock(handle.fileDescriptor, LOCK_SH | LOCK_NB) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
    return handle
  }

  static func stagingDirectory() throws -> URL {
    let url = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  static func discardIfUnused(_ folder: URL) {
    let exe = folder.appendingPathComponent("YuiMac.app/Contents/MacOS/Yui")
    guard let handle = try? FileHandle(forReadingFrom: exe) else { return }
    defer { try? handle.close() }
    if flock(handle.fileDescriptor, LOCK_EX | LOCK_NB) == 0 {
      try? FileManager.default.removeItem(at: folder)
    }
  }

  static func cleanUp() {
    let folders = try? FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: nil)
    for folder in folders ?? [] where UUID(uuidString: folder.lastPathComponent) != nil {
      if FileManager.default.fileExists(atPath: folder.appendingPathComponent("retired").path) {
        discardIfUnused(folder)
      }
    }
  }
}

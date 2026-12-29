// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Yui",
  platforms: [.macOS(.v15)],
  dependencies: [
    .package(url: "https://github.com/nuskey8/ZenzInfer.git", exact: "0.1.0")
  ],
  targets: [
    .systemLibrary(name: "CZstd"),
    .target(name: "Domain"),
    .target(name: "Application", dependencies: ["Domain"]),
    .target(
      name: "Infrastructure", dependencies: ["Domain", "Application", "ZenzInfer", "CZstd"],
      linkerSettings: [.unsafeFlags(["/opt/homebrew/lib/libzstd.a"])]),
    .target(name: "Presentation"),
    .executableTarget(
      name: "Yui", dependencies: ["Domain", "Application", "Infrastructure", "Presentation"]),
    .testTarget(
      name: "CoreTests", dependencies: ["Domain", "Application", "Infrastructure", "Presentation"]),
  ],
  swiftLanguageModes: [.v5]
)

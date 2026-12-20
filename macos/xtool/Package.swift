// swift-tools-version: 5.9
import Foundation
import PackageDescription

// Link each host slice against the same engine. The packager embeds it once
// after merging the two executables, preserving framework symlinks.
let engine = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .appendingPathComponent("Engine").path
let searchPath: [SwiftSetting] = [.unsafeFlags(["-F", engine])]

let package = Package(
  name: "OpenADBManager",
  platforms: [.macOS(.v12)],
  products: [
    .library(name: "OpenADBManager", targets: ["OpenADBManager"])
  ],
  targets: [
    .target(
      name: "desktop_drop",
      resources: [.process("PrivacyInfo.xcprivacy")],
      swiftSettings: searchPath
    ),
    .target(
      name: "file_selector_macos",
      resources: [.process("Resources")],
      swiftSettings: searchPath
    ),
    .target(
      name: "OpenADBManager",
      dependencies: ["desktop_drop", "file_selector_macos"],
      swiftSettings: searchPath,
      linkerSettings: [
        .unsafeFlags(["-F", engine]),
        .linkedFramework("FlutterMacOS"),
      ]
    ),
  ]
)

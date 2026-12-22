// swift-tools-version: 6.0
import PackageDescription

// CH93ShotCLIKit — the `ch93shot` command line client and its wire contract.
//
// Target split, and why:
// - CH93ShotCLIProtocol is Foundation-only. CH93Shot.app links it to serve the
//   socket, so it must never pull in the client or ArgumentParser.
// - CH93ShotCLIClient owns the socket connection and finding/launching the app.
// - CH93ShotCLICore is the ArgumentParser command tree, kept as a library so it
//   is testable without an executable.
// - ch93shot-dev is a development-only executable (`swift run ch93shot-dev …`).
//   The shipped binary is the CH93ShotCLI Xcode target embedded in
//   CH93Shot.app/Contents/Helpers.

let package = Package(
  name: "CH93ShotCLIKit",
  platforms: [.macOS(.v13)],
  products: [
    .library(name: "CH93ShotCLIProtocol", targets: ["CH93ShotCLIProtocol"]),
    .library(name: "CH93ShotCLIClient", targets: ["CH93ShotCLIClient"]),
    .library(name: "CH93ShotCLICore", targets: ["CH93ShotCLICore"]),
    .library(name: "CH93ShotMeasureCore", targets: ["CH93ShotMeasureCore"]),
    .executable(name: "ch93shot-dev", targets: ["CH93ShotCLIDev"]),
  ],
  dependencies: [
    .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
  ],
  targets: [
    .target(name: "CH93ShotCLIProtocol"),
    // Pixel edge measurement shared by the app (Screen Ruler, Annotate Measure) and the CLI
    // (`ch93shot measure`). Foundation, CoreGraphics and ImageIO only.
    .target(name: "CH93ShotMeasureCore"),
    .target(
      name: "CH93ShotCLIClient",
      dependencies: ["CH93ShotCLIProtocol"]
    ),
    .target(
      name: "CH93ShotCLICore",
      dependencies: [
        "CH93ShotCLIClient",
        "CH93ShotCLIProtocol",
        "CH93ShotMeasureCore",
        .product(name: "ArgumentParser", package: "swift-argument-parser"),
      ]
    ),
    .executableTarget(
      name: "CH93ShotCLIDev",
      dependencies: ["CH93ShotCLICore"]
    ),
    .testTarget(
      name: "CH93ShotCLIProtocolTests",
      dependencies: ["CH93ShotCLIProtocol"]
    ),
    .testTarget(
      name: "CH93ShotMeasureCoreTests",
      dependencies: ["CH93ShotMeasureCore"]
    ),
    .testTarget(
      name: "CH93ShotCLICoreTests",
      dependencies: ["CH93ShotCLICore", "CH93ShotCLIClient", "CH93ShotCLIProtocol", "CH93ShotMeasureCore"]
    ),
  ]
)

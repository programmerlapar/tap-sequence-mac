// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "TapSequenceMac",
  platforms: [.macOS(.v13)],
  products: [
    .library(name: "TapSequenceCore", targets: ["TapSequenceCore"]),
    .executable(name: "TapSequenceMac", targets: ["TapSequenceMac"]),
  ],
  targets: [
    .target(name: "TapSequenceCore"),
    .executableTarget(name: "TapSequenceMac", dependencies: ["TapSequenceCore"]),
    .testTarget(name: "TapSequenceCoreTests", dependencies: ["TapSequenceCore"]),
  ]
)

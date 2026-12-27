// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "NavieLab", platforms: [.macOS(.v14)],
  products: [
    .executable(name: "NavieLab", targets: ["NavieLab"]),
    .executable(name: "navie", targets: ["navie"]),
  ],
  targets: [
    .target(name: "NavieCore", linkerSettings: [.linkedLibrary("sqlite3")]),
    .executableTarget(name: "NavieLab", dependencies: ["NavieCore"]),
    .executableTarget(name: "navie", dependencies: ["NavieCore"]),
    .testTarget(name: "NavieLabTests", dependencies: ["NavieLab", "NavieCore"]),
    .testTarget(name: "NavieCoreTests", dependencies: ["NavieCore"]),
  ]
)

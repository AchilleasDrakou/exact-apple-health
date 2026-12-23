// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "AppleHealthCore",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [
    .library(name: "AppleHealthCore", targets: ["AppleHealthCore"])
  ],
  targets: [
    .target(name: "AppleHealthCore"),
    .testTarget(name: "AppleHealthCoreTests", dependencies: ["AppleHealthCore"]),
  ]
)

// swift-tools-version: 5.9
// The rules of AMS Stop Complaining: the 21-day count, the band's wrist, free days, the longest run, the stages
// from the book, how two copies of the file become one, and the links to other apps. No screens here, so
// `swift test --package-path Core` runs anywhere in seconds.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented values.
import PackageDescription

let package = Package(
    name: "StopCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "StopCore", targets: ["StopCore"])],
    targets: [
        .target(name: "StopCore"),
        .testTarget(name: "StopCoreTests", dependencies: ["StopCore"]),
    ]
)

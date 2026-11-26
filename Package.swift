// swift-tools-version: 6.0
// Spotter, the native app. Builds with the Command Line Tools alone (`swift build`, `swift test`); Xcode is optional.
import PackageDescription

let package = Package(
    name: "Spotter",
    platforms: [.macOS("26.0")],
    products: [.library(name: "SpotterCore", targets: ["SpotterCore"])],
    targets: [
        // everything that isn't UI: spotter files, settings, sources, values, state, alerts
        .target(name: "SpotterCore"),
        .testTarget(name: "SpotterCoreTests", dependencies: ["SpotterCore"], resources: [.copy("Fixtures")]),
    ]
)

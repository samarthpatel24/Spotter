// swift-tools-version: 6.0
// Spotter, the native app. Builds with the Command Line Tools alone (`swift build`, `swift test`); Xcode is optional.
import Foundation
import PackageDescription

// The Command Line Tools (Swift 6.4) keep Swift Testing's macro plugin in plugins/testing, which their build
// system doesn't pass to the compiler. Tests only; the app never needs it.
let testingPlugins = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
let testSettings: [SwiftSetting] = FileManager.default.fileExists(atPath: testingPlugins) ? [.unsafeFlags(["-plugin-path", testingPlugins])] : []

let package = Package(
    name: "Spotter",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "SpotterCore", targets: ["SpotterCore"]),
        .executable(name: "spotter", targets: ["spotter"]),
    ],
    targets: [
        // everything that isn't UI: spotter files, settings, sources, values, state, alerts
        .target(name: "SpotterCore"),
        // the command line: background jobs (spotter run), agent hooks, and later the MCP server
        .executableTarget(name: "spotter", dependencies: ["SpotterCore"]),
        // the menu bar app; tools/build-app.sh wraps it into Spotter.app
        .executableTarget(name: "SpotterApp", dependencies: ["SpotterCore"]),
        .testTarget(name: "SpotterCoreTests", dependencies: ["SpotterCore"], resources: [.copy("Fixtures")], swiftSettings: testSettings),
        // the app's engine end to end: files in, bar items and alerts out (the executable target, imported for testing)
        .testTarget(name: "SpotterAppTests", dependencies: ["SpotterApp", "SpotterCore"], swiftSettings: testSettings),
    ]
)

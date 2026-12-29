import Foundation
import Testing
@testable import SpotterApp
import SpotterCore

/// The engine end to end, on a folder of its own: a spotter file and its data file go in; what the bar shows and the
/// alerts that fire come out. The data is a file inside Spotter's folder, so it reads without an approval.
@MainActor @Suite(.serialized) struct EngineTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "spotter-engine-\(UUID().uuidString)")
    var dir: URL { root.appending(path: "spotters") }
    var data: URL { root.appending(path: "data.json") }

    func write(_ text: String, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    func until(_ ok: () -> Bool) async throws {
        for _ in 0..<80 where !ok() { try await Task.sleep(for: .milliseconds(50)) }
    }

    func spotter(off: Bool = false) -> String {
        #"{"name": "Latency", "icon": "globe", \#(off ? #""off": true,"# : "")"#
            + #""sources": {"d": {"url": "file://\#(data.path)", "every": "1s"}}, "bar": {"blocks": ["ms"]},"#
            + #""blocks": [{"id": "ms", "type": "value", "value": "ms"}], "alerts": [{"when": "ms", "above": 800, "say": "Slow"}]}"#
    }

    @Test func aReadingReachesTheBarAndACrossedLineFires() async throws {
        try write(#"{"ms": 212}"#, data)
        try write(spotter(), dir.appending(path: "api.json"))
        let engine = Engine(store: SpotterStore(dir: dir))
        var fired: [Firing] = []
        engine.onFire = { fired.append($0) }
        #expect(engine.shown["api"]?.bar.parts == [.number("—")])  // before the first reading
        try await until { engine.shown["api"]?.bar.parts == [.number("212")] }
        #expect(engine.shown["api"]?.bar.parts == [.number("212")])
        #expect(engine.shown["api"]?.bar.icon == "globe")
        #expect(fired.isEmpty)  // under the line: quiet

        try write(#"{"ms": 950}"#, data)
        try await until { !fired.isEmpty }
        #expect(fired.first?.spotter == "api" && fired.first?.say == "Slow")
        #expect(engine.shown["api"]?.bar.parts == [.number("950")])
        engine.runner.pause()
    }

    @Test func aSpotterTurnedOffLeavesTheBarAndStaysQuiet() async throws {
        try write(#"{"ms": 950}"#, data)
        try write(spotter(off: true), dir.appending(path: "api.json"))
        let engine = Engine(store: SpotterStore(dir: dir))
        var fired: [Firing] = []
        engine.onFire = { fired.append($0) }
        try await Task.sleep(for: .milliseconds(1500))
        #expect(engine.shown["api"] == nil && engine.runner.readings["api"] == nil && fired.isEmpty)

        try engine.store.turn("api", on: true)
        engine.runner.sync()
        try await until { engine.shown["api"]?.bar.parts == [.number("950")] }
        #expect(engine.shown["api"]?.bar.parts == [.number("950")])
        #expect(fired.isEmpty)  // over the line from its first reading: already true, so quiet
        engine.runner.pause()
    }
}

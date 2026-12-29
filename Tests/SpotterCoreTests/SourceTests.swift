import Foundation
import Testing
@testable import SpotterCore

/// Counts calls per URL. `http://t/ok` answers {"n": call}, `http://t/slow` does too after 0.3 s, anything else fails.
actor FakeWeb {
    var calls: [String: Int] = [:], out = 0, peak = 0
    func count(_ u: String) -> Int { calls[u, default: 0] }
    func hit(_ url: URL) async throws -> JSON {
        let u = url.absoluteString
        calls[u, default: 0] += 1
        let n = calls[u]!
        if u.contains("/slow") {
            out += 1; peak = max(peak, out)
            try await Task.sleep(for: .milliseconds(300))
            out -= 1
        }
        guard u.contains("/ok") || u.contains("/slow") else { throw URLError(.cannotConnectToHost) }
        return .object([("n", .number(Double(n))), ("url", .string(u))])
    }
}

func spotterFile(_ sources: String) -> String { #"{"name":"T","sources":{\#(sources)},"blocks":[]}"# }

@MainActor @Suite struct SourceTests {
    @Test func backOffDoublesUpToFiveMinutes() {
        #expect(SourceRunner.delay(every: 5, failures: 0) == 5)
        #expect(SourceRunner.delay(every: 5, failures: 1) == 5)
        #expect(SourceRunner.delay(every: 5, failures: 3) == 20)
        #expect(SourceRunner.delay(every: 5, failures: 99) == 300)
        #expect(SourceRunner.delay(every: 600, failures: 4) == 600)
    }

    @Test func aFileCantPollFasterThanOnceASecond() throws {
        let dir = tempFolder()
        try put(spotterFile(#""a":{"url":"http://t/ok","every":"0.01s"}"#), dir.appending(path: "t.json"))
        let r = SourceRunner(store: SpotterStore(dir: dir))
        #expect(r.every(try #require(r.store.spotters.first?.sources.first)) == 1)
    }

    @Test func runsSourcesBacksOffFailuresAndFallsBackToSettingsEvery() async throws {
        let dir = tempFolder()
        try put(spotterFile(#""a":{"url":"http://t/ok","every":"0.1s"},"b":{"url":"http://t/down","every":"0.1s"},"c":{"url":"http://t/ok?c"}"#), dir.appending(path: "t.json"))
        try put(#"{"every":"10s"}"#, dir.deletingLastPathComponent().appending(path: "settings.json"))
        let web = FakeWeb()
        let r = SourceRunner(store: SpotterStore(dir: dir), fetch: { try await web.hit($0.url!) }, minEvery: 0)
        r.start()
        // until ten good runs, not a fixed time, so a slow machine (CI) passes too
        for _ in 0..<100 where await web.count("http://t/ok") < 10 { try await Task.sleep(for: .milliseconds(50)) }
        r.pause()
        try await Task.sleep(for: .milliseconds(50))  // runs already out land

        let ok = await web.count("http://t/ok"), down = await web.count("http://t/down"), c = await web.count("http://t/ok?c")
        #expect(ok >= 10)                // every 0.1 s, rearmed after each run
        #expect(down >= 3 && down <= 6)  // 0.1, 0.2, 0.4, 0.8, 1.6 s apart: far fewer
        #expect(c == 1)                  // settings.json says every 10 s
        #expect(r.reading("t", "a")?.data?["n"]?.number == Double(ok) && r.reading("t", "a")?.error == nil)
        #expect(r.reading("t", "b")?.data == nil && r.reading("t", "b")?.error != nil && (r.reading("t", "b")?.failures ?? 0) >= 3)

        try await Task.sleep(for: .milliseconds(300))  // paused: nothing more starts
        #expect(await web.count("http://t/ok") == ok)
        r.resume()
        for _ in 0..<40 where await web.count("http://t/ok?c") < 2 { try await Task.sleep(for: .milliseconds(50)) }  // until it runs, not a fixed time
        #expect(await web.count("http://t/ok?c") == 2)  // wake runs everything at once, though its 10 s isn't up
        r.pause()
    }

    @Test func aSpotterTurnedOffStopsRunningAndKeepsItsFile() async throws {
        let dir = tempFolder()
        try put(spotterFile(#""a":{"url":"http://t/ok","every":"0.05s"}"#), dir.appending(path: "t.json"))
        let web = FakeWeb(), store = SpotterStore(dir: dir)
        let r = SourceRunner(store: store, fetch: { try await web.hit($0.url!) }, minEvery: 0)
        r.start()
        for _ in 0..<100 where await web.count("http://t/ok") < 2 { try await Task.sleep(for: .milliseconds(20)) }

        try store.turn("t", on: false)
        r.sync()
        #expect(store.spotter("t")?.off == true && store.on.isEmpty && r.readings["t"] == nil)
        try await Task.sleep(for: .milliseconds(100))  // a run already out may land
        let n = await web.count("http://t/ok")
        try await Task.sleep(for: .milliseconds(300))
        #expect(await web.count("http://t/ok") == n)  // off: nothing more runs

        try store.turn("t", on: true)
        r.sync()
        #expect(store.spotter("t")?.raw["off"] == nil)  // on again: the field is gone, not "off": false
        for _ in 0..<100 where await web.count("http://t/ok") == n { try await Task.sleep(for: .milliseconds(20)) }
        #expect(await web.count("http://t/ok") > n)
        r.pause()
        #expect(Spotter.check(try JSON.parse(#"{"name":"T","blocks":[],"off":"yes"}"#)) == "\"off\" must be true or false")
    }

    @Test func atMostFourRunsAtOnce() async throws {
        let dir = tempFolder()
        try put(spotterFile((1...8).map { #""s\#($0)":{"url":"http://t/slow?\#($0)","every":"5s"}"# }.joined(separator: ",")), dir.appending(path: "t.json"))
        let web = FakeWeb()
        let r = SourceRunner(store: SpotterStore(dir: dir), fetch: { try await web.hit($0.url!) }, minEvery: 0)
        r.start()
        for _ in 0..<100 where r.readings["t"]?.count != 8 { try await Task.sleep(for: .milliseconds(50)) }  // two rounds of 300 ms
        r.pause()
        #expect(await web.peak == 4)
        #expect(r.readings["t"]?.count == 8)  // everyone got a turn
    }

    @Test func changedSourcesResetAndDropStaleRuns() async throws {
        let dir = tempFolder()
        try put(spotterFile(#""a":{"url":"http://t/slow","every":"5s"}"#), dir.appending(path: "t.json"))
        let store = SpotterStore(dir: dir), web = FakeWeb()
        let r = SourceRunner(store: store, fetch: { try await web.hit($0.url!) }, minEvery: 0)
        r.start()
        try await Task.sleep(for: .milliseconds(100))  // the slow run is out
        try put(spotterFile(#""a":{"url":"http://t/ok","every":"5s"}"#), dir.appending(path: "t.json"))
        store.reload(); r.sync()
        #expect(r.readings["t"] == nil)
        for _ in 0..<100 where r.reading("t", "a")?.data == nil { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .milliseconds(400))  // the stale slow reply has landed by now, and must be dropped
        #expect(r.reading("t", "a")?.data?["url"]?.string == "http://t/ok")

        try FileManager.default.removeItem(at: dir.appending(path: "t.json"))
        store.reload(); r.sync()
        #expect(r.readings.isEmpty)
        r.pause()
    }

    @Test func appSourcesAndUnknownSchemes() async throws {
        let dir = tempFolder()
        try put(spotterFile(#""cc":{"url":"app://claude","every":"5s"},"x":{"url":"app://nothing"}"#), dir.appending(path: "t.json"))
        let r = SourceRunner(store: SpotterStore(dir: dir), fetch: { _ in .null })
        r.apps["claude"] = { .object([("sessions", .array([]))]) }
        r.start()
        for _ in 0..<40 where r.readings["t"]?.count != 2 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(r.reading("t", "cc")?.data?["sessions"] != nil)
        #expect(r.reading("t", "x")?.error == "Spotter can't read app://nothing")
        r.pause()
    }
}

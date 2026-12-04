import Foundation
import Testing
@testable import SpotterCore

/// A fresh `<tmp>/spotter-<uuid>/spotters` folder, with settings.json beside it.
func tempFolder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "spotter-\(UUID().uuidString)/spotters")
}

func put(_ text: String, _ url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: url, atomically: false, encoding: .utf8)
}

func ok(_ name: String) -> String { #"{"name":"\#(name)","blocks":[]}"# }

@MainActor @Suite struct StoreTests {
    @Test func ordersBySettingsThenIdAndWritesOrderBack() throws {
        let dir = tempFolder()
        for id in ["b", "a", "c"] { try put(ok(id), dir.appending(path: "\(id).json")) }
        try put(#"{"order":["c","gone"],"custom":1}"#, dir.deletingLastPathComponent().appending(path: "settings.json"))
        let s = SpotterStore(dir: dir)
        #expect(s.spotters.map(\.id) == ["c", "a", "b"])
        // written back in bar order, unknown keys kept
        let written = try String(contentsOf: s.settingsURL, encoding: .utf8)
        #expect(try JSON.parse(written).compact() == #"{"order":["c","a","b"],"custom":1}"#)
        #expect(s.reload().isEmpty)  // our own write is no change
    }

    @Test func readOnlyStoreChangesNothing() throws {
        let dir = tempFolder()
        #expect(SpotterStore(dir: dir, readOnly: true).spotters.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: dir.path))  // no folder made
        for id in ["b", "a"] { try put(ok(id), dir.appending(path: "\(id).json")) }
        let s = SpotterStore(dir: dir, readOnly: true)
        #expect(s.spotters.map(\.id) == ["a", "b"])
        #expect(!FileManager.default.fileExists(atPath: s.settingsURL.path))  // order not written back
        #expect(throws: SpotterStore.Failure.self) { try s.save(s.spotters[0]) }
        #expect(throws: SpotterStore.Failure.self) { try s.remove("a") }
    }

    @Test func brokenFileKeepsLastGoodAndNewBrokenFileIsAPlaceholder() throws {
        let dir = tempFolder()
        try put(ok("A"), dir.appending(path: "a.json"))
        try put("{ nope", dir.appending(path: "bad.json"))
        try put(ok("x"), dir.appending(path: "Not-An-Id.json"))
        let s = SpotterStore(dir: dir)
        #expect(s.spotters.map(\.id) == ["a", "bad"])
        #expect(s.placeholders == ["bad"] && s.errors["bad"]?.contains("line 1") == true)
        #expect(s.settings.order == ["a"])  // placeholders stay out of the order

        try put(#"{"name":"A","blocks":"no"}"#, dir.appending(path: "a.json"))
        #expect(s.reload().isEmpty)
        #expect(s.spotter("a")?.name == "A" && s.errors["a"] == "\"blocks\" must be a list")

        try put(ok("A2"), dir.appending(path: "a.json"))
        try put(ok("Bad"), dir.appending(path: "bad.json"))
        let ch = s.reload()
        #expect(ch.changed == ["a", "bad"] && ch.added.isEmpty)
        #expect(s.errors.isEmpty && s.placeholders.isEmpty && s.spotter("a")?.name == "A2")

        try FileManager.default.removeItem(at: dir.appending(path: "bad.json"))
        try put("{\n  \"name\": \"A2\",\n  \"blocks\": []\n}\n", dir.appending(path: "a.json"))  // same JSON, new text
        let ch2 = s.reload()
        #expect(ch2.removed == ["bad"] && ch2.changed.isEmpty && s.spotters.map(\.id) == ["a"])
    }

    @Test func preferencesComeAlongWhenTheBundleIDChanges() {
        let old = "spotter-test-old-\(UUID().uuidString)", me = "spotter-test-new-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: me)!
        defer { d.removePersistentDomain(forName: old); d.removePersistentDomain(forName: me) }
        d.setPersistentDomain(["approved-local-sources": ["run:abc"], "muted": ["ci": Date.distantFuture], "welcomed": true], forName: old)
        d.set(false, forKey: "welcomed")  // already set here: kept
        #expect(Preferences.bring(from: old, into: d, me: me) == 2)
        #expect(d.stringArray(forKey: "approved-local-sources") == ["run:abc"] && d.dictionary(forKey: "muted") != nil && !d.bool(forKey: "welcomed"))
        #expect(Preferences.bring(from: old, into: d, me: me) == 0)  // once
        #expect(Preferences.bring(from: old, into: d, me: old) == 0)  // the same app: nothing to do
    }

    @Test func settingsDefaultsAndBrokenSettings() throws {
        let dir = tempFolder()
        let s = SpotterStore(dir: dir)
        let d = s.settings
        #expect(d.switcher.label == "⌥Space" && d.theme == "native" && d.every == 5 && d.showIcon && !d.slots && d.quietHours.isEmpty)

        try put(#"{"switcher":"cmd+option+k","every":"30s","show_icon":false,"slots":true,"quiet_hours":"22:00-07:00"}"#, s.settingsURL)
        s.reload()
        #expect(s.settings.switcher.label == "⌥⌘K" && s.settings.every == 30 && !s.settings.showIcon && s.settings.slots)
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let at = { (h: Int, m: Int) in cal.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: h, minute: m))! }
        #expect(s.settings.inQuiet(at(23, 0), calendar: cal) && s.settings.inQuiet(at(6, 59), calendar: cal))
        #expect(!s.settings.inQuiet(at(7, 0), calendar: cal) && !s.settings.inQuiet(at(12, 0), calendar: cal))

        try put(#"{"switcher":"cmd+k",}"#, s.settingsURL)
        try put(ok("New"), dir.appending(path: "new.json"))
        s.reload()
        #expect(s.settingsError != nil && s.settings.switcher.label == "⌥⌘K")
        #expect(try String(contentsOf: s.settingsURL, encoding: .utf8) == #"{"switcher":"cmd+k",}"#)  // never written over
    }

    @Test func savesAtomicallyAndRemovesToTrash() throws {
        let dir = tempFolder()
        let s = SpotterStore(dir: dir)
        var sp = Spotter(id: "focus", raw: try JSON.parse(ok("Focus")))
        try s.save(sp)
        #expect(s.spotter("focus")?.name == "Focus")
        #expect(try String(contentsOf: dir.appending(path: "focus.json"), encoding: .utf8) == sp.raw.pretty())
        #expect(!FileManager.default.fileExists(atPath: dir.appending(path: ".focus.json.tmp").path))

        try put(ok("By hand"), dir.appending(path: "focus.json"))  // changed since the store loaded it
        var stale = sp
        stale.raw.set("name", .string("Mine"))
        #expect(throws: SpotterStore.Failure.self) { try s.save(stale) }
        #expect(try String(contentsOf: dir.appending(path: "focus.json"), encoding: .utf8) == ok("By hand"))
        s.reload()
        try s.save(stale)  // after a reload it saves
        #expect(throws: SpotterStore.Failure.self) { try s.save(Spotter(id: "focus", raw: stale.raw), expecting: "old text") }

        sp.raw.set("blocks", .string("no"))
        #expect(throws: SpotterStore.Failure.self) { try s.save(sp) }
        #expect(throws: SpotterStore.Failure.self) { try s.save(Spotter(id: "../x", raw: try JSON.parse(ok("X")))) }

        try s.remove("focus")
        #expect(s.spotters.isEmpty)  // like the web engine, a gone id stays in order until the order changes
        let trashed = try FileManager.default.contentsOfDirectory(atPath: dir.appending(path: ".trash").path)
        #expect(trashed.count == 1 && trashed[0].range(of: #"^focus-\d{8}-\d{6}\.json$"#, options: .regularExpression) != nil)
        #expect(throws: SpotterStore.Failure.self) { try s.remove("focus") }
    }

    @Test func watchSeesNewFilesAndEditsInPlace() async throws {
        let dir = tempFolder()
        let s = SpotterStore(dir: dir)
        var seen: [SpotterStore.Changes] = []
        s.onChange = { seen.append($0) }
        s.watch()
        try await Task.sleep(for: .milliseconds(200))  // let FSEvents start

        func waitFor(_ ok: () -> Bool) async throws {
            for _ in 0..<30 where !ok() { try await Task.sleep(for: .milliseconds(100)) }
            #expect(ok())
        }
        try put(ok("W"), dir.appending(path: "w.json"))
        try await waitFor { s.spotter("w")?.name == "W" }

        let h = try FileHandle(forWritingTo: dir.appending(path: "w.json"))  // in place: same inode
        try h.truncate(atOffset: 0); try h.write(contentsOf: Data(ok("W2").utf8)); try h.close()
        try await waitFor { s.spotter("w")?.name == "W2" }
        #expect(seen.first?.added == ["w"] && seen.contains { $0.changed == ["w"] })
        s.stopWatching()
    }

    @Test func freeIDsFromNames() throws {
        let dir = tempFolder()
        try put(#"{"name":"A","blocks":[]}"#, dir.appending(path: "api-health.json"))
        let store = SpotterStore(dir: dir)
        #expect(store.freeID(for: "API health") == "api-health-2")
        #expect(store.freeID(for: "Ünïcode ✨ CI / main") == "unicode-ci-main")
        #expect(store.freeID(for: "✨") == "spotter")
        #expect(SpotterStore.isID(store.freeID(for: String(repeating: "x", count: 99))))
    }

    @Test func theFolderIsPrivate() throws {
        let dir = tempFolder()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        _ = SpotterStore(dir: dir)
        #expect((try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? Int) == 0o700)
    }

    @Test func agentsTemplateSaysWhenASessionJustFinished() throws {
        let text = try #require(fixtures().first { $0.0 == "agents.json" }?.1)
        let rule = try #require(Spotter(id: "agents", raw: try JSON.parse(text)).alerts.last)
        let now = Date().timeIntervalSince1970
        let d = try JSON.parse(#"[{"project":"api","status":"done","ended":\#(now - 5)},{"project":"old","status":"done","ended":\#(now - 600)},{"project":"web","status":"working"}]"#)
        #expect(Evaluator().value(rule.when, data: d) == .string("api"))
    }
}

@Test func newerVersionsAreNumbersNotText() {
    #expect(Updates.isNewer("v0.10.0", than: "0.9.1"))
    #expect(Updates.isNewer("v1.0", than: "0.9.9") && Updates.isNewer("0.1.1", than: "0.1"))
    #expect(!Updates.isNewer("v0.1.0", than: "0.1.0") && !Updates.isNewer("v0.1", than: "0.1.0") && !Updates.isNewer("0.0.9", than: "0.1.0"))
}

import Foundation
import Testing
@testable import SpotterCore

@MainActor @Suite(.serialized) struct LocalTests {
    func approvals() -> Approvals { Approvals(defaults: UserDefaults(suiteName: "spotter-test-\(UUID().uuidString)")!) }

    func script(_ body: String, in dir: URL) throws -> String {
        let url = dir.appending(path: "s-\(UUID().uuidString.prefix(6)).sh")
        try put("#!/bin/sh\n" + body + "\n", url)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return url.path
    }

    func waitFor(_ ok: () -> Bool) async throws {
        for _ in 0..<40 where !ok() { try await Task.sleep(for: .milliseconds(50)) }
    }

    @Test func onlyPagesOnThisMacCountAsLocal() {
        for u in ["http://localhost:3000/", "http://127.0.0.1:8790/x", "http://[::1]:8080/", "http://app.localhost/"] { #expect(Local.onThisMac(URL(string: u)!), "\(u)") }
        for u in ["https://example.com/", "http://127.0.0.1.evil.com/", "http://localhost.evil.com/", "http://192.168.1.5/"] { #expect(!Local.onThisMac(URL(string: u)!), "\(u)") }
    }

    @Test func filesInsideSpotterAreReadFreelyOthersAskFirst() async throws {
        let dir = tempFolder(), root = dir.deletingLastPathComponent()
        let outside = FileManager.default.temporaryDirectory.appending(path: "spotter-out-\(UUID().uuidString)")
        try put(#"{"secret":1}"#, outside.appending(path: "s.json"))
        try FileManager.default.createDirectory(at: root.appending(path: "data"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: root.appending(path: "data/link.json").path, withDestinationPath: outside.appending(path: "s.json").path)
        try put("{\"n\":1}\nnot json\n{\"n\":2}\n{\"n\":3}\n", root.appending(path: "data/log.jsonl"))
        try put(spotterFile(#""log":{"url":"file://\#(root.path)/data/log.jsonl","lines":2},"out":{"url":"file://\#(outside.path)/s.json"},"link":{"url":"file://\#(root.path)/data/link.json"}"#), dir.appending(path: "t.json"))

        let r = SourceRunner(store: SpotterStore(dir: dir), approvals: approvals(), fetch: { _ in .null })
        r.start()
        try await waitFor { r.reading("t", "link") != nil && r.reading("t", "log") != nil }
        #expect(r.reading("t", "log")?.data?.compact() == #"[{"n":2},{"n":3}]"#)
        #expect(r.reading("t", "out")?.data == nil && r.reading("t", "out")?.error?.hasPrefix("waiting for your OK") == true)
        #expect(r.reading("t", "link")?.data == nil)  // a link out of the folder asks too
        #expect(r.pending.count == 1)  // both resolve to the same real file
        r.approve(try #require(r.pending.keys.first))
        try await waitFor { r.reading("t", "out")?.data != nil && r.reading("t", "link")?.data != nil }
        #expect(r.reading("t", "out")?.data?["secret"]?.number == 1 && r.reading("t", "link")?.data?["secret"]?.number == 1)
        r.pause()
    }

    @Test func aButtonRunsItsCommandOnlyAfterYourOK() async throws {
        let dir = tempFolder(), root = dir.deletingLastPathComponent(), mark = root.appending(path: "ran")
        let cmd = try script("touch '\(mark.path)'; echo '{\"ok\":true}'", in: root)
        try put(spotterFile(""), dir.appending(path: "t.json"))
        let r = SourceRunner(store: SpotterStore(dir: dir), approvals: approvals(), fetch: { _ in .null })
        await #expect(throws: SpotterStore.Failure.self) { try await r.act([cmd], spotter: "t") }
        #expect(!FileManager.default.fileExists(atPath: mark.path))
        #expect(r.pending.first?.value.what == "run " + cmd && r.pending.first?.value.spotter == "t")
        r.approve(try #require(r.pending.keys.first))
        #expect(try await r.act([cmd], spotter: "t")["ok"]?.bool == true)
        #expect(FileManager.default.fileExists(atPath: mark.path))
        try put("#!/bin/sh\necho changed\n", URL(fileURLWithPath: cmd))  // an edited script asks again
        await #expect(throws: SpotterStore.Failure.self) { try await r.act([cmd], spotter: "t") }
        #expect(Spotter.check(try JSON.parse(Data(#"{"name":"T","blocks":[{"id":"c","type":"table","rows":[],"columns":[],"actions":[{"label":"Go","run":[1]}]}]}"#.utf8)))?.contains("\"run\"") == true)
    }

    @Test func secretsGoOnlyToHostsYouAllowed() async throws {
        let dir = tempFolder(), root = dir.deletingLastPathComponent(), secrets = root.appending(path: "secrets.json")
        try put(#"{"gh":"tok123"}"#, secrets)
        try put(spotterFile(#""a":{"url":"https://api.github.com/x","headers":{"Authorization":"Bearer {secret:gh}","Accept":"json"}},"leak":{"url":"file://\#(secrets.path)"},"dir":{"url":"file://\#(root.path)"}"#), dir.appending(path: "t.json"))
        let seen = Sent()
        let r = SourceRunner(store: SpotterStore(dir: dir), approvals: approvals(), fetch: { req in await seen.add(req.allHTTPHeaderFields ?? [:]); return .object([]) })
        r.start()
        try await waitFor { r.reading("t", "a") != nil && r.reading("t", "leak") != nil && r.reading("t", "dir") != nil }
        #expect(r.reading("t", "leak")?.error == "secrets.json can't be a source")
        #expect(r.reading("t", "dir")?.data?.compact().contains("tok123") == false)  // a folder read skips it too
        #expect(r.reading("t", "a")?.error?.hasPrefix("waiting for your OK") == true)
        #expect(await seen.all.isEmpty)
        #expect(r.pending.first?.value.what == #"send your secret "gh" to api.github.com"#)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: secrets.path)
        r.approve(try #require(r.pending.keys.first))
        try await waitFor { r.reading("t", "a")?.error?.contains("chmod 600") == true }
        #expect(await seen.all.isEmpty)  // readable by others: refused, nothing sent
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: secrets.path)
        r.refresh("t")
        try await waitFor { r.reading("t", "a")?.data != nil }
        let sent = await seen.all.last
        #expect(sent?["Authorization"] == "Bearer tok123" && sent?["Accept"] == "json")
        r.pause()
        // and never in the clear
        #expect(Spotter.check(try JSON.parse(spotterFile(#""a":{"url":"http://api.github.com/x","headers":{"Authorization":"Bearer {secret:gh}"}}"#)))?.contains("only go over https") == true)
    }

    @Test func commandsNeedOKAgainAfterTheScriptChanges() async throws {
        let dir = tempFolder()
        let sh = try script(#"echo '{"v":1}'"#, in: dir.deletingLastPathComponent())
        try put(spotterFile(#""c":{"command":["\#(sh)"],"every":"0.1s"}"#), dir.appending(path: "t.json"))
        let r = SourceRunner(store: SpotterStore(dir: dir), approvals: approvals(), fetch: { _ in .null })
        r.start()
        try await waitFor { !r.pending.isEmpty }
        #expect(r.reading("t", "c")?.data == nil && r.pending.first?.value.what == "run \(sh)")
        r.approve(r.pending.keys.first!)
        try await waitFor { r.reading("t", "c")?.data != nil }
        #expect(r.reading("t", "c")?.data?["v"]?.number == 1)

        try put("#!/bin/sh\necho '{\"v\":2}'\n", URL(fileURLWithPath: sh))  // edited: asks again, never runs unseen
        try await waitFor { !r.pending.isEmpty }
        #expect(r.pending.count == 1 && r.reading("t", "c")?.data?["v"]?.number == 1)
        r.pause()
    }

    @Test func aScriptNamedByARelativePathIsPartOfTheApproval() throws {
        // `python3 x.py` runs x.py from the folder commands run in, so its contents count, as an absolute path's do
        let folder = FileManager.default.temporaryDirectory.appending(path: "spotter-rel-\(UUID().uuidString)")
        try put("print(1)\n", folder.appending(path: "x.py"))
        let before = Local.approvalKey(["python3", "x.py"], in: folder.path)
        try put("print(2)\n", folder.appending(path: "x.py"))
        #expect(Local.approvalKey(["python3", "x.py"], in: folder.path) != before)
        #expect(Local.approvalKey(["python3", "-u"], in: folder.path) == Local.approvalKey(["python3", "-u"], in: folder.path))
    }

    @Test func commandsRunWithoutAShellOrSpottersEnvironment() async throws {
        setenv("SPOTTER_TEST_SECRET", "hunter2", 1)
        let tmp = FileManager.default.temporaryDirectory.appending(path: "spotter-cmd-\(UUID().uuidString)")
        let sh = try script(#"printf '{"args":%s,"secret":"%s","home":"%s"}' "$#" "${SPOTTER_TEST_SECRET:-none}" "$HOME""#, in: tmp)
        let marker = tmp.appending(path: "pwned").path
        let out = try await Local.run(try #require(Spotter.argv(.string("\(sh) a;touch \(marker) $(id)"))))
        #expect(out["args"]?.number == 3)  // "a;touch", the marker path, "$(id)": plain words
        #expect(!FileManager.default.fileExists(atPath: marker))
        #expect(out["secret"]?.string == "none" && out["home"]?.string == NSHomeDirectory())

        let bad = try script("echo 'nope' >&2; exit 3", in: tmp)
        await #expect(throws: SpotterStore.Failure.self) { try await Local.run([bad]) }
        do { _ = try await Local.run([bad]) } catch { #expect("\(error)".hasSuffix("exited with 3: nope")) }
        await #expect(throws: SpotterStore.Failure.self) { try await Local.run(["/no/such/thing"]) }
    }

    @Test func aChildLeftRunningInTheBackgroundDoesntHoldTheRun() async throws {
        let tmp = FileManager.default.temporaryDirectory.appending(path: "spotter-bg-\(UUID().uuidString)")
        let sh = try script(#"sleep 30 & echo '{"ok":1}'"#, in: tmp)  // the sleep keeps the output pipe open
        let start = Date()
        let out = try await Local.run([sh])
        #expect(out["ok"]?.number == 1)
        #expect(Date().timeIntervalSince(start) < 5)  // not the sleep's 30 s, nor the 20 s time-out
    }

    @Test func foldersReadAsAListOfTheirJSONFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "spotter-folder-\(UUID().uuidString)")
        try put(#"{"name":"b","status":"running"}"#, dir.appending(path: "b.json"))
        try put(#"{"name":"a"}"#, dir.appending(path: "a.json"))
        try put("{ broken", dir.appending(path: "c.json"))
        try put("[1]", dir.appending(path: "d.json"))
        try put(#"{"x":1}"#, dir.appending(path: ".hidden.json"))
        try put("log", dir.appending(path: "a.log"))
        let outside = FileManager.default.temporaryDirectory.appending(path: "spotter-out-\(UUID().uuidString).json")
        try put(#"{"secret":1}"#, outside)
        try FileManager.default.createSymbolicLink(atPath: dir.appending(path: "link.json").path, withDestinationPath: outside.path)
        try put(#"{"deep":1}"#, dir.appending(path: "sub.json/x.json"))  // a folder named like a file
        #expect(try Local.read(dir.path, lines: nil).data.compact() == #"[{"_id":"a","name":"a"},{"_id":"b","name":"b","status":"running"}]"#)
    }

    @Test func foldersStayWithinTheirBudgetNewestFirst() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "spotter-budget-\(UUID().uuidString)")
        let pad = String(repeating: "x", count: 900_000)
        for i in 1...6 {
            let f = dir.appending(path: "f\(i).json")
            try put(#"{"n":\#(i),"pad":"\#(pad)"}"#, f)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: Double(i - 10) * 60)], ofItemAtPath: f.path)
        }
        let r = try Local.read(dir.path, lines: nil)
        #expect(r.data.array?.compactMap { $0["n"]?.number } == [3, 4, 5, 6])  // the 4 newest fit in 4 MB
        #expect(r.note == "showing the newest 4 of 6 files (a folder reads at most 500 files and 4 MB)")
    }

    @Test func checksSourceShapes() throws {
        func c(_ s: String) throws -> String? { Spotter.check(try JSON.parse(#"{"name":"A","blocks":[],"sources":{"s":\#(s)}}"#)) }
        #expect(try c(#"{"command":"~/bin/x.sh --json"}"#) == nil)
        #expect(try c(#"{"command":["/bin/x", 3]}"#)?.contains("must be text or a list of text") == true)
        #expect(try c(#"{"command":"x","url":"http://a"}"#)?.contains("use one") == true)
        #expect(try c(#"{"url":"file://~/x.jsonl","lines":50}"#) == nil)
        #expect(try c(#"{"url":"file://relative.json"}"#)?.contains("file://~/data.json") == true)
        #expect(Local.path("file://~/a%20b.json") == NSHomeDirectory() + "/a b.json")
    }
}

actor Sent {
    var all: [[String: String]] = []
    func add(_ h: [String: String]) { all.append(h) }
}

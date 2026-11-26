import Synchronization
import Foundation
import Testing
@testable import SpotterCore

@Suite(.serialized) struct JobTests {
    func folder() -> URL { FileManager.default.temporaryDirectory.appending(path: "spotter-jobs-\(UUID().uuidString)") }

    func job(_ argv: [String], in dir: URL, id: String = "t") throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        Jobs.write(.object([("name", .string("T")), ("command", .array(argv.map(JSON.string))), ("folder", .string(dir.path)),
                            ("status", .string("starting")), ("started", Jobs.now), ("supervisor", .number(Double(getpid())))]), id, in: dir)
    }

    @Test func recordsHowAJobEnded() throws {
        let dir = folder()
        try job(["sh", "-c", #"printf '\033[32mready\033[0m on 3000\n'; pwd; exit 3"#], in: dir)
        Jobs.supervise("t", in: dir)
        let j = try #require(Jobs.read("t", in: dir))
        #expect(j["status"]?.string == "failed" && j["exit"]?.number == 3 && j["ended"] != nil)
        #expect(j["tail"]?.array?.compactMap(\.string) == ["ready on 3000", Local.real(dir.path)])  // no colour codes; ran in its folder
        try job(["true"], in: dir, id: "ok")
        Jobs.supervise("ok", in: dir)
        #expect(Jobs.read("ok", in: dir)?["status"]?.string == "done")
    }

    @Test func stopEndsTheJobAndWhatItStarted() async throws {
        let dir = folder()
        try job(["sh", "-c", "sleep 30 & sleep 30"], in: dir)
        let done = Task.detached { Jobs.supervise("t", in: dir) }
        for _ in 0..<40 where Jobs.read("t", in: dir)?["status"]?.string != "running" { try await Task.sleep(for: .milliseconds(50)) }
        let pid = try #require(Jobs.read("t", in: dir)?["pid"]?.number.map(pid_t.init))
        try Jobs.stop("t", in: dir)
        await done.value
        #expect(Jobs.read("t", in: dir)?["status"]?.string == "stopped")
        #expect(kill(-pid, 0) != 0)  // the background sleep went too
        #expect(throws: SpotterStore.Failure.self) { try Jobs.stop("t", in: dir) }
    }

    @MainActor @Test func theJobsSpotterShowsAFailedJob() throws {
        let dir = folder()
        try job(["sh", "-c", "echo boom; exit 1"], in: dir)
        Jobs.supervise("t", in: dir)
        let text = try #require(fixtures().first { $0.0 == "jobs.json" }?.1)
        let s = Spotter(id: "jobs", raw: try JSON.parse(text)), eval = Evaluator()
        let readings = ["jobs": SourceRunner.Reading(data: try Local.read(dir.path, lines: nil).data, at: Date())]
        #expect(s.state(fileError: nil, readings: readings, eval: eval) == SpotterState(text: "Failed", tone: .bad))
        #expect(s.subtitle(placeholder: false, readings: readings, eval: eval) == "0 running")
        #expect(eval.value(s.alerts[0].when, data: readings["jobs"]?.data) == .string("T"))
    }

    @Test func stopNeverClaimsSuccessItCannotConfirm() throws {
        let dir = folder()
        try job(["x"], in: dir)
        let pid = try Jobs.spawn(["sleep", "30"], cwd: dir.path, newGroup: true, quiet: true)  // a job nobody supervises
        Jobs.update("t", in: dir) { $0.set("status", .string("running")); $0.set("pid", .number(Double(pid))) }
        #expect(throws: SpotterStore.Failure.self) { try Jobs.stop("t", in: dir) }  // ended, but no record of it
        #expect(kill(pid, 0) != 0 || { var s: Int32 = 0; return waitpid(pid, &s, WNOHANG) == pid }())
        for bad in [0, 1] {
            Jobs.update("t", in: dir) { $0.set("pid", .number(Double(bad))) }
            #expect(throws: SpotterStore.Failure.self) { try Jobs.stop("t", in: dir) }  // refused before any signal
        }
    }

    @MainActor @Test func aStaleHeartbeatReadsAsLost() throws {
        let dir = folder()
        try job(["true"], in: dir)
        Jobs.supervise("t", in: dir)
        #expect(Jobs.read("t", in: dir)?["seen"]?.number != nil)
        Jobs.update("t", in: dir) { $0.set("status", .string("running")); $0.set("seen", .number(Date().timeIntervalSince1970 - 60)) }
        let text = try #require(fixtures().first { $0.0 == "jobs.json" }?.1)
        let s = Spotter(id: "jobs", raw: try JSON.parse(text)), eval = Evaluator()
        let readings = ["jobs": SourceRunner.Reading(data: try Local.read(dir.path, lines: nil).data, at: Date())]
        #expect(s.state(fileError: nil, readings: readings, eval: eval).text == "Failed")
        #expect(s.subtitle(placeholder: false, readings: readings, eval: eval) == "0 running")
    }

    @Test func aProcessIsItsPidAndStartTime() throws {
        let me = Double(getpid()), start = try #require(Jobs.started(getpid()))
        #expect(Jobs.same(me, start) && Jobs.same(me, nil))
        #expect(!Jobs.same(me, start - 60))  // same pid, another process: a reused pid
        #expect(!Jobs.same(999_999, nil) && !Jobs.same(1, nil))
    }

    @Test func cleanupKeepsAJobThatMayStillRun() throws {
        let dir = folder()
        let old = Date().timeIntervalSince1970 - 3 * 86400, me = Double(getpid()), start = try #require(Jobs.started(getpid()))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sleeper = try Jobs.spawn(["sleep", "30"], cwd: dir.path, newGroup: true, quiet: true)
        defer { kill(-sleeper, SIGKILL) }
        let cases: [(String, [(String, JSON)], Bool)] = [
            ("asleep", [("status", .string("running")), ("supervisor", .number(me)), ("supervisor_started", .number(start))], true),  // stale heartbeat, live supervisor
            ("orphan", [("status", .string("running")), ("supervisor", .number(999_999)), ("pid", .number(Double(sleeper))), ("pid_started", .number(Jobs.started(sleeper)!))], true),
            ("gone", [("status", .string("running")), ("supervisor", .number(999_999)), ("pid", .number(999_998))], false),
            ("reused", [("status", .string("done")), ("supervisor", .number(me)), ("supervisor_started", .number(start - 60)), ("pid", .number(999_998))], false),
        ]
        for (id, fields, _) in cases { Jobs.write(.object([("name", .string(id)), ("started", .number(old)), ("seen", .number(old))] + fields), id, in: dir) }
        Jobs.cleanUp(in: dir)
        for (id, _, kept) in cases { #expect((Jobs.read(id, in: dir) != nil) == kept, "\(id)") }
    }

    @Test func stopEndsAJobWhoseSupervisorDied() throws {
        let dir = folder()
        try job(["x"], in: dir)
        let pid = try Jobs.spawn(["sleep", "30"], cwd: dir.path, newGroup: true, quiet: true)
        Jobs.update("t", in: dir) {
            $0.set("status", .string("running")); $0.set("supervisor", .number(999_999))
            $0.set("pid", .number(Double(pid))); $0.set("pid_started", .number(Jobs.started(pid)!))
        }
        try Jobs.stop("t", in: dir)
        var s: Int32 = 0
        _ = waitpid(pid, &s, 0)
        #expect(Jobs.read("t", in: dir)?["status"]?.string == "stopped" && Jobs.read("t", in: dir)?["ended"] != nil)
    }

    /// The CLI (Swift) and the Jobs spotter (JavaScript) must read every record the same way.
    @MainActor @Test func everyReaderAgreesOnAJobsStatus() throws {
        let now = Date().timeIntervalSince1970
        let records: [(String, String)] = [
            (#"{"status":"running","seen":\#(now - 2)}"#, "running"), (#"{"status":"running","seen":\#(now - 60)}"#, "lost"),
            (#"{"status":"running"}"#, "lost"), (#"{"status":"starting"}"#, "lost"), (#"{"status":"starting","seen":\#(now)}"#, "starting"),
            (#"{"status":"done","seen":1}"#, "done"), (#"{"status":"failed"}"#, "failed"),
        ]
        let text = try #require(fixtures().first { $0.0 == "jobs.json" }?.1)
        let column = try #require(Spotter(id: "jobs", raw: try JSON.parse(text)).blocks[0]["columns"]?[1]?["value"])
        let eval = Evaluator()
        for (r, want) in records {
            let j = try JSON.parse(r)
            #expect(Jobs.status(j, now: now) == want, "\(r)")
            #expect(eval.value(column, data: nil, row: j)?.string == want, "\(r)")
        }
        // listing reads only: a record from before heartbeats reads lost but stays as written
        let dir = folder()
        try job(["x"], in: dir)
        Jobs.update("t", in: dir) { $0.set("status", .string("running")) }
        #expect(Jobs.list(in: dir).first?.job["status"]?.string == "lost")
        #expect(Jobs.read("t", in: dir)?["status"]?.string == "running")
    }

    @Test func idsAreClaimedOnceEvenAtTheSameMoment() throws {
        let dir = folder()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        #expect(try Jobs.reserve("Dev server!", .object([]), in: dir) == "dev-server")
        #expect(try Jobs.reserve("dev server", .object([]), in: dir) == "dev-server-2")
        #expect(try Jobs.reserve("--", .object([]), in: dir) == "job" && Jobs.reserve("日本", .object([]), in: dir) == "job-2")
        let ids = Mutex<[String]>([])
        DispatchQueue.concurrentPerform(iterations: 20) { _ in
            let id = try! Jobs.reserve("race", .object([("n", .number(1))]), in: dir)
            ids.withLock { $0.append(id) }
        }
        #expect(Set(ids.withLock { $0 }).count == 20)
        #expect(Jobs.read("race-7", in: dir)?["n"]?.number == 1)
    }
}

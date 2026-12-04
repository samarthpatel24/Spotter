import Synchronization
import Foundation
import Testing
@testable import SpotterCore

@Suite(.serialized) struct JobTests {
    @Test func readsProgressFromOutput() {
        let p = { (l: [String]) in Jobs.progress(l).map { "\($0.done)/\($0.total)" } }
        #expect(p(["[23/500] q1521 1219+555 tok 15.1s stop"]) == "23.0/500.0")
        #expect(p([" 45%|████▌     | 450/1000 [00:10<00:12, 3.2it/s]"]) == "450.0/1000.0")  // tqdm: the count wins
        #expect(p(["Downloading 45.5%"]) == "45.5/100.0")
        #expect(p(["[1/4] first", "nothing here"]) == "1.0/4.0")  // the newest line that has any
        #expect(p(["built 12/03/2026", "GET /api/1/2", "9/4 is not progress"]) == nil)
        var j = JSON.object([])
        Jobs.noteProgress(&j, lines: ["[1/4]"], at: 100)
        #expect(j["progress"]?["done"] == .number(1) && j["progress"]?["eta"] == nil)
        Jobs.noteProgress(&j, lines: ["[3/4]"], at: 110)
        #expect(j["progress"]?["eta"] == .number(115))  // 2 in 10 s, 1 to go
        Jobs.noteProgress(&j, lines: ["[1/4] second pass"], at: 120)
        #expect(j["progress"]?["eta"] == nil && j["progress_from"] == .array([.number(120), .number(1)]))
    }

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




    /// A process in its own group, as a job's command runs, for tests: (pid, start time).
    func sleeper(_ dir: URL) throws -> (Double, Double) {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let pid = try Jobs.spawn(["sleep", "30"], cwd: dir.path, newGroup: true, quiet: true)
        return (Double(pid), try #require(Jobs.started(pid)))
    }

    @Test func aProcessIsItsPidAndItsStartTime() throws {
        let me = Double(getpid()), start = try #require(Jobs.started(getpid()))
        #expect(Jobs.process(me, started: start) == .alive)
        #expect(Jobs.process(me, started: start - 60) == .gone)  // same pid, another process: a reused pid
        #expect(Jobs.process(me, started: nil) == .unknown)      // an old record can't tell
        #expect(Jobs.process(999_999, started: nil) == .gone && Jobs.process(1, started: nil) == .gone)
    }

    @Test func cleanupDeletesOnlyWhatIsConfirmedGone() throws {
        let dir = folder()
        let old = Date().timeIntervalSince1970 - 3 * 86400, me = Double(getpid()), start = try #require(Jobs.started(getpid()))
        let (pid, pidStart) = try sleeper(dir)
        defer { kill(-pid_t(pid), SIGKILL) }
        let gone: [(String, JSON)] = [("supervisor", .number(999_999)), ("pid", .number(999_998))]
        let cases: [(String, [(String, JSON)], Bool)] = [
            ("asleep", [("supervisor", .number(me)), ("supervisor_started", .number(start))], true),  // stale heartbeat, live supervisor
            ("orphan", [("supervisor", .number(999_999)), ("pid", .number(pid)), ("pid_started", .number(pidStart))], true),
            ("legacy", [("supervisor", .number(me)), ("pid", .number(999_998))], true),  // can't verify: kept
            ("legacy-group", [("supervisor", .number(999_999)), ("pid", .number(pid))], true),
            ("gone", gone, false),
            ("reused", [("supervisor", .number(me)), ("supervisor_started", .number(start - 60)), ("pid", .number(999_998))], false),
        ]
        for (id, fields, _) in cases {
            Jobs.write(.object([("name", .string(id)), ("status", .string("running")), ("started", .number(old)), ("seen", .number(old))] + fields), id, in: dir)
        }
        Jobs.cleanUp(in: dir)
        for (id, _, kept) in cases { #expect((Jobs.read(id, in: dir) != nil) == kept, "\(id)") }
    }

    @Test func stopSignalsOnlyAVerifiedGroup() throws {
        let dir = folder()
        try job(["x"], in: dir)
        let (pid, pidStart) = try sleeper(dir)
        defer { kill(-pid_t(pid), SIGKILL) }
        Jobs.update("t", in: dir) { $0.set("status", .string("running")); $0.set("supervisor", .number(999_999)); $0.set("pid", .number(pid)) }
        #expect(throws: SpotterStore.Failure.self) { try Jobs.stop("t", in: dir) }  // an old record: never signalled
        #expect(Jobs.started(pid_t(pid)) != nil)
        Jobs.update("t", in: dir) { $0.set("pid_started", .number(pidStart - 60)) }  // the pid now belongs to another process
        #expect(throws: SpotterStore.Failure.self) { try Jobs.stop("t", in: dir) }
        #expect(Jobs.started(pid_t(pid)) != nil)
        for bad in [0, 1] {
            Jobs.update("t", in: dir) { $0.set("pid", .number(Double(bad))) }
            #expect(throws: SpotterStore.Failure.self) { try Jobs.stop("t", in: dir) }
        }
        // verified, with its supervisor gone: stopped, and recorded by stop itself
        Jobs.update("t", in: dir) { $0.set("pid", .number(pid)); $0.set("pid_started", .number(pidStart)) }
        try Jobs.stop("t", in: dir)
        var st: Int32 = 0
        _ = waitpid(pid_t(pid), &st, 0)
        #expect(Jobs.read("t", in: dir)?["status"]?.string == "stopped")
    }

    @Test func stopEndsWhatAJobLeftRunning() throws {
        let dir = folder()
        try job(["sh", "-c", "sleep 30 & exit 0"], in: dir)  // its first process ends at once; the sleep stays
        Jobs.supervise("t", in: dir)
        let j = try #require(Jobs.read("t", in: dir))
        #expect(j["status"]?.string == "done" && Jobs.group(j) == .alive)  // in the job's group and session
        try Jobs.stop("t", in: dir)
        #expect(Jobs.group(j) == .gone)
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
        let column = try #require(Spotter(id: "jobs", raw: try JSON.parse(text)).blocks[0]["columns"]?.array?.first { $0["label"]?.string == "Status" }?["value"])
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

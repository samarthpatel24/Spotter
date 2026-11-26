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
        let readings = ["jobs": SourceRunner.Reading(data: try Local.read(dir.path, lines: nil), at: Date())]
        #expect(s.state(fileError: nil, readings: readings, eval: eval) == SpotterState(text: "Failed", tone: .bad))
        #expect(s.subtitle(placeholder: false, readings: readings, eval: eval) == "0 running")
        #expect(eval.value(s.alerts[0].when, data: readings["jobs"]?.data) == .string("T"))
    }

    @Test func runningJobWithoutItsSupervisorIsLost() throws {
        let dir = folder()
        try job(["x"], in: dir)
        Jobs.update("t", in: dir) { $0.set("status", .string("running")); $0.set("supervisor", .number(99999)); $0.set("started", .number(1)) }
        #expect(Jobs.list(in: dir).first?.job["status"]?.string == "lost")
    }

    @Test func ids() throws {
        let dir = folder()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        #expect(Jobs.newID("Dev server!", in: dir) == "dev-server")
        Jobs.write(.object([]), "dev-server", in: dir)
        #expect(Jobs.newID("dev server", in: dir) == "dev-server-2")
        #expect(Jobs.newID("--", in: dir) == "job" && Jobs.newID("日本", in: dir) == "job")
    }
}

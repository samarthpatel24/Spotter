import Foundation
import Testing
@testable import SpotterCore

@Suite struct TaskTests {
    @Test func aTaskFromStartToDone() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "spotter-tasks-\(UUID().uuidString)")
        let id = try Tasks.start("Migrate tables", of: 120, cwd: "/Users/me/api", in: dir)
        let second = try Tasks.start("Migrate tables", of: nil, in: dir)
        #expect(id == "migrate-tables" && second == "migrate-tables-2")
        try Tasks.update(id, "40", note: "users done, token=abc123 then orders", in: dir)
        var j = try #require(JSON.load(dir.appending(path: id + ".json")))
        #expect(j["done"] == .number(40) && j["total"] == .number(120) && j["status"]?.string == "running" && j["project"]?.string == "api")
        #expect(j["note"]?.string == "users done, token=••• then orders")
        try Tasks.update(id, "done", note: nil, in: dir)
        j = try #require(JSON.load(dir.appending(path: id + ".json")))
        #expect(j["status"]?.string == "done" && j["done"] == .number(120))
        #expect(throws: (any Error).self) { try Tasks.update(id, "lots", note: nil, in: dir) }
        #expect(throws: (any Error).self) { try Tasks.update("../x", "1", note: nil, in: dir) }
        let mode = try FileManager.default.attributesOfItem(atPath: dir.appending(path: id + ".json").path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        #expect(Tasks.list(in: dir).first?["note"] == nil)  // the MCP gets statuses, not notes

        // finished: gone after a day; still running: kept for a week
        Tasks.cleanUp(in: dir, now: Date().timeIntervalSince1970 + 2 * 86400)
        #expect(!Tasks.exists(id, in: dir) && Tasks.exists("migrate-tables-2", in: dir))
    }

    @MainActor @Test func theTasksSpotterFlagsFailedAndStalledWork() throws {
        let text = try #require(fixtures().first { $0.0 == "tasks.json" }?.1)
        let s = Spotter(id: "tasks", raw: try JSON.parse(text)), e = Evaluator(), now = Date().timeIntervalSince1970
        let d = try JSON.parse(#"[{"name":"A","status":"running","done":1,"total":4,"updated":\#(now)},{"name":"B","status":"running","done":3,"updated":\#(now - 4000)},{"name":"C","status":"done","updated":\#(now)}]"#)
        #expect(e.value(s.alerts[0].when, data: d) == .string("B"))
        #expect(e.value(s.status.word, data: d) == .string("stalled"))
        #expect(e.value(s.blocks[0]["columns"]?[1]?["value"], data: d, row: d[0]) == .string("25%"))
    }
}

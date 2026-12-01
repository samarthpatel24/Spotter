import Foundation

/// Long work an agent reports as it goes: `spotter task "Migrate tables" --of 120` prints an id, `spotter task <id> 40`
/// moves it on, `spotter task <id> done` (or `failed "why"`) ends it. One file per task in `tasks/`, private to you,
/// read by the Tasks spotter. Nothing is worked out here: a task that stops updating reads as stalled in the spotter.
public enum Tasks {
    public static var dir: URL { SpotterStore.defaultDir.deletingLastPathComponent().appending(path: "tasks") }
    static let noteMax = 120

    static func file(_ id: String, in dir: URL) -> URL { dir.appending(path: id + ".json") }
    public static func exists(_ id: String, in dir: URL = dir) -> Bool { SpotterStore.isID(id) && FileManager.default.fileExists(atPath: file(id, in: dir).path) }

    /// Starts a task and returns its id ("Migrate tables" → "migrate-tables", then -2…).
    public static func start(_ name: String, of total: Double?, cwd: String = FileManager.default.currentDirectoryPath, in dir: URL = dir) throws -> String {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        cleanUp(in: dir)
        let now = JSON.number(Date().timeIntervalSince1970.rounded())
        var j = JSON.object([("name", .string(String(Agents.hideTokens(name).prefix(80)))), ("status", .string("running")), ("done", .number(0))])
        if let total { j.set("total", .number(total)) }
        j.set("project", .string(URL(fileURLWithPath: cwd).lastPathComponent))
        j.set("started", now)
        j.set("updated", now)
        return try Jobs.reserve(name, j, in: dir, fallback: "task")
    }

    /// `step` is a number of steps done, `done` or `failed`; `note` says what is happening (at most 120 characters).
    public static func update(_ id: String, _ step: String, note: String?, in dir: URL = dir) throws {
        guard exists(id, in: dir), var j = JSON.load(file(id, in: dir)) else { throw SpotterStore.Failure(message: "no task \"\(id)\"") }
        switch step {
        case "done":
            j.set("status", .string("done"))
            if let t = j["total"]?.number { j.set("done", .number(t)) }
        case "failed": j.set("status", .string("failed"))
        default:
            guard let n = Double(step), n >= 0, n.isFinite else { throw SpotterStore.Failure(message: "say how many steps are done (a number), done, or failed") }
            j.set("done", .number(n))
            j.set("status", .string("running"))
        }
        if let note { j.set("note", .string(String(Agents.hideTokens(note).prefix(noteMax)))) }
        j.set("updated", .number(Date().timeIntervalSince1970.rounded()))
        j.savePrivately(to: file(id, in: dir))
    }

    /// Finished tasks go after a day, unfinished ones after a week without an update.
    static func cleanUp(in dir: URL, now: Double = Date().timeIntervalSince1970) {
        for n in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where n.hasSuffix(".json") {
            let f = dir.appending(path: n)
            guard let j = JSON.load(f), let u = j["updated"]?.number else { continue }
            if now - u > (j["status"]?.string == "running" ? 7 : 1) * 86400 { try? FileManager.default.removeItem(at: f) }
        }
    }

    /// For `spotter mcp`: each task's name, status and progress. Notes stay out.
    public static func list(in dir: URL = dir) -> [JSON] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }.sorted().compactMap { n in
            JSON.load(dir.appending(path: n)).map { j in .object([("id", .string(String(n.dropLast(5))))] + ["name", "status", "done", "total", "updated"].map { ($0, j[$0] ?? .null) }) }
        }
    }
}

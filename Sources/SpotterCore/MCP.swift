import Foundation

/// `spotter mcp`: a read-only MCP server on stdin and stdout (one JSON-RPC message per line), so an agent can see your
/// spotters. It never runs sources: `state` reads the snapshot the running app keeps in `state.json`.
/// Small by design: statuses, timestamps and exit codes; never source values, commands, log lines or prompts.
@MainActor public enum MCP {
    static let version = "2025-06-18"

    static let tools: JSON = .array([
        tool("guide", "How to write a spotter file: every field, source, value, block type, alert and icon, with recipes and rules. Read it before writing or changing one.", [:]),
        tool("list", "Your spotters: id, name, and the problem if a file is broken.", [:]),
        tool("get", "One spotter file as written.", ["id": "The spotter's id (its file name without .json)."], required: ["id"]),
        tool("check", "Check spotter file text before writing it: \"ok\" or what is wrong.", ["text": "The whole file, as JSON text."], required: ["text"]),
        tool("state", "What the menu bar shows now: each spotter's status word and when it last updated, plus background jobs, agent sessions and tasks (statuses only).", [:]),
    ])

    static func tool(_ name: String, _ about: String, _ props: [String: String], required: [String] = []) -> JSON {
        .object([("name", .string(name)), ("description", .string(about)),
                 ("inputSchema", .object([("type", .string("object")),
                                          ("properties", .object(props.sorted { $0.key < $1.key }.map { ($0.key, .object([("type", .string("string")), ("description", .string($0.value))])) })),
                                          ("required", .array(required.map(JSON.string)))]))])
    }

    /// One message in, at most one line out (nothing for a notification).
    public static func handle(_ line: String, store: SpotterStore) -> String? {
        guard let m = try? JSON.parse(line) else { return reply(.null, error: (-32700, "not JSON")) }
        let id = m["id"], method = m["method"]?.string ?? ""
        guard let id, id != .null else { return nil }  // a notification (initialized, cancelled): nothing to say
        switch method {
        case "initialize":
            return reply(id, result: .object([("protocolVersion", .string(m["params"]?["protocolVersion"]?.string ?? version)),
                                              ("capabilities", .object([("tools", .object([]))])),
                                              ("serverInfo", .object([("name", .string("spotter")), ("version", .string(Updates.current))])),
                                              ("instructions", .string("Spotter shows JSON files in ~/.config/spotter/spotters/ as Mac menu bar items. Call guide before writing or changing one, check the text before saving it, and write the file yourself; this server only reads."))]))
        case "ping": return reply(id, result: .object([]))
        case "tools/list": return reply(id, result: .object([("tools", tools)]))
        case "tools/call":
            let args = m["params"]?["arguments"]
            let (text, bad) = call(m["params"]?["name"]?.string ?? "", args, store: store)
            return reply(id, result: .object([("content", .array([.object([("type", .string("text")), ("text", .string(text))])])), ("isError", .bool(bad))]))
        default: return reply(id, error: (-32601, "no method \(method)"))
        }
    }

    static func call(_ name: String, _ args: JSON?, store: SpotterStore) -> (String, Bool) {
        store.reload()
        switch name {
        case "guide":
            return (Guide.text, false)
        case "list":
            let rows: [JSON] = store.spotters.map { s in
                .object([("id", .string(s.id)), ("name", .string(s.name))] + (store.errors[s.id].map { [("problem", JSON.string($0))] } ?? []))
            }
            return (JSON.array(rows).pretty(), false)
        case "get":
            guard let id = args?["id"]?.string, SpotterStore.isID(id),
                  let text = try? String(contentsOf: store.dir.appending(path: id + ".json"), encoding: .utf8) else { return ("no spotter with that id", true) }
            return (text, false)
        case "check":
            guard let text = args?["text"]?.string else { return ("send the file as text", true) }
            do { return (Spotter.check(try JSON.parse(text)) ?? "ok", false) } catch { return ("not JSON: \(error.message)", false) }
        case "state":
            return (state(store: store).pretty(), false)
        default: return ("no tool \(name)", true)
        }
    }

    /// The app's snapshot (if it runs), jobs and agent sessions: statuses and times only.
    static func state(store: SpotterStore, jobs: URL = Jobs.dir, agents: URL = Agents.dir, tasks: URL = Tasks.dir) -> JSON {
        let running = Agents.appRunning(in: agents)
        let snap = running ? JSON.load(store.stateURL) : nil
        let js: [JSON] = Jobs.list(in: jobs).map { id, j in
            .object([("id", .string(id)), ("name", j["name"] ?? .string(id)), ("status", .string(Jobs.status(j))), ("started", j["started"] ?? .null)]
                    + (j["exit"].map { [("exit", $0)] } ?? []))
        }
        let sessions = (try? Local.read(agents.path, lines: nil).data.array) ?? nil
        let ags: [JSON] = (sessions ?? []).map { s in .object(["agent", "project", "status", "last"].map { ($0, s[$0] ?? .null) }) }
        return .object([("spotter_running", .bool(running)),
                         ("spotters", snap?["spotters"] ?? .null),
                         ("updated", snap?["at"] ?? .null),
                         ("jobs", .array(js)), ("agents", .array(ags)), ("tasks", .array(Tasks.list(in: tasks)))])
    }

    /// What the app writes to `state.json`: per spotter its status word, tone and last good reading. Nothing else.
    public static func snapshot(_ rows: [(id: String, name: String, state: SpotterState, updated: Date?, broken: Bool)]) -> JSON {
        .object([("at", .number(Date().timeIntervalSince1970.rounded())),
                 ("spotters", .array(rows.map { r in
                     .object([("id", .string(r.id)), ("name", .string(r.name)), ("status", .string(r.broken ? "File error" : r.state.text)),
                              ("tone", r.state.tone.map { .string($0.rawValue) } ?? .null),
                              ("updated", r.updated.map { .number($0.timeIntervalSince1970.rounded()) } ?? .null)])
                 }))])
    }

    static func reply(_ id: JSON, result: JSON? = nil, error: (Int, String)? = nil) -> String {
        var o: [(String, JSON)] = [("jsonrpc", .string("2.0")), ("id", id)]
        if let error { o.append(("error", .object([("code", .number(Double(error.0))), ("message", .string(error.1))]))) }
        else { o.append(("result", result ?? .null)) }
        return JSON.object(o).compact()
    }
}

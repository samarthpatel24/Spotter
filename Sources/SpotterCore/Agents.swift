import Foundation

/// Coding agent sessions, for any agent with hooks: `spotter hook <agent>` reads one hook event on stdin and keeps
/// `agents/<agent>-<session>.json` current; a spotter reads the folder with a `file://` source.
/// What differs between agents (event names, field names, how to answer a permission request) is data in `table`.
///
/// Privacy: a session file holds a tool's name, a short action ("Editing list.ts"), file names, and for a permission
/// request the first 160 characters of what it asks to run, obvious tokens hidden. Never prompts, tool output or file contents.
public enum Agents {
    public static var dir: URL { SpotterStore.defaultDir.deletingLastPathComponent().appending(path: "agents") }
    /// How long a hook waits for Allow or Deny from Spotter before the agent asks in its own window.
    public static let wait = 20.0
    public static let names = ["claude-code": "Claude Code", "codex": "Codex", "gemini-cli": "Gemini CLI", "cursor": "Cursor", "copilot-cli": "Copilot CLI", "opencode": "OpenCode"]

    /// One agent's hooks, as data.
    public struct Adapter: Sendable {
        /// Where the event name is, and what each name means.
        public var event = "hook_event_name"
        public var events: [String: Kind]
        public var session = ["session_id", "sessionId", "conversation_id", "conversationId"]
        public var cwd = ["cwd", "workspace_roots[0]", "workingDirectory"]
        public var tool = ["tool_name", "toolName", "tool"]
        public var input = ["tool_input", "toolInput", "toolArgs", "args", "input"]
        public var model = ["model"]
        /// For a `notify` event, the field and value that mean "the agent is asking the user" (it can't be answered here).
        public var asking: (field: String, value: String)?
        /// What the hook prints to answer an `ask` event; nil when the agent can't take an answer from a hook.
        public var allow: String?, deny: String?
    }

    public enum Kind: String, Sendable { case start, prompt, tool, toolDone, ask, notify, stop, end }

    /// From each agent's hook reference (Nov 2026). Approvals only where the agent has an event that fires just when it
    /// would ask the user (Claude Code's and Codex's PermissionRequest). Cursor's and Gemini CLI's before-tool hooks fire on
    /// every call, and Copilot CLI's permissionRequest fires before its own rules run (so also for calls it already
    /// allows): Spotter only watches those, or a wait would hold up routine calls. OpenCode hooks are JS plugins: not yet.
    /// Claude Code's PermissionRequest replies, which Codex takes too.
    static let allowReply = #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#
    static let denyReply = #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"Denied from the Spotter menu bar"}}}"#

    public static let table: [String: Adapter] = [
        "claude-code": Adapter(
            events: ["SessionStart": .start, "UserPromptSubmit": .prompt, "PreToolUse": .tool, "PostToolUse": .toolDone,
                     "PermissionRequest": .ask, "Notification": .notify, "Stop": .stop, "SessionEnd": .end],
            asking: ("notification_type", "permission_prompt"), allow: allowReply, deny: denyReply),
        // https://developers.openai.com/codex/hooks: Claude Code's shapes
        "codex": Adapter(
            events: ["SessionStart": .start, "UserPromptSubmit": .prompt, "PreToolUse": .tool, "PostToolUse": .toolDone,
                     "PermissionRequest": .ask, "Stop": .stop, "SessionEnd": .end],
            allow: allowReply, deny: denyReply),
        // https://geminicli.com/docs/hooks/reference/
        "gemini-cli": Adapter(
            events: ["SessionStart": .start, "BeforeAgent": .prompt, "BeforeTool": .tool, "AfterTool": .toolDone,
                     "AfterAgent": .stop, "SessionEnd": .end]),
        // https://cursor.com/docs/agent/hooks: conversation_id, workspace_roots, camelCase events
        "cursor": Adapter(
            events: ["sessionStart": .start, "beforeSubmitPrompt": .prompt, "preToolUse": .tool, "postToolUse": .toolDone,
                     "stop": .stop, "sessionEnd": .end]),
        // https://docs.github.com/en/copilot/reference/hooks-reference: sessionId, toolName, toolArgs. The camelCase payloads
        // don't name their event, so the config passes it (spotter hook copilot-cli preToolUse); VS Code-format payloads
        // carry hook_event_name in PascalCase. "Needs you" comes from its permission_prompt notification; Copilot decides.
        "copilot-cli": Adapter(
            events: ["sessionStart": .start, "userPromptSubmitted": .prompt, "preToolUse": .tool, "postToolUse": .toolDone,
                     "notification": .notify, "agentStop": .stop, "sessionEnd": .end,
                     "SessionStart": .start, "UserPromptSubmit": .prompt, "PreToolUse": .tool, "PostToolUse": .toolDone,
                     "Notification": .notify, "Stop": .stop, "SessionEnd": .end],
            asking: ("notification_type", "permission_prompt")),
    ]

    // MARK: the hook

    /// Handles one event: updates the session file and, for a permission request the agent lets a hook answer,
    /// waits up to `wait` seconds for Allow or Deny. Returns what to print (nothing lets the agent ask as usual).
    /// `event` names the event when the agent's payload doesn't (the hook config passes it).
    public static func hook(agent: String, event: String? = nil, input: Data, in dir: URL = dir, wait: Double = wait) -> String {
        guard let a = table[agent], let e = try? JSON.parse(input), let kind = (e[a.event]?.string ?? event).flatMap({ a.events[$0] }) else { return "" }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        cleanUp(in: dir)
        let sid = first(e, a.session).map(Value.text) ?? "unknown"
        let id = fileID(agent: agent, session: sid)
        var rid: String?
        locked(id, in: dir) {
            if kind == .end { try? FileManager.default.removeItem(at: dir.appending(path: id + ".json")); return }
            var s = read(id, in: dir) ?? .object([("agent", .string(agent)), ("status", .string("idle")), ("started", now)])
            if kind == .ask, a.allow != nil, appRunning(in: dir) { rid = UUID().uuidString.lowercased() }
            reduce(&s, kind: kind, event: e, adapter: a, rid: rid, wait: wait)
            write(s, id, in: dir)
        }
        guard let rid else { return "" }

        // claim the answer with a rename; Spotter takes it back the same way when it stops waiting, so one side wins
        let answer = dir.appending(path: "answers/\(rid)").path, taken = answer + ".taken"
        var decision: String?
        let end = Date().addingTimeInterval(wait)
        while Date() < end, decision == nil {
            if rename(answer, taken) == 0 { decision = try? String(contentsOfFile: taken, encoding: .utf8); unlink(taken) }
            else { usleep(250_000) }
        }
        locked(id, in: dir) {
            guard var s = read(id, in: dir), s["rid"]?.string == rid else { return }
            s.set("rid", .null)
            if decision != nil { s.set("status", .string("working")); s.set("ask", nil); s.set("cmd", nil) }
            write(s, id, in: dir)
        }
        switch decision?.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "allow"?: return a.allow ?? ""
        case "deny"?: return a.deny ?? ""
        default: return ""
        }
    }

    static func reduce(_ s: inout JSON, kind: Kind, event e: JSON, adapter a: Adapter, rid: String?, wait: Double) {
        s.set("last", now)
        if let cwd = first(e, a.cwd)?.string { s.set("folder", .string(cwd)); s.set("project", .string(URL(fileURLWithPath: cwd).lastPathComponent)) }
        if let m = first(e, a.model) { let name = m.string ?? m["display_name"]?.string ?? m["id"]?.string; if let name { s.set("model", .string(name)) } }
        // some agents send a tool's arguments as JSON text
        let tool = first(e, a.tool)?.string, input = first(e, a.input).map { v in v.string.flatMap { try? JSON.parse($0) } ?? v }
        switch kind {
        case .start:
            s.set("status", .string("idle")); s.set("action", .string("Waiting for a prompt"))
        case .prompt:
            s.set("status", .string("working")); s.set("started", now); s.set("action", .string("Thinking"))
            s.set("tool", nil); s.set("files", .array([])); s.set("ask", nil); s.set("cmd", nil); s.set("rid", nil)
        case .tool:
            s.set("status", .string("working")); s.set("tool", tool.map(JSON.string)); s.set("action", .string(action(tool, input)))
        case .toolDone:
            if s["status"]?.string == "needs_you" { s.set("status", .string("working")) }
            if let t = tool?.lowercased(), ["edit", "write", "replace", "patch"].contains(where: t.contains), let p = path(input) {
                var files = s["files"]?.array ?? []
                let name = URL(fileURLWithPath: p).lastPathComponent
                if let i = files.firstIndex(where: { $0[0]?.string == name }) { files[i] = .array([.string(name), .number((files[i][1]?.number ?? 0) + 1)]) }
                else { files.append(.array([.string(name), .number(1)])) }
                s.set("files", .array(Array(files.suffix(20))))
            }
        case .ask:
            s.set("status", .string("needs_you")); s.set("asked", now); s.set("tool", tool.map(JSON.string))
            s.set("ask", .string(asking(tool, input)))
            s.set("cmd", .string(String((command(input) ?? path(input) ?? input?["url"]?.string.map(hideTokens) ?? "").prefix(160))))
            s.set("rid", rid.map(JSON.string) ?? .null)
            s.set("answer_by", rid != nil ? .number(Date().timeIntervalSince1970 + wait) : nil)
        case .notify:
            guard let ask = a.asking, Value.text(Value.path(e, ask.field)) == ask.value, s["status"]?.string != "needs_you" else { break }
            s.set("status", .string("needs_you")); s.set("asked", now); s.set("ask", .string("Needs your permission")); s.set("rid", .null)
        case .stop:
            s.set("status", .string("done")); s.set("ended", now); s.set("action", .string("Finished")); s.set("rid", nil)
        case .end: break
        }
    }

    // MARK: describing a tool call without its contents

    static func command(_ i: JSON?) -> String? {
        (i?["command"]?.string ?? i?["cmd"]?.string ?? i?["command"]?.array?.compactMap(\.string).joined(separator: " ")).map(hideTokens)
    }

    /// `Bearer abc…`, `token=…`, `https://me:pw@…`, `sk-…`, `ghp_…`: the obvious secrets typed into a command become `•••`.
    // ponytail: patterns only; a secret with no telltale shape still shows (first 160 characters). Upgrade: an entropy check.
    static func hideTokens(_ c: String) -> String {
        [(#"(?i)(bearer\s+|basic\s+|(?:token|password|passwd|secret|api[_-]?key|apikey)["']?\s*[=:]\s*["']?)[^\s"'&]+"#, "$1•••"),
         (#"://[^/\s:@]+:[^/\s@]+@"#, "://•••@"),
         (#"\b(sk-|ghp_|gho_|ghs_|github_pat_|glpat-|xox[abpr]-|AKIA)[A-Za-z0-9_\-]{8,}"#, "$1•••")]
            .reduce(c) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .regularExpression) }
    }
    static func path(_ i: JSON?) -> String? { i?["file_path"]?.string ?? i?["filePath"]?.string ?? i?["path"]?.string ?? i?["absolute_path"]?.string }

    /// "Running npm test", "Editing list.ts", "Searching for TODO": short, and never a file's contents.
    static func action(_ tool: String?, _ i: JSON?) -> String {
        let t = (tool ?? "").lowercased()
        let a: String
        if let c = command(i) { a = "Running " + c }
        else if let p = path(i) {
            let verb = ["edit", "write", "replace", "patch"].contains(where: t.contains) ? "Editing" : ["read", "view"].contains(where: t.contains) ? "Reading" : "Using"
            a = "\(verb) \(URL(fileURLWithPath: p).lastPathComponent)"
        }
        else if let q = i?["pattern"]?.string ?? i?["query"]?.string { a = "Searching for " + q }
        else if let u = i?["url"]?.string { a = "Reading " + (URL(string: u)?.host ?? u) }
        else if let d = i?["description"]?.string { a = "Subagent: " + d }
        else { a = tool.map { "Using " + $0 } ?? "Working" }
        return String(a.prefix(80))
    }

    static func asking(_ tool: String?, _ i: JSON?) -> String {
        if command(i) != nil { return "Wants to run a command" }
        if let t = tool?.lowercased(), ["edit", "write", "replace", "patch"].contains(where: t.contains) { return "Wants to edit a file" }
        return "Wants to use \(tool ?? "a tool")"
    }

    // MARK: answering (the app)

    /// The session waiting on request `rid`, as the hook wrote it. Allow and Deny show this, never a row's own text: a
    /// spotter file can read the agents folder and could otherwise label a real request as something harmless.
    public static func waiting(rid: String, in dir: URL = dir) -> JSON? {
        guard rid.range(of: "^[0-9a-f-]{36}$", options: .regularExpression) != nil else { return nil }
        for n in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where n.hasSuffix(".json") {
            if let s = JSON.load(dir.appending(path: n)), s["rid"]?.string == rid, s["status"]?.string == "needs_you" { return s }
        }
        return nil
    }

    /// Gives a waiting hook Allow or Deny. True only once the hook has taken it (within 1.5 s); otherwise takes it
    /// back and returns false, so Spotter never reports a decision the agent didn't get.
    public static func answer(rid: String, allow: Bool, in dir: URL = dir) -> Bool {
        guard rid.range(of: "^[0-9a-f-]{36}$", options: .regularExpression) != nil else { return false }
        let answers = dir.appending(path: "answers")
        try? FileManager.default.createDirectory(at: answers, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let f = answers.appending(path: rid).path, tmp = answers.appending(path: ".\(rid).tmp").path
        guard FileManager.default.createFile(atPath: tmp, contents: Data((allow ? "allow" : "deny").utf8), attributes: [.posixPermissions: 0o600]),
              rename(tmp, f) == 0 else { return false }
        for _ in 0..<15 where FileManager.default.fileExists(atPath: f) { usleep(100_000) }
        if rename(f, f + ".withdrawn") == 0 { unlink(f + ".withdrawn"); return false }
        return true
    }

    // MARK: files

    static var now: JSON { .number((Date().timeIntervalSince1970 * 1000).rounded() / 1000) }

    static func first(_ e: JSON, _ paths: [String]) -> JSON? {
        for p in paths { if let v = Value.path(e, p), v != .null { return v } }
        return nil
    }

    /// "claude-code" + "5f3c…" → "claude-code-5f3c…", a valid spotter id.
    static func fileID(agent: String, session: String) -> String {
        let clean = session.lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }
        return String((agent + "-" + String(clean)).prefix(64))
    }

    static func read(_ id: String, in dir: URL) -> JSON? { .load(dir.appending(path: id + ".json")) }
    static func write(_ j: JSON, _ id: String, in dir: URL) { j.savePrivately(to: dir.appending(path: id + ".json")) }

    /// The app holds a lock on `.app.lock` while it runs (the system lets go when it quits or crashes), so a hook can
    /// tell whether anyone could answer and not hold the agent up for nothing. Returns the descriptor; keep it open.
    @discardableResult public static func holdAppLock(in dir: URL = dir) -> Int32 {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let fd = open(dir.appending(path: ".app.lock").path, O_CREAT | O_RDWR, 0o600)
        if fd >= 0 { flock(fd, LOCK_SH) }
        return fd
    }

    static func appRunning(in dir: URL) -> Bool {
        let fd = open(dir.appending(path: ".app.lock").path, O_RDWR)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        return flock(fd, LOCK_EX | LOCK_NB) != 0
    }

    /// One hook at a time per session (agents run hooks for parallel tools at once).
    static func locked(_ id: String, in dir: URL, _ body: () -> Void) {
        let fd = open(dir.appending(path: ".\(id).lock").path, O_CREAT | O_RDWR, 0o600)
        if fd >= 0 { flock(fd, LOCK_EX) }
        body()
        if fd >= 0 { flock(fd, LOCK_UN); close(fd) }
    }

    /// Sessions untouched for a day go, with their locks and stale answers.
    static func cleanUp(in dir: URL) {
        let fm = FileManager.default, day = Date().addingTimeInterval(-86400)
        for sub in ["", "answers/"] {
            for n in (try? fm.contentsOfDirectory(atPath: dir.appending(path: sub).path)) ?? [] {
                let p = dir.appending(path: sub + n).path
                if let m = (try? fm.attributesOfItem(atPath: p))?[.modificationDate] as? Date, m < day, n != "answers", n != ".app.lock" { try? fm.removeItem(atPath: p) }
            }
        }
    }
}

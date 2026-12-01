import Foundation

/// `spotter setup AGENT`: adds `spotter hook AGENT` to that agent's hook config (or takes it out with `remove`), keeping
/// everything else in the file as it was. The events come from `Agents.table`, so a new agent needs only a line here.
public enum Setup {
    public enum Shape: Sendable {
        /// `{"hooks": {"Event": [{"hooks": [{"type": "command", "command": "…"}]}]}}`: Claude Code, Codex, Gemini CLI.
        case nested
        /// `{"version": 1, "hooks": {"event": [{"command": "…"}]}}`: Cursor.
        case flat
        /// `{"version": 1, "hooks": {"event": [{"type": "command", "bash": "… event"}]}}`: Copilot CLI, which names the event.
        case copilot
    }

    /// Where each agent keeps its hooks, relative to the home folder.
    public static let configs: [String: (file: String, shape: Shape)] = [
        "claude-code": (".claude/settings.json", .nested),
        "codex": (".codex/hooks.json", .nested),
        "gemini-cli": (".gemini/settings.json", .nested),
        "cursor": (".cursor/hooks.json", .flat),
        "copilot-cli": (".copilot/hooks/spotter.json", .copilot),
    ]

    /// The events to hook, in a steady order. Copilot CLI's table also maps its VS Code-style names; only the CLI's own.
    public static func events(_ agent: String) -> [String] {
        let all = Agents.table[agent]?.events.keys.sorted() ?? []
        return agent == "copilot-cli" ? all.filter { $0.first?.isLowercase == true } : all
    }

    /// The file with Spotter's hooks added (`remove: false`) or taken out. `spotter` is the command's full path.
    public static func apply(_ file: JSON?, agent: String, spotter: String, remove: Bool = false) -> JSON {
        guard let shape = configs[agent]?.shape else { return file ?? .object([]) }
        var root = file?.object != nil ? file! : .object([])
        if shape != .nested, root["version"] == nil { root.set("version", .number(1)) }
        var hooks = root["hooks"]?.object != nil ? root["hooks"]! : .object([])
        let mine = "hook \(agent)"
        func isMine(_ entry: JSON) -> Bool {
            let cmds = shape == .nested ? (entry["hooks"]?.array ?? []).compactMap { $0["command"]?.string } : [entry["command"]?.string ?? entry["bash"]?.string ?? ""]
            return cmds.contains { $0.contains(mine) }
        }
        for e in events(agent) {
            var list = (hooks[e]?.array ?? []).filter { !isMine($0) }
            if !remove {
                let cmd = shape == .copilot ? "\(quote(spotter)) \(mine) \(e)" : "\(quote(spotter)) \(mine)"
                switch shape {
                case .nested:
                    var h: [(String, JSON)] = [("type", .string("command")), ("command", .string(cmd))]
                    // Claude Code can run a hook without waiting for it: every event but the one that may need an answer
                    if agent == "claude-code", Agents.table[agent]?.events[e] != .ask { h.append(("async", .bool(true))) }
                    list.append(.object([("hooks", .array([.object(h)]))]))
                case .flat: list.append(.object([("command", .string(cmd))]))
                case .copilot: list.append(.object([("type", .string("command")), ("bash", .string(cmd))]))
                }
            }
            hooks.set(e, list.isEmpty ? nil : .array(list))
        }
        root.set("hooks", hooks.object?.isEmpty == true ? nil : hooks)
        return root
    }

    static func quote(_ p: String) -> String { p.contains(" ") ? "\"\(p)\"" : p }

    /// Writes the change, keeping the old file as `<name>.before-spotter` the first time.
    public static func write(_ j: JSON, to url: URL) throws {
        let fm = FileManager.default, backup = url.path + ".before-spotter"
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: url.path), !fm.fileExists(atPath: backup) { try fm.copyItem(atPath: url.path, toPath: backup) }
        let tmp = url.deletingLastPathComponent().appending(path: "." + url.lastPathComponent + ".spotter-tmp")
        try Data((j.pretty()).utf8).write(to: tmp)
        if let mode = (try? fm.attributesOfItem(atPath: url.path))?[.posixPermissions] { try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: tmp.path) }
        guard rename(tmp.path, url.path) == 0 else { throw SpotterStore.Failure(message: "could not write \(url.path)") }
    }
}

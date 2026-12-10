import Foundation

/// One spotter: a JSON file in the spotters folder. The file is kept as written (`raw`, keys in order) and read
/// through typed accessors, so fields Spotter doesn't know about survive a save.
public struct Spotter: Identifiable, Equatable, Sendable {
    public let id: String
    public var raw: JSON

    public init(id: String, raw: JSON) { self.id = id; self.raw = raw }

    public var name: String { raw["name"]?.string ?? id }
    public var icon: String? { raw["icon"]?.string }
    public var link: String? { raw["link"]?.string }
    public var subtitle: JSON? { raw["subtitle"] }
    public var hotkey: String? { raw["hotkey"]?.string }
    /// `"off": true`: kept in the folder, but out of the bar, its sources stopped and its alerts silent.
    public var off: Bool { raw["off"]?.bool == true }

    /// Where data comes from: a `url` (http, https, file://, app://) or a `command` run on this Mac (needs the user's OK).
    public struct Source: Equatable, Sendable {
        public let key: String, url: String?, command: [String]?, every: String?
        /// For a .jsonl file: how many of the newest lines to read.
        public let lines: Int?
        /// For a web url. `{secret:NAME}` in a value is filled from secrets.json, once you allow that secret for that host.
        public var headers: [String: String] = [:]
    }
    /// In file order; the first one is the spotter's main source.
    public var sources: [Source] {
        (raw["sources"]?.object ?? []).compactMap { k, v in
            let url = v["url"]?.string, command = Spotter.argv(v["command"])
            guard url != nil || command != nil else { return nil }
            return Source(key: k, url: url, command: command, every: v["every"]?.string, lines: v["lines"]?.number.map(Int.init),
                          headers: Dictionary((v["headers"]?.object ?? []).compactMap { h, x in x.string.map { (h, $0) } }) { a, _ in a })
        }
    }

    /// `"~/bin/check.sh --json"` (split on spaces, no shell) or `["~/bin/check.sh", "--json"]`.
    public static func argv(_ j: JSON?) -> [String]? {
        let a = j?.string.map { $0.split(separator: " ").map(String.init) } ?? j?.array?.compactMap(\.string)
        guard let a, !a.isEmpty, a.count == (j?.array?.count ?? a.count), !a[0].isEmpty else { return nil }
        return a
    }

    public struct Block: Equatable, Sendable {
        public let raw: JSON
        public var id: String { raw["id"]?.string ?? "" }
        public var type: String { raw["type"]?.string ?? "" }
        public var title: String { raw["title"]?.string ?? id }
        /// The source this block reads; the first source when it names none.
        public var from: String? { raw["from"]?.string }
        public subscript(key: String) -> JSON? { raw[key] }
    }
    public var blocks: [Block] { (raw["blocks"]?.array ?? []).map(Block.init) }

    public struct Bar: Equatable, Sendable {
        public let raw: JSON?
        public var blocks: [String] { raw?["blocks"]?.array?.compactMap(\.string) ?? [] }
        /// An icon name, "none", or nil for the spotter's own icon.
        public var icon: String? { raw?["icon"]?.string }
        public var label: String? { raw?["label"]?.string }
        public var badge: JSON? { raw?["badge"] }
        public var alert: JSON? { raw?["alert"] }
    }
    public var bar: Bar { Bar(raw: raw["bar"]) }

    public struct Status: Equatable, Sendable {
        public let raw: JSON?
        public var alive: JSON? { raw?["alive"] }
        public var age: JSON? { raw?["age"] }
        public var staleAfter: String { raw?["stale_after"]?.string ?? "10m" }
        public var word: JSON? { raw?["word"] }
        public var tone: JSON? { raw?["tone"] }
    }
    public var status: Status { Status(raw: raw["status"]) }

    public var alerts: [AlertRule] { (raw["alerts"]?.array ?? []).map(AlertRule.init) }
}

// MARK: - checking a file

extension Spotter {
    public static let blockTypes = ["value", "progress", "chart", "table", "log", "sessions", "timer", "counter", "checklist", "page", "links", "clip"]
    public static let looks = ["system", "pitwall", "paper", "night", "papaya", "green", "graphite", "dune", "signal"]
    /// The icon names spotter files may use (the web app's set; the native app maps them to SF Symbols).
    /// Every icon name, grouped by meaning (the order the icon picker shows them in).
    public static let iconGroups: [(name: String, icons: [String])] = [
        ("Status", ["ok", "check", "x", "warn", "info", "bell", "muted", "off", "dot", "blank"]),
        ("Data", ["chart", "value", "progress", "counter", "table", "log", "list", "grid", "timer"]),
        ("Work", ["agent", "code", "branch", "bolt", "gear", "key", "lock", "search", "refresh", "eye", "pen", "crop", "palette", "drag"]),
        ("Things", ["file", "folder", "page", "photo", "link", "globe", "pin", "qr", "trash"]),
        ("People and messages", ["user", "users", "chat", "mail", "send", "phone", "mic"]),
        ("Controls", ["play", "pause", "plus", "minus", "back", "next", "more"]),
    ]
    public static let iconNames = Set(iconGroups.flatMap(\.icons))

    /// What is wrong with a file, in plain words, or nil. A file with a problem keeps its last good version.
    public static func check(_ j: JSON) -> String? {
        guard j.object != nil else { return "the file must hold one JSON object" }
        guard j["name"]?.string != nil else { return "\"name\" must be text" }
        guard let blocks = j["blocks"]?.array else { return "\"blocks\" must be a list" }
        if let link = j["link"], !link.isNull, !isWeb(link.string) { return "\"link\" must start with http:// or https://" }
        var ids = Set<String>()
        for b in blocks {
            guard b.object != nil else { return "each block must be an object" }
            guard let id = b["id"]?.string, !id.isEmpty else { return "every block needs an \"id\"" }
            guard ids.insert(id).inserted else { return "two blocks share the id \"\(id)\"" }
            let type = b["type"]?.string ?? ""
            guard blockTypes.contains(type) else { return "\"\(type)\" is not a block type (use \(blockTypes.joined(separator: ", ")))" }
            if type == "clip", !isWeb(b["page"]?.string) || (b["selector"]?.string ?? "").isEmpty { return "clip \"\(id)\" needs a \"page\" (an http or https address) and a \"selector\"" }
            if type == "clip", let st = b["style"] {
                guard st.object != nil else { return "clip \"\(id)\": \"style\" must be an object" }
                for (k, ok) in [("background", ["page", "none", "dark"]), ("colors", ["original", "mono", "accent", "invert"])] {
                    if let v = st[k], !ok.contains(v.string ?? "") { return "clip \"\(id)\": \"\(k)\" is one of \(ok.joined(separator: ", "))" }
                }
                for k in ["corners", "zoom", "padding"] where st[k] != nil && (st[k]?.number ?? -1) < 0 { return "clip \"\(id)\": \"\(k)\" must be a number, 0 or more" }
            }
            for a in b["actions"]?.array ?? [] where a["run"] != nil && argv(a["run"]) == nil {
                return "\"\(id)\": an action's \"run\" must be text or a list of text, like [\"~/bin/pause.sh\"]"
            }
            if type == "page", !isWeb(b["url"]?.string) { return "page \"\(id)\" needs a \"url\" starting with http:// or https://" }
            if type == "links", (b["items"]?.array ?? []).contains(where: { !isWeb($0["url"]?.string) }) { return "every link in \"\(id)\" needs a url starting with http:// or https://" }
        }
        for id in j["bar"]?["blocks"]?.array?.compactMap(\.string) ?? [] where !ids.contains(id) {
            return "bar.blocks names \"\(id)\", which is not a block here"
        }
        for (k, s) in j["sources"]?.object ?? [] {
            if let c = s["command"] {
                if s["url"] != nil { return "source \"\(k)\" has both a \"url\" and a \"command\"; use one" }
                if argv(c) == nil { return "source \"\(k)\": \"command\" must be text or a list of text, like [\"~/bin/check.sh\", \"--json\"]" }
                continue
            }
            let url = s["url"]?.string ?? ""
            if !(isWeb(url) || url.hasPrefix("app://") || url.hasPrefix("file://")) {
                return "source \"\(k)\" needs a url starting with http://, https:// or file://, or a \"command\""
            }
            if url.hasPrefix("file://"), Local.path(url) == nil { return "source \"\(k)\": a file url looks like file://~/data.json or file:///Users/me/data.json" }
            if let n = s["lines"], (n.number ?? 0) < 1 { return "source \"\(k)\": \"lines\" must be a number of 1 or more" }
            if let h = s["headers"] {
                guard isWeb(url) else { return "source \"\(k)\": \"headers\" are only for http:// and https:// urls" }
                guard let pairs = h.object, pairs.allSatisfy({ $0.1.string != nil }) else { return "source \"\(k)\": \"headers\" must map names to text, like {\"Authorization\": \"Bearer {secret:github}\"}" }
                if !url.hasPrefix("https://"), pairs.contains(where: { $0.1.string?.contains("{secret:") == true }) { return "source \"\(k)\": secrets only go over https" }
            }
        }
        if let look = j["look"] {
            if let t = look["theme"]?.string, !looks.contains(t) { return "look.theme \"\(t)\" is not a look (use \(looks.joined(separator: ", ")))" }
            if let f = look["figures"]?.string, !["flap", "plain"].contains(f) { return "look.figures must be \"flap\" or \"plain\"" }
            if let a = look["accent"]?.string, a.range(of: "^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$", options: .regularExpression) == nil { return "look.accent must be a colour like #38bdf8 or #38f" }
        }
        if let alerts = j["alerts"], !alerts.isNull {
            guard let list = alerts.array else { return "\"alerts\" must be a list" }
            for (i, r) in list.enumerated() {
                if let problem = AlertRule(raw: r).problem { return "alerts[\(i)]\(problem)" }
            }
        }
        if let icon = j["bar"]?["icon"]?.string, icon != "none", !iconNames.contains(icon) {
            return "bar.icon \"\(icon)\" is not an icon (use one like \"bell\", or \"none\")"
        }
        if let o = j["off"], o.bool == nil { return "\"off\" must be true or false" }
        if let hk = j["hotkey"], !hk.isNull, Hotkey(hk.string ?? "") == nil {
            return "hotkey \"\(hk.string ?? hk.compact())\" needs option, or cmd with control, and one key, like \"option+shift+t\". Cmd or control alone would take over your apps' shortcuts (⌘C, ⌃C)"
        }
        return nil
    }

    public static func isWeb(_ s: String?) -> Bool { s?.hasPrefix("http://") == true || s?.hasPrefix("https://") == true }
}

// MARK: - shortcuts

/// "option+shift+t": cmd, option, control, shift, then one key. Needs option, or cmd with control: cmd or control alone
/// (with or without shift) is how apps' own shortcuts read (⌘C, ⌘Space, ⌃C), and a global one would take them over.
public struct Hotkey: Equatable, Hashable, Sendable {
    public enum Mod: String, CaseIterable, Sendable { case control = "⌃", option = "⌥", shift = "⇧", command = "⌘" }
    public let mods: Set<Mod>
    public let key: String

    static let names: [String: Mod] = ["cmd": .command, "command": .command, "option": .option, "opt": .option, "alt": .option,
                                       "ctrl": .control, "control": .control, "shift": .shift]

    public init?(_ s: String) {
        var parts = s.lowercased().split(separator: "+", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let key = parts.popLast(), !key.isEmpty,
              key.range(of: "^([a-z0-9]|space|f[0-9]{1,2}|[-=\\[\\];',./`])$", options: .regularExpression) != nil else { return nil }
        var mods = Set<Mod>()
        for p in parts { guard let m = Hotkey.names[p] else { return nil }; mods.insert(m) }
        guard mods.contains(.option) || mods.isSuperset(of: [.command, .control]) else { return nil }
        self.mods = mods
        self.key = key
    }

    /// "⌥⇧T", "⌥Space".
    public var label: String {
        Mod.allCases.filter(mods.contains).map(\.rawValue).joined() + (key == "space" ? "Space" : key.uppercased())
    }
}

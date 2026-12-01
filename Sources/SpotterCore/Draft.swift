import Foundation

/// New spotter: what a source returns, a spotter made from the fields you pick, and the on-device model's drafts.
public enum Draft {
    public enum Kind: String, Sendable { case number, text, flag, numbers, rows }

    /// One field the source returned: its path (as a spotter file writes it), what it holds, and a sample.
    public struct Field: Equatable, Sendable, Identifiable {
        public let path: String, kind: Kind, sample: String
        /// Ticked to start with: the first few numbers, a status word, the first list.
        public var likely: Bool
        public var id: String { path }
    }

    /// The fields in a reply: top-level ones and one level inside objects, at most 40. A list of objects at the top is
    /// one `rows` field with the empty path.
    public static func fields(_ d: JSON) -> [Field] {
        var out: [Field] = []
        func add(_ path: String, _ v: JSON) {
            switch v {
            case let .number(n): out.append(Field(path: path, kind: .number, sample: Value.text(.number(n)), likely: false))
            case let .string(s): out.append(Field(path: path, kind: .text, sample: String(s.prefix(40)), likely: false))
            case let .bool(b): out.append(Field(path: path, kind: .flag, sample: b ? "true" : "false", likely: false))
            case let .array(a) where !a.isEmpty && a.allSatisfy({ $0.number != nil }):
                out.append(Field(path: path, kind: .numbers, sample: a.prefix(3).map { Value.text($0) }.joined(separator: ", ") + (a.count > 3 ? "…" : ""), likely: false))
            case let .array(a) where !a.isEmpty && a.allSatisfy({ $0.object != nil }):
                out.append(Field(path: path, kind: .rows, sample: "\(a.count) rows", likely: false))
            default: break
            }
        }
        if case .array = d { add("", d) }
        for (k, v) in d.object ?? [] where isPlain(k) {
            if let inner = v.object { for (k2, v2) in inner where isPlain(k2) && inner.count <= 20 { add(k + "." + k2, v2) } }
            else { add(k, v) }
        }
        out = Array(out.prefix(40))
        var numbers = 0
        for i in out.indices {
            switch out[i].kind {
            case .number: numbers += 1; out[i].likely = numbers <= 3
            case .text: out[i].likely = isStatus(out[i].path)
            case .rows, .numbers: out[i].likely = !out[..<i].contains { $0.kind == out[i].kind }
            case .flag: break
            }
        }
        return out
    }

    /// A name a path can use as is (`latency_ms`, not `p99 latency`).
    static func isPlain(_ k: String) -> Bool { k.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil }
    static func isStatus(_ path: String) -> Bool {
        ["status", "state", "indicator", "health", "conclusion", "result"].contains(String(path.split(separator: ".").last ?? "").lowercased())
    }
    static func title(_ path: String) -> String {
        Value.human(String(path.split(separator: ".").last ?? "Value").replacingOccurrences(of: "_ms", with: "").replacingOccurrences(of: "_", with: " "))
    }

    /// A spotter file from the picked fields: a value block per number or word, a chart per list of numbers, a table per
    /// list of rows, a status word from a status-like field, the first figure in the bar, and an offline alert.
    public static func spotter(name: String, icon: String, source: JSON, picked: [Field], sample: JSON?) -> JSON {
        var blocks: [JSON] = [], ids = Set<String>(), word: String?
        func id(_ path: String) -> String {
            let words = String(path.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }).split(separator: "-").joined(separator: "-")
            let base = words.isEmpty ? "rows" : words
            var i = base, n = 2
            while ids.contains(i) { i = "\(base)-\(n)"; n += 1 }
            ids.insert(i)
            return i
        }
        for f in picked {
            switch f.kind {
            case .text where word == nil && isStatus(f.path): word = f.path
            case .number, .text, .flag:
                var b: [(String, JSON)] = [("id", .string(id(f.path))), ("type", .string("value")), ("title", .string(title(f.path))), ("value", .string(f.path))]
                if f.path.hasSuffix("_ms") { b.append(("unit", .string("ms"))) }
                blocks.append(.object(b))
            case .numbers:
                blocks.append(.object([("id", .string(id(f.path))), ("type", .string("chart")), ("title", .string(title(f.path))), ("y", .string(f.path))]))
            case .rows:
                let first = (f.path.isEmpty ? sample : sample.flatMap { Value.path($0, f.path) })?[0]
                let keys = (first?.object ?? []).filter { isPlain($0.0) && ($0.1.number != nil || $0.1.string != nil || $0.1.bool != nil) }.prefix(3).map(\.0)
                let cols: [JSON] = keys.map { k in .object([("label", .string(title(k))), ("value", .string(k))] + (isStatus(k) ? [("fmt", .string("badge"))] : [])) }
                blocks.append(.object([("id", .string(id(f.path))), ("type", .string("table")), ("title", .string(f.path.isEmpty ? name : title(f.path))),
                                       ("rows", .string(f.path.isEmpty ? "= d" : f.path)), ("columns", .array(cols))]))
            }
        }
        var j: [(String, JSON)] = [("name", .string(name)), ("icon", .string(icon)), ("sources", .object([("main", source)]))]
        if let word { j.append(("status", .object([("word", .string(word))]))) }
        if let first = blocks.first(where: { ["value", "table"].contains($0["type"]?.string ?? "") })?["id"] { j.append(("bar", .object([("blocks", .array([first]))]))) }
        j.append(("blocks", .array(blocks)))
        j.append(("alerts", .array([.object([("offline", .bool(true)), ("for", .string("1m"))])])))
        return .object(j)
    }

    // MARK: describing it (the on-device model)

    /// What the model is told once: the file format, in short, and to answer with the file only.
    public static let instructions = """
        You write Spotter files. Spotter shows a JSON file as a Mac menu bar item. Reply with one JSON object and nothing else.
        Fields: "name" (short text), "icon" (one of: chart, globe, bolt, check, bell, code, file, list, timer, agent, branch, mail, eye),
        "sources": {"main": {"url": URL, "every": "30s"}},
        "blocks": a list; each has "id" (lowercase), "type" and "title". Types: "value" with "value" (a path such as "latency_ms",
        or "a.b") and optional "unit"; "chart" with "y" (a path to a list of numbers); "table" with "rows" (a path to a list)
        and "columns" (a list of {"label", "value"}).
        "bar": {"blocks": [the id of one value block]}.
        "status": {"word": a path to a status word}, only if the data has one.
        "alerts": a list of rules, each with one condition: {"when": path, "above": number, "for": "2m", "say": "Slow"},
        or "below", or "is", or {"when": path, "changes": true}, or {"offline": true, "for": "1m"}. Add "show": "banner" for a notification.
        Use only paths that are in the sample. Keep it small: what the person asked for, nothing more.
        """

    /// The request: what the person said, the URL, and the fields the URL returned.
    public static func prompt(_ said: String, url: String, fields: [Field]) -> String {
        "What to watch: \(said)\nURL: \(url)\nFields in its reply (path: sample):\n"
            + fields.map { "\($0.path.isEmpty ? "(the reply is a list)" : $0.path): \($0.sample)" }.joined(separator: "\n")
    }

    // MARK: a part of a web page

    /// One part of a page, as the model is shown it: a selector Spotter can snip, and a line saying what's there.
    public struct Part: Equatable, Sendable, Decodable {
        public let selector: String, what: String
        public init(selector: String, what: String) { self.selector = selector; self.what = what }
    }

    /// The model only picks which part fits; Spotter writes the file. A number is easier for it to get right than a selector.
    public static let pageInstructions = """
        You pick one part of a web page for Spotter, which shows that part as a picture in a Mac menu bar popover.
        You get what the person wants and a numbered list of the page's parts, from the top of the page down.
        Reply with one JSON object and nothing else: {"name": a short name in plain words, like "Site header", "part": the number of the part, "icon": one of: globe, eye, link, page, user, chart}.
        Pick the smallest part that holds everything asked for.
        """

    public static func pagePrompt(_ said: String, url: String, parts: [Part]) -> String {
        "What to show: \(said)\nPage: \(url)\nParts:\n" + parts.enumerated().map { "\($0.offset + 1). \($0.element.what)" }.joined(separator: "\n")
    }

    /// A spotter that shows one part of a page.
    public static func snip(name: String, icon: String, url: String, selector: String) -> JSON {
        .object([("name", .string(name)), ("icon", .string(icon)), ("link", .string(url)),
                 ("blocks", .array([.object([("id", .string("snip")), ("type", .string("clip")), ("title", .string(name)), ("page", .string(url)), ("selector", .string(selector))])]))])
    }

    /// The model's pick as a checked snip spotter; or what is wrong with it.
    public static func fromPageReply(_ text: String, url: String, parts: [Part]) -> Result<JSON, SpotterStore.Failure> {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b, let j = try? JSON.parse(String(text[a...b])) else {
            return .failure(.init(message: "the answer wasn't a JSON object"))
        }
        guard let n = j["part"]?.number ?? j["part"]?.string.flatMap(Double.init), parts.indices.contains(Int(n) - 1) else {
            return .failure(.init(message: "\"part\" must be a number from 1 to \(parts.count)"))
        }
        let icon = j["icon"]?.string.flatMap { Spotter.iconNames.contains($0) ? $0 : nil } ?? "globe"
        let name = j["name"]?.string.flatMap { $0.isEmpty ? nil : String($0.prefix(40)) } ?? "Snip"
        let spotter = snip(name: name, icon: icon, url: url, selector: parts[Int(n) - 1].selector)
        if let p = Spotter.check(spotter) { return .failure(.init(message: p)) }
        return .success(spotter)
    }

    /// The model's answer as a checked spotter file, with the source set to the URL given; or what is wrong.
    public static func fromReply(_ text: String, url: String) -> Result<JSON, SpotterStore.Failure> {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b,
              var j = try? JSON.parse(String(text[a...b])), j.object != nil else { return .failure(.init(message: "the draft wasn't a JSON object")) }
        var src = j["sources"]?["main"] ?? j["sources"]?.object?.first?.1 ?? .object([])
        if !url.isEmpty { src.set("url", .string(url)) }
        if src["every"] == nil { src.set("every", .string("30s")) }
        j.set("sources", .object([("main", src)]))
        if let problem = Spotter.check(j) { return .failure(.init(message: problem)) }
        return .success(j)
    }
}

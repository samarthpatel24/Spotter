import Foundation

/// A JSON value that keeps object keys in file order, so a spotter file Spotter rewrites diffs cleanly
/// and fields it doesn't know about survive. (Foundation's JSON types lose key order.)
public enum JSON: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSON])
    case object([(String, JSON)])

    public static func == (a: JSON, b: JSON) -> Bool {
        switch (a, b) {
        case (.null, .null): true
        case let (.bool(x), .bool(y)): x == y
        case let (.number(x), .number(y)): x == y
        case let (.string(x), .string(y)): x == y
        case let (.array(x), .array(y)): x == y
        case let (.object(x), .object(y)): x.count == y.count && zip(x, y).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        default: false
        }
    }

    // MARK: reading

    public subscript(key: String) -> JSON? {
        if case let .object(pairs) = self { return pairs.last(where: { $0.0 == key })?.1 }
        return nil
    }
    public subscript(index: Int) -> JSON? {
        guard case let .array(items) = self else { return nil }
        let i = index < 0 ? items.count + index : index
        return items.indices.contains(i) ? items[i] : nil
    }
    public var string: String? { if case let .string(s) = self { s } else { nil } }
    public var number: Double? { if case let .number(n) = self { n } else { nil } }
    public var bool: Bool? { if case let .bool(b) = self { b } else { nil } }
    public var array: [JSON]? { if case let .array(a) = self { a } else { nil } }
    public var object: [(String, JSON)]? { if case let .object(o) = self { o } else { nil } }
    public var isNull: Bool { self == .null }

    /// Sets (or adds at the end) a key, keeping the order of the others.
    public mutating func set(_ key: String, _ value: JSON?) {
        guard case var .object(pairs) = self else { return }
        if let i = pairs.firstIndex(where: { $0.0 == key }) {
            if let value { pairs[i].1 = value } else { pairs.remove(at: i) }
        } else if let value { pairs.append((key, value)) }
        self = .object(pairs)
    }

    // MARK: parsing

    public struct ParseError: Error, CustomStringConvertible {
        public let message: String
        public var description: String { message }
    }

    public static func parse(_ text: String) throws(ParseError) -> JSON {
        var p = Parser(Array(text.utf8))
        p.space()
        let v = try p.value(depth: 0)
        p.space()
        guard p.i == p.b.count else { throw p.fail("unexpected text after the JSON") }
        return v
    }

    public static func parse(_ data: Data) throws(ParseError) -> JSON { try parse(String(decoding: data, as: UTF8.self)) }

    private struct Parser {
        let b: [UInt8]
        var i = 0
        init(_ b: [UInt8]) { self.b = b }

        func fail(_ m: String) -> ParseError {
            let line = b[..<min(i, b.count)].reduce(1) { $0 + ($1 == 10 ? 1 : 0) }
            return ParseError(message: "\(m) (line \(line))")
        }
        mutating func space() { while i < b.count, [9, 10, 13, 32].contains(b[i]) { i += 1 } }
        mutating func eat(_ c: UInt8) -> Bool { if i < b.count, b[i] == c { i += 1; return true }; return false }
        mutating func word(_ w: String, _ v: JSON) throws(ParseError) -> JSON {
            let u = Array(w.utf8)
            guard b.count - i >= u.count, Array(b[i..<i + u.count]) == u else { throw fail("unexpected text") }
            i += u.count
            return v
        }

        mutating func value(depth: Int) throws(ParseError) -> JSON {
            guard depth < 512 else { throw fail("too deeply nested") }
            guard i < b.count else { throw fail("the file ends too early") }
            switch b[i] {
            case UInt8(ascii: "{"):
                i += 1; space()
                var pairs: [(String, JSON)] = []
                if eat(UInt8(ascii: "}")) { return .object(pairs) }
                while true {
                    space()
                    guard i < b.count, b[i] == UInt8(ascii: "\"") else { throw fail("expected a \"key\"") }
                    let k = try string()
                    space()
                    guard eat(UInt8(ascii: ":")) else { throw fail("expected : after \"\(k)\"") }
                    space()
                    pairs.append((k, try value(depth: depth + 1)))
                    space()
                    if eat(UInt8(ascii: ",")) { continue }
                    if eat(UInt8(ascii: "}")) { return .object(pairs) }
                    throw fail("expected , or } after \"\(k)\"")
                }
            case UInt8(ascii: "["):
                i += 1; space()
                var items: [JSON] = []
                if eat(UInt8(ascii: "]")) { return .array(items) }
                while true {
                    space()
                    items.append(try value(depth: depth + 1))
                    space()
                    if eat(UInt8(ascii: ",")) { continue }
                    if eat(UInt8(ascii: "]")) { return .array(items) }
                    throw fail("expected , or ] in a list")
                }
            case UInt8(ascii: "\""): return .string(try string())
            case UInt8(ascii: "t"): return try word("true", .bool(true))
            case UInt8(ascii: "f"): return try word("false", .bool(false))
            case UInt8(ascii: "n"): return try word("null", .null)
            default: return try number()
            }
        }

        mutating func number() throws(ParseError) -> JSON {
            let start = i
            if eat(UInt8(ascii: "-")) {}
            while i < b.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b[i]) || [UInt8(ascii: "."), UInt8(ascii: "e"), UInt8(ascii: "E"), UInt8(ascii: "+"), UInt8(ascii: "-")].contains(b[i]) { i += 1 }
            guard i > start, let n = Double(String(decoding: b[start..<i], as: UTF8.self)), n.isFinite else { i = start; throw fail("unexpected text") }
            return .number(n)
        }

        mutating func string() throws(ParseError) -> String {
            i += 1  // opening quote
            var out = [UInt8]()
            while i < b.count {
                let c = b[i]; i += 1
                if c == UInt8(ascii: "\"") { return String(decoding: out, as: UTF8.self) }
                if c < 0x20 { throw fail("a line break or control character inside a string") }
                guard c == UInt8(ascii: "\\") else { out.append(c); continue }
                guard i < b.count else { break }
                let e = b[i]; i += 1
                switch e {
                case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): out.append(e)
                case UInt8(ascii: "b"): out.append(8)
                case UInt8(ascii: "f"): out.append(12)
                case UInt8(ascii: "n"): out.append(10)
                case UInt8(ascii: "r"): out.append(13)
                case UInt8(ascii: "t"): out.append(9)
                case UInt8(ascii: "u"):
                    var code = try hex4()
                    if (0xD800...0xDBFF).contains(code), b.count - i >= 6, b[i] == UInt8(ascii: "\\"), b[i + 1] == UInt8(ascii: "u") {
                        i += 2
                        let low = try hex4()
                        code = (0xDC00...0xDFFF).contains(low) ? 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00) : 0xFFFD
                    }
                    out.append(contentsOf: Array(String(UnicodeScalar(code) ?? "\u{FFFD}").utf8))
                default: throw fail("unknown escape \\\(Character(UnicodeScalar(e)))")
                }
            }
            throw fail("a string is not closed")
        }

        mutating func hex4() throws(ParseError) -> UInt32 {
            guard b.count - i >= 4, let v = UInt32(String(decoding: b[i..<i + 4], as: UTF8.self), radix: 16) else { throw fail("bad \\u escape") }
            i += 4
            return v
        }
    }

    // MARK: writing

    /// Two-space indented, like the files people write by hand (and `JSON.stringify(x, null, 2)`), ending in a newline.
    public func pretty() -> String { var s = ""; write(into: &s, indent: ""); return s + "\n" }

    /// One line, for logs and comparisons.
    public func compact() -> String {
        switch self {
        case let .array(a): "[" + a.map { $0.compact() }.joined(separator: ",") + "]"
        case let .object(o): "{" + o.map { JSON.quote($0.0) + ":" + $0.1.compact() }.joined(separator: ",") + "}"
        default: { var s = ""; write(into: &s, indent: ""); return s }()
        }
    }

    private func write(into s: inout String, indent: String) {
        switch self {
        case .null: s += "null"
        case let .bool(v): s += v ? "true" : "false"
        case let .number(n): s += JSON.format(n)
        case let .string(v): s += JSON.quote(v)
        case let .array(a):
            if a.isEmpty { s += "[]"; return }
            let inner = indent + "  "
            s += "[\n"
            for (k, v) in a.enumerated() { s += inner; v.write(into: &s, indent: inner); s += k < a.count - 1 ? ",\n" : "\n" }
            s += indent + "]"
        case let .object(o):
            if o.isEmpty { s += "{}"; return }
            let inner = indent + "  "
            s += "{\n"
            for (k, (key, v)) in o.enumerated() { s += inner + JSON.quote(key) + ": "; v.write(into: &s, indent: inner); s += k < o.count - 1 ? ",\n" : "\n" }
            s += indent + "}"
        }
    }

    /// Whole numbers print without ".0", as JavaScript would.
    static func format(_ n: Double) -> String {
        if n == n.rounded(), abs(n) < 1e15 { return String(Int64(n)) }
        return "\(n)"
    }

    static func quote(_ v: String) -> String {
        var s = "\""
        for u in v.unicodeScalars {
            switch u {
            case "\"": s += "\\\""
            case "\\": s += "\\\\"
            case "\n": s += "\\n"
            case "\r": s += "\\r"
            case "\t": s += "\\t"
            case "\u{8}": s += "\\b"
            case "\u{C}": s += "\\f"
            default: s += u.value < 0x20 ? String(format: "\\u%04x", u.value) : String(u)
            }
        }
        return s + "\""
    }
}

// MARK: - Foundation bridge (for JavaScriptCore and the network)

extension JSON {
    /// From what JSONSerialization or JavaScriptCore hands back. Object keys come out sorted: there is no order to keep.
    public init(foundation v: Any?) {
        switch v {
        case nil, is NSNull: self = .null
        case let n as NSNumber:
            self = CFGetTypeID(n) == CFBooleanGetTypeID() ? .bool(n.boolValue) : n.doubleValue.isFinite ? .number(n.doubleValue) : .null
        case let s as String: self = .string(s)
        case let a as [Any]: self = .array(a.map { JSON(foundation: $0) })
        case let d as [String: Any]: self = .object(d.keys.sorted().map { ($0, JSON(foundation: d[$0])) })
        default: self = .null
        }
    }

    public var foundation: Any {
        switch self {
        case .null: NSNull()
        case let .bool(b): b
        case let .number(n): n
        case let .string(s): s
        case let .array(a): a.map(\.foundation)
        case let .object(o): Dictionary(o.map { ($0.0, $0.1.foundation) }, uniquingKeysWith: { _, last in last })
        }
    }
}

extension JSON {
    /// A JSON file, or nil if it's missing or bad.
    static func load(_ url: URL) -> JSON? { (try? Data(contentsOf: url)).flatMap { try? JSON.parse($0) } }

    /// Writes `.<name>.tmp` readable only by you, then renames it over the file, so a reader never sees half a file.
    public func savePrivately(to url: URL) {
        let tmp = url.deletingLastPathComponent().appending(path: "." + url.lastPathComponent + ".tmp").path
        guard FileManager.default.createFile(atPath: tmp, contents: Data(pretty().utf8), attributes: [.posixPermissions: 0o600]) else { return }
        rename(tmp, url.path)
    }
}

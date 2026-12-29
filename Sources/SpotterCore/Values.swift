import Foundation
import JavaScriptCore

/// How a spotter file names a value: a path such as `evals[-1][2]` or `sessions[*].status`,
/// or a JavaScript expression starting with `=`, where `d` is the source data and `r` a table row.
public enum Value {
    /// `losses[-1][0]`, `run.epochs`, `sessions[*].status`. Negative indexes count from the end; `[*]` maps the rest over a list.
    public static func path(_ data: JSON?, _ path: String) -> JSON? {
        let tokens = tokenize(path)
        return walk(data, tokens[...])
    }

    static func tokenize(_ s: String) -> [String] {
        // the same split as the web engine: names, [n], [-n] and [*]
        var out: [String] = [], cur = ""
        var it = s.makeIterator()
        while let c = it.next() {
            switch c {
            case ".": if !cur.isEmpty { out.append(cur); cur = "" }
            case "[":
                if !cur.isEmpty { out.append(cur); cur = "" }
                var inner = ""
                while let d = it.next(), d != "]" { inner.append(d) }
                if inner == "*" || Int(inner) != nil { out.append("[\(inner)]") } else if !inner.isEmpty { out.append(inner) }
            case "]": break
            default: cur.append(c)
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    static func walk(_ data: JSON?, _ tokens: ArraySlice<String>) -> JSON? {
        var cur = data
        var rest = tokens
        while let k = rest.first {
            guard let c = cur, !c.isNull else { return nil }
            rest = rest.dropFirst()
            if k == "[*]" {
                guard case let .array(items) = c else { return nil }
                return .array(items.map { rest.isEmpty ? $0 : walk($0, rest) ?? .null })
            }
            if k.hasPrefix("["), let n = Int(k.dropFirst().dropLast()) { cur = c[n] } else { cur = c[k] }
        }
        return cur
    }

    /// "5s", "2m", "1.5h", "1d" in seconds, or nil.
    public static func duration(_ s: String?) -> Double? {
        guard let s = s?.trimmingCharacters(in: .whitespaces), let unit = s.last, let mult = ["s": 1.0, "m": 60, "h": 3600, "d": 86400][unit],
              let n = Double(s.dropLast().trimmingCharacters(in: .whitespaces)), n >= 0 else { return nil }
        return n * mult
    }

    /// "needs_you" → "Needs you".
    public static func human(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "_", with: " ")
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// Words a source may use, mapped to the state a look colours.
    public static let tone: [String: Tone] = [
        "operational": .good, "none": .good, "degraded_performance": .warn, "partial_outage": .warn, "minor": .warn,
        "major_outage": .bad, "major": .bad, "critical": .bad, "working": .run, "running": .run, "needs_you": .warn,
        "waiting": .warn, "done": .good, "passed": .good, "pass": .good, "ok": .good, "stopped": .bad, "failed": .bad,
        "fail": .bad, "error": .bad, "lost": .bad, "stalled": .warn, "best": .best, "good": .good, "warn": .warn, "bad": .bad, "run": .run, "idle": .idle, "live": .live,
    ]
}

public enum Tone: String, Sendable { case good, warn, bad, run, best, idle, live }

/// Runs `=` expressions in JavaScriptCore: no page, no network, no files, and at most 100 ms each (a runaway loop in a
/// spotter file returns nothing instead of stalling the app). Each expression is compiled once.
@MainActor
public final class Evaluator {
    private let context = JSContext()!
    private var compiled: [String: JSValue] = [:]
    /// The last source data as a frozen JavaScript value: converting a big reply costs far more than running an
    /// expression, and a table calls one per row and column, all with the same `d`.
    private var lastData: (json: JSON, js: JSValue)?
    private var deepFreeze: JSValue!
    static let timeLimit = 0.1

    public init() {
        // JSContextGroupSetExecutionTimeLimit is exported by JavaScriptCore but not in its public headers, so look it up.
        // Without it (a future macOS dropping it) expressions still run, just unbounded.
        typealias SetLimit = @convention(c) (JSContextGroupRef, Double, OpaquePointer?, UnsafeMutableRawPointer?) -> Void
        if let sym = dlsym(dlopen(nil, RTLD_NOW), "JSContextGroupSetExecutionTimeLimit") {
            unsafeBitCast(sym, to: SetLimit.self)(JSContextGetGroup(context.jsGlobalContextRef), Self.timeLimit, nil, nil)
        }
        // every spotter's expressions share this context: frozen, so one file can't leave data in a global or a
        // built-in for another to read
        // ponytail: intrinsics not reachable from a global (a generator's prototype) stay writable; a context per spotter if that matters
        context.evaluateScript("""
            for (const k of Object.getOwnPropertyNames(globalThis)) {
              const v = globalThis[k];
              if (v && (typeof v === "object" || typeof v === "function")) { Object.freeze(v); if (v.prototype) Object.freeze(v.prototype) }
            }
            Object.freeze(globalThis)
            """)
        deepFreeze = context.evaluateScript("""
            (function f(o) { if (o && typeof o === "object" && !Object.isFrozen(o)) { Object.freeze(o); for (const k in o) f(o[k]) } return o })
            """)
    }

    /// `d` for a call: converted once per new data and frozen, so one expression can't change it for the next.
    private func js(_ data: JSON?) -> Any {
        guard let data else { return NSNull() }
        if let l = lastData, l.json == data { return l.js }
        guard let v = deepFreeze.call(withArguments: [data.foundation]) else { return NSNull() }
        lastData = (data, v)
        return v
    }

    /// A value from a spotter file against the source data `d` and, in a table, the row `r`.
    public func value(_ expr: JSON?, data: JSON?, row: JSON? = nil) -> JSON? {
        switch expr {
        case nil, .null?: return nil
        case let .string(s)?:
            if s.isEmpty { return nil }
            if s.hasPrefix("=") { return evaluate(String(s.dropFirst()), data: data, row: row) }
            return Value.path(row ?? data, s)
        case let other?: return other  // a number, a list… used as is
        }
    }

    func evaluate(_ code: String, data: JSON?, row: JSON?) -> JSON? {
        let fn: JSValue
        if let f = compiled[code] { fn = f } else {
            context.exception = nil
            guard let f = context.evaluateScript("(function(d, r) { \"use strict\"; return (\(code)); })"), context.exception == nil, !f.isUndefined else {
                context.exception = nil
                return nil
            }
            if compiled.count >= 512 { compiled = [:] }  // typing in the form compiles every half-typed version
            compiled[code] = f
            fn = f
        }
        context.exception = nil
        var result = fn.call(withArguments: [js(data), row?.foundation ?? NSNull()])
        if context.exception != nil, let data {  // one that changes d in place (d.list.sort()) gets a copy of its own
            context.exception = nil
            result = fn.call(withArguments: [data.foundation, row?.foundation ?? NSNull()])
        }
        defer { context.exception = nil }
        guard context.exception == nil, let result, !result.isUndefined else { return nil }
        if result.isNull { return .null }
        if result.isBoolean { return .bool(result.toBool()) }
        if result.isNumber { let n = result.toDouble(); return n.isFinite ? .number(n) : nil }
        if result.isString { return .string(result.toString()) }
        return JSON(foundation: result.toObject())
    }
}

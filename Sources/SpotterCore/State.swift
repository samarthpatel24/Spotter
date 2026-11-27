import Foundation

/// The word under a spotter's name and the tone that colours it: "Live", "Offline", "Needs you", or the source's own word.
public struct SpotterState: Equatable, Sendable {
    public var text: String
    public var tone: Tone?
    /// Waiting for the first reply.
    public var loading = false
    public init(text: String, tone: Tone?, loading: Bool = false) { self.text = text; self.tone = tone; self.loading = loading }
}

/// What a menu bar item shows, left to right: icon, parts, badge; a dot when the state warns. Never empty.
public struct BarItem: Equatable, Sendable {
    public enum Part: Equatable, Sendable {
        case number(String)
        /// A progress bar, 0…1.
        case sliver(Double)
        case label(String)
    }
    /// An icon name, or nil for none.
    public var icon: String?
    public var parts: [Part]
    public var badge: Int
    public var state: SpotterState
    public var dot: Bool { state.tone == .warn || state.tone == .bad }
}

extension Value {
    /// JavaScript's truthiness: nothing, null, false, 0 and "" are false.
    public static func truthy(_ v: JSON?) -> Bool {
        switch v {
        case nil, .null?, .bool(false)?, .string("")?: false
        case let .number(n)?: n != 0 && !n.isNaN
        default: true
        }
    }

    /// As text, the way the web engine prints a value (nothing and null are "").
    public static func text(_ v: JSON?) -> String {
        switch v {
        case nil, .null?: ""
        case let .string(s)?: s
        case let .number(n)?: JSON.format(n)
        case let .bool(b)?: b ? "true" : "false"
        case let other?: other.compact()
        }
    }

    /// A number, or a string that holds one (JavaScript's `+v`).
    public static func number(_ v: JSON?) -> Double? {
        switch v {
        case let .number(n)?: n
        case let .string(s)?: Double(s.trimmingCharacters(in: .whitespaces))
        default: nil
        }
    }

    /// How the newest figure of a history compares with its past: best ever, better or worse than the one before, or nil
    /// (the same, or fewer than two). `higher`: which direction is good. As the web engine judges it.
    public static func judge(_ h: [Double], higher: Bool = true) -> Tone? {
        guard h.count >= 2, let now = h.last else { return nil }
        let before = h[h.count - 2], best = higher ? h.max()! : h.min()!
        if now == best { return .best }
        if now == before { return nil }
        return (higher ? now > before : now < before) ? .good : .warn
    }

    /// A value block's figure: "—" for nothing; `fmt` "mmss" or "k"; `digits` places.
    public static func figure(_ v: JSON?, fmt: String? = nil, digits: Int? = nil) -> String {
        switch v {
        case nil, .null?: return "—"
        case let .number(n)?:
            if n.isNaN { return "—" }
            if fmt == "mmss" { let s = max(0, Int(n.rounded())); return "\(s / 60):" + String(format: "%02d", s % 60) }
            if fmt == "k" {
                let r = n.rounded()
                return r >= 1e6 ? String(format: "%.2fM", r / 1e6) : r >= 1e3 ? String(format: "%.1fk", r / 1e3) : JSON.format(r)
            }
            if n == n.rounded(), digits == nil { return JSON.format(n) }
            return String(format: "%.\(digits ?? 2)f", n)
        case let other?: return text(other)
        }
    }
}

@MainActor
extension Spotter {
    /// The data a block reads: its `from` source, else the first.
    public func data(_ readings: [String: SourceRunner.Reading]?, for block: Block? = nil) -> JSON? {
        guard let k = block?.from ?? sources.first?.key else { return nil }
        return readings?[k]?.data
    }

    /// `fileError`: the store's error for this file. `timerRunning`: a timer block on this Mac is running.
    public func state(fileError: String?, readings: [String: SourceRunner.Reading]?, eval: Evaluator, timerRunning: Bool = false) -> SpotterState {
        if fileError != nil { return SpotterState(text: "File error", tone: .bad) }
        let d = data(readings)
        if let s0 = sources.first {
            let r = readings?[s0.key]
            // Unlike the web engine, a failed last run is Offline even with older data (so `offline` alerts can fire).
            if r?.error != nil { return SpotterState(text: "Offline", tone: .bad) }
            guard d != nil else { return SpotterState(text: "Connecting", tone: .idle, loading: true) }
            if let alive = status.alive, eval.value(alive, data: d) == .bool(false) { return SpotterState(text: "Stopped", tone: .bad) }
            if let age = status.age, let a = eval.value(age, data: d)?.number, let limit = Value.duration(status.staleAfter), a > limit {
                return SpotterState(text: "Stale", tone: .warn)
            }
        }
        if let alert = bar.alert, Value.truthy(eval.value(alert, data: d)) { return SpotterState(text: "Needs you", tone: .warn) }
        if let word = status.word, d != nil {
            let w = Value.text(eval.value(word, data: d)), t = status.tone.map { Value.text(eval.value($0, data: d)) } ?? w
            return SpotterState(text: w.isEmpty ? "" : Value.human(w), tone: Value.tone[t.lowercased()])
        }
        if !sources.isEmpty { return SpotterState(text: "Live", tone: .live) }
        // saved on this Mac: no word unless a timer runs; a paused timer dims the item
        if timerRunning { return SpotterState(text: "Running", tone: .run) }
        return SpotterState(text: "", tone: blocks.contains { $0.type == "timer" } ? .idle : nil)
    }

    /// The line under the name: `subtitle`, else the main source's address, else "Saved on this Mac".
    public func subtitle(placeholder: Bool, readings: [String: SourceRunner.Reading]?, eval: Evaluator) -> String {
        if placeholder { return "Not loaded yet" }
        if let sub = subtitle, let d = data(readings), let s = eval.value(sub, data: d), s != .null { return Value.text(s) }
        guard let first = sources.first else { return "Saved on this Mac" }
        if let c = first.command { return c.joined(separator: " ") }
        return (first.url ?? "").replacingOccurrences(of: #"^\w+://"#, with: "", options: .regularExpression)
    }

    /// Block types with a compact form in the bar.
    public static let barTypes: Set<String> = ["value", "progress", "table", "timer", "counter", "checklist"]

    /// `local` gives the compact form of blocks kept on this Mac (timer, counter, checklist).
    public func barItem(state: SpotterState, readings: [String: SourceRunner.Reading]?, eval: Evaluator,
                        local: (Block) -> BarItem.Part? = { _ in nil }) -> BarItem {
        let icon = bar.icon == "none" ? nil : (bar.icon ?? self.icon).flatMap { Spotter.iconNames.contains($0) ? $0 : nil } ?? "dot"
        let shown = bar.blocks.compactMap { id in blocks.first { $0.id == id } }.filter { Spotter.barTypes.contains($0.type) }
        var parts: [BarItem.Part] = shown.compactMap { b in
            let d = data(readings, for: b)
            switch b.type {
            case "value":
                let now = b["value"] != nil ? eval.value(b["value"], data: d) : eval.value(b["history"], data: d)?.array?.last { $0.number?.isFinite == true }
                return .number(Value.figure(now, fmt: b["fmt"]?.string, digits: b["digits"]?.number.map(Int.init)))
            case "progress":
                let v = Value.number(eval.value(b["value"], data: d)) ?? .nan, t = Value.number(eval.value(b["total"], data: d)) ?? .nan
                return .sliver(t > 0 && v >= 0 ? min(1, v / t) : 0)
            case "table": return .number(String(eval.value(b["rows"], data: d)?.array?.count ?? 0))
            default: return local(b)
            }
        }
        let d = data(readings)
        let badge = bar.badge != nil && d != nil ? Value.number(eval.value(bar.badge, data: d)).flatMap { $0.isFinite ? Int($0) : nil } ?? 0 : 0
        if bar.label != nil || (shown.isEmpty && bar.badge == nil) || (icon == nil && parts.isEmpty && badge == 0) {
            parts.append(.label(bar.label ?? name))
        }
        return BarItem(icon: icon, parts: parts, badge: badge, state: state)
    }
}

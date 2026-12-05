import Foundation
import Observation

/// The state of blocks kept on this Mac (timer, counter, checklist), by "spotter/block", in the app's preferences.
/// A running timer keeps its end time, not a countdown, so sleep and restarts don't stretch it.
@MainActor @Observable public final class LocalBlocks {
    public struct Timer: Codable, Equatable {
        public var focus = true, run = false
        public var rem: Double
        public var ends: Date? = nil
        public var laps = 0
        public var day = ""
    }
    struct Saved: Codable { var timers: [String: Timer] = [:]; var counts: [String: Double] = [:]; var checks: [String: [String: String]] = [:] }

    private(set) var saved: Saved
    /// Ticks once a second while a timer runs, so the bar and popover count down.
    public private(set) var now = Date()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    /// The block behind a "spotter/block" key (the engine looks it up in the store).
    @ObservationIgnored public var block: (String) -> Spotter.Block? = { _ in nil }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = (defaults.data(forKey: "local-blocks").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }) ?? Saved()
        tickIfRunning()
    }

    public static func key(_ s: String, _ b: Spotter.Block) -> String { s + "/" + b.id }
    public static func length(_ b: Spotter.Block, focus: Bool) -> Double { Value.duration(b[focus ? "focus" : "break"]?.string) ?? (focus ? 1500 : 300) }
    static var today: String { Date().formatted(.iso8601.year().month().day()) }

    // MARK: timer

    public func timer(_ k: String, _ b: Spotter.Block) -> Timer {
        var t = saved.timers[k] ?? Timer(rem: Self.length(b, focus: true))
        if t.day != Self.today { t.laps = 0 }
        if t.run, let e = t.ends { t.rem = max(0, e.timeIntervalSince(now)) }
        return t
    }
    public func left(_ k: String, _ b: Spotter.Block) -> Double { timer(k, b).rem }
    public func running(_ spotter: String) -> Bool { saved.timers.contains { $0.key.hasPrefix(spotter + "/") && $0.value.run } }

    public func toggle(_ k: String, _ b: Spotter.Block) {
        var t = timer(k, b)
        t.run.toggle()
        t.ends = t.run ? Date().addingTimeInterval(t.rem) : nil
        put(k, t)
    }
    public func skip(_ k: String, _ b: Spotter.Block) {
        var t = timer(k, b)
        t.focus.toggle()
        t.rem = Self.length(b, focus: t.focus)
        t.ends = t.run ? Date().addingTimeInterval(t.rem) : nil
        put(k, t)
    }
    public func reset(_ k: String, _ b: Spotter.Block) {
        var t = timer(k, b)
        t.rem = Self.length(b, focus: t.focus)
        t.run = false
        t.ends = nil
        put(k, t)
    }

    private func put(_ k: String, _ t: Timer) {
        var t = t
        t.day = Self.today
        saved.timers[k] = t
        save()
        tickIfRunning()
    }

    /// A finished lap counts (focus only) and the next one starts at once, as in the web engine.
    func tick(_ at: Date = Date()) {
        now = at
        for (k, t) in saved.timers where t.run {
            guard let e = t.ends, e <= now, let b = block(k) else { continue }
            var n = t
            if n.day != Self.today { n.laps = 0; n.day = Self.today }
            if n.focus { n.laps += 1 }
            n.focus.toggle()
            n.rem = Self.length(b, focus: n.focus)
            n.ends = now.addingTimeInterval(n.rem)
            saved.timers[k] = n
            save()
        }
    }

    private func tickIfRunning() {
        let any = saved.timers.values.contains { $0.run }
        if any, ticker == nil {
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    self?.tick()
                }
            }
        } else if !any {
            ticker?.cancel()
            ticker = nil
            now = Date()
        }
    }

    // MARK: counter and checklist

    public func count(_ k: String) -> Double { saved.counts[k] ?? 0 }
    /// Adds `step` (negative takes some back); a count never goes below zero.
    public func add(_ k: String, _ step: Double) { saved.counts[k] = max(0, count(k) + step); save() }

    public func checks(_ k: String) -> [String: String] { saved.checks[k] ?? [:] }
    public func check(_ k: String, _ i: Int) {
        var c = saved.checks[k] ?? [:]
        c[String(i)] = c[String(i)] == nil ? Date().formatted(date: .omitted, time: .shortened) : nil
        saved.checks[k] = c
        save()
    }

    private func save() { if let d = try? JSONEncoder().encode(saved) { defaults.set(d, forKey: "local-blocks") } }

    /// The compact bar form of a local block: time left, the count, or items done.
    public func barPart(_ spotter: String, _ b: Spotter.Block) -> BarItem.Part? {
        let k = Self.key(spotter, b)
        switch b.type {
        case "timer": return .number(Value.figure(.number(left(k, b)), fmt: "mmss"))
        case "counter": let v = Value.figure(.number(count(k))); return .number(b["goal"]?.number.map { "\(v)/\(Value.figure(.number($0)))" } ?? v)
        case "checklist": let n = b["items"]?.array?.count ?? 0; return .number("\(checks(k).count)/\(n)")
        default: return nil
        }
    }
}

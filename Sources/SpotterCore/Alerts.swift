import Foundation

/// One rule in a spotter's "alerts" list. It watches one value and fires on a change:
/// above / below / is a value, changes, offline, needs_you. `for` is how long it must hold, `quiet` the gap before it can fire again.
/// `show`: "peek" (hop, tint and a word in the bar; the default), "quiet" (tint only) or "banner" (peek plus a notification).
public struct AlertRule: Equatable, Sendable {
    public enum Condition: String, CaseIterable, Sendable { case above, below, `is`, changes, offline, needs_you }
    public enum Show: String, Sendable { case peek, quiet, banner }

    public let raw: JSON
    public init(raw: JSON) { self.raw = raw }

    public var conditions: [Condition] { Condition.allCases.filter { raw[$0.rawValue] != nil } }
    public var condition: Condition? { conditions.count == 1 ? conditions[0] : nil }
    public var when: JSON? { raw["when"] }
    public var holdFor: Double { Value.duration(raw["for"]?.string) ?? 0 }
    public var quiet: Double { Value.duration(raw["quiet"]?.string) ?? (condition == .changes ? 0 : 600) }
    public var show: Show { raw["show"]?.string.flatMap(Show.init) ?? .peek }
    public var tone: Tone {
        if let t = raw["tone"]?.string.flatMap(Tone.init) { return t }
        switch condition { case .changes: return .run; case .offline: return .bad; default: return .warn }
    }

    /// What's wrong with the rule, as a suffix for "alerts[i]", or nil.
    var problem: String? {
        guard raw.object != nil else { return " must be an object" }
        guard let c = condition else { return " needs one of \(Condition.allCases.map(\.rawValue).joined(separator: ", "))" }
        if [.above, .below, .is, .changes].contains(c), when == nil || when == .string("") { return " needs \"when\": the value to watch" }
        if c == .above || c == .below, raw[c.rawValue]?.number == nil { return ".\(c.rawValue) must be a number" }
        for k in ["for", "quiet"] where raw[k] != nil && !(raw[k]?.isNull ?? true) {
            if Value.duration(raw[k]?.string) == nil { return ".\(k) must be a time like \"2m\"" }
        }
        if let s = raw["show"], s.string.flatMap(Show.init) == nil { return ".show must be \"peek\", \"quiet\" or \"banner\"" }
        if let t = raw["tone"], !["good", "warn", "bad", "run"].contains(t.string ?? "") { return ".tone must be good, warn, bad or run" }
        return nil
    }

    /// The words the bar says, with {value} and {name} filled in.
    public func say(name: String, value: JSON?) -> String {
        let template = raw["say"]?.string ?? (condition == .offline ? "{name} is offline" : condition == .needs_you ? "Needs you" : "{value}")
        let v: String
        switch value {
        case let .number(n)?:
            let digits = raw["digits"]?.number.map(Int.init) ?? (n == n.rounded() ? nil : 2)
            v = digits.map { String(format: "%.\($0)f", n) } ?? JSON.format(n)
        case let .string(s)?: v = s
        case nil, .null?: v = ""
        case let other?: v = other.compact()
        }
        return template.replacingOccurrences(of: "{value}", with: v).replacingOccurrences(of: "{name}", with: name)
    }
}

public struct Firing: Equatable, Sendable {
    public let spotter: String, rule: Int, say: String, tone: Tone, show: AlertRule.Show
}

/// Remembers each rule's last value and timing. Alerts are about changes: something already true at start does not fire.
public final class AlertTracker {
    struct RuleState { var v: String?; var since: Date?; var fired = false; var seen = false; var last: Date? }
    private var states: [String: [Int: RuleState]] = [:]

    public init() {}

    /// Forget a spotter's rules (its sources or alerts changed).
    public func reset(_ spotter: String) { states[spotter] = nil }

    /// Checks one rule against the spotter's state word ("Offline", "Needs you"…) and, when its source has data, the watched value.
    /// Rules that read a value wait while there is no data; offline and needs_you don't. `calm` (quiet hours, muted) makes it a tint only.
    public func check(spotter: String, name: String, index: Int, rule: AlertRule, state: String, value: JSON?, hasData: Bool, now: Date, calm: Bool = false) -> Firing? {
        guard let c = rule.condition else { return nil }
        if c != .offline, c != .needs_you, !hasData { return nil }
        var st = states[spotter, default: [:]][index, default: RuleState()]
        defer { states[spotter, default: [:]][index] = st }
        let fire = { Firing(spotter: spotter, rule: index, say: rule.say(name: name, value: c == .offline || c == .needs_you ? .string(state) : value),
                            tone: rule.tone, show: calm ? .quiet : rule.show) }

        if c == .changes {
            let v = (value ?? .null).compact(), was = st.v
            st.v = v
            guard let was, v != was, value != nil, value != .null, value != .string("") else { return nil }
            if let last = st.last, now.timeIntervalSince(last) < rule.quiet { return nil }
            st.last = now
            return fire()
        }

        let on: Bool
        switch c {
        case .offline: on = state == "Offline" || state == "Stopped"
        case .needs_you: on = state == "Needs you"
        case .above: on = value?.number.map { $0 > (rule.raw["above"]?.number ?? .infinity) } ?? false
        case .below: on = value?.number.map { $0 < (rule.raw["below"]?.number ?? -.infinity) } ?? false
        case .is: on = value == rule.raw["is"]
        case .changes: on = false
        }
        guard on else { st.since = nil; st.fired = false; st.seen = true; return nil }
        if !st.seen { st.seen = true; st.fired = true; return nil }  // already true at start
        if st.since == nil { st.since = now }
        if st.fired || now.timeIntervalSince(st.since!) < rule.holdFor { return nil }
        if let last = st.last, now.timeIntervalSince(last) < rule.quiet { return nil }
        st.fired = true
        st.last = now
        return fire()
    }
}

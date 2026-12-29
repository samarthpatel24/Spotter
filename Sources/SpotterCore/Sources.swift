import Foundation
import Observation

/// Runs every spotter's sources on one shared timer and keeps what each last returned.
/// A source runs one at a time and rearms only when its run ends; failures back off. When a spotter's sources
/// change, its readings reset and any run still out for the old ones is dropped (a generation per spotter).
@MainActor @Observable public final class SourceRunner {
    public struct Reading: Equatable, Sendable {
        /// The last good reply.
        public var data: JSON?
        /// When `data` arrived.
        public var at: Date?
        /// Why the last run failed; nil once one succeeds.
        public var error: String?
        /// Something to know about good data, such as a folder that had more files than it reads.
        public var note: String?
        public var failures = 0
    }
    public typealias Fetch = @Sendable (URLRequest) async throws -> JSON
    /// An internal `app://<name>` source.
    public typealias App = @MainActor () async throws -> JSON

    /// By spotter id, then source key.
    public private(set) var readings: [String: [String: Reading]] = [:]

    /// A command, or a file outside Spotter's folder, waiting for the user's OK.
    public struct Request: Equatable, Sendable {
        public let key: String, spotter: String
        /// "run ~/bin/check.sh --json", "read ~/Documents/stats.json".
        public let what: String
    }
    /// By approval key.
    public private(set) var pending: [String: Request] = [:]

    @ObservationIgnored public let store: SpotterStore
    @ObservationIgnored public let approvals: Approvals
    @ObservationIgnored public var apps: [String: App] = [:]
    @ObservationIgnored let fetch: Fetch
    @ObservationIgnored let minEvery: Double
    @ObservationIgnored private var known: [String: [Spotter.Source]] = [:]
    @ObservationIgnored private var due: [Key: Date] = [:]
    @ObservationIgnored private var busy: Set<Key> = []
    @ObservationIgnored private var gen: [String: Int] = [:]
    @ObservationIgnored private var notes: [Key: String] = [:]
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored public private(set) var paused = true

    struct Key: Hashable { let id: String, key: String }

    /// At most this many runs out at once; the rest wait their turn (an always-on app stays cheap).
    static let maxRuns = 4
    nonisolated static let maxReply = 1 << 20
    nonisolated static let maxSeconds = 10.0

    public init(store: SpotterStore, approvals: Approvals = Approvals(), fetch: @escaping Fetch = SourceRunner.http, minEvery: Double = 1) {
        self.minEvery = minEvery
        self.store = store
        self.approvals = approvals
        self.fetch = fetch
        apps["ports"] = { await Task.detached { Ports.list() }.value }
    }

    public func reading(_ id: String, _ key: String) -> Reading? { readings[id]?[key] }

    // MARK: control

    public func start() { paused = false; sync() }

    /// Stops starting runs (the Mac is going to sleep). Runs already out still land.
    public func pause() { paused = true; timer?.cancel(); timer = nil }

    /// After wake: everything runs now, so time asleep never reads as stale data.
    public func resume() { due = [:]; start() }

    /// The user said OK: remember it and run the spotters that were waiting.
    public func approve(_ key: String) {
        guard let r = pending.removeValue(forKey: key) else { return }
        approvals.allow(key)
        log.notice("\(r.spotter, privacy: .public): allowed to \(r.what, privacy: .public)")
        refresh(r.spotter)
    }

    /// A button that runs a command (a table action's `run`): the same OK as a command source, by the exact arguments and
    /// the files they name, so a source and a button with the same command share it. Refreshes the spotter after.
    public func act(_ argv: [String], spotter id: String) async throws -> JSON {
        try needOK(Local.approvalKey(argv), id, "run " + argv.joined(separator: " "))
        defer { refresh(id) }
        return try await Local.run(argv)
    }

    /// Run a spotter's sources now (after an action on one of its rows).
    public func refresh(_ id: String) { due = due.filter { $0.key.id != id }; schedule() }

    /// Call after the store reloads: starts new spotters, resets ones whose sources changed, drops removed and turned-off ones.
    public func sync() {
        var seen = Set<String>()
        for s in store.on {
            seen.insert(s.id)
            let srcs = s.sources
            if known[s.id] != srcs { forget(s.id); known[s.id] = srcs }
        }
        for id in known.keys where !seen.contains(id) { forget(id); known[id] = nil }
        schedule()
    }

    private func forget(_ id: String) {
        gen[id, default: 0] += 1
        readings[id] = nil
        due = due.filter { $0.key.id != id }
    }

    // MARK: timing

    /// The source's `every`, else settings.json's; never under `minEvery` (a second), so a file can't make Spotter poll nonstop.
    func every(_ s: Spotter.Source) -> Double { max(minEvery, Value.duration(s.every).flatMap { $0 > 0 ? $0 : nil } ?? store.settings.every) }

    /// every, 2×, 4×… after repeated failures, up to 5 minutes (or `every`, if that is longer).
    static func delay(every: Double, failures: Int) -> Double {
        failures == 0 ? every : min(every * pow(2, Double(min(failures - 1, 16))), max(every, 300))
    }

    private func schedule() {
        timer?.cancel(); timer = nil
        guard !paused, busy.count < Self.maxRuns else { return }  // a run ending schedules again
        var next: Date?
        for (id, srcs) in known {
            for s in srcs where !busy.contains(Key(id: id, key: s.key)) {
                let d = due[Key(id: id, key: s.key)] ?? .distantPast
                if next == nil || d < next! { next = d }
            }
        }
        guard let next else { return }
        let wait = next.timeIntervalSinceNow
        timer = Task { [weak self] in
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            self?.tick()
        }
    }

    private func tick() {
        let now = Date()
        for (id, srcs) in known {
            for s in srcs {
                let k = Key(id: id, key: s.key)
                if busy.count >= Self.maxRuns { break }
                if busy.contains(k) || (due[k] ?? .distantPast) > now { continue }
                run(k, s)
            }
        }
        schedule()
    }

    // MARK: running

    private func run(_ k: Key, _ s: Spotter.Source) {
        busy.insert(k)
        let g = gen[k.id, default: 0]
        Task { [weak self] in
            guard let self else { return }
            var result: Result<JSON, any Error>
            do { result = .success(try await self.load(k.id, s)) } catch { result = .failure(error) }
            self.finish(k, s, g, result)
        }
    }

    private func load(_ id: String, _ s: Spotter.Source) async throws -> JSON {
        if let argv = s.command {
            let key = Local.approvalKey(argv)
            try needOK(key, id, "run " + argv.joined(separator: " "))
            return try await Local.run(argv)
        }
        let url = s.url ?? ""
        if let p = Local.path(url) {
            let real = Local.real(p)
            if real == Local.real(Local.secretsFile(store.dir).path) { throw SpotterStore.Failure(message: "secrets.json can't be a source") }
            if !Local.isInside(real, store.dir.deletingLastPathComponent().path) { try needOK("read:" + real, id, "read " + real) }
            let lines = s.lines
            let r = try await Task.detached { try Local.read(real, lines: lines) }.value
            notes[Key(id: id, key: s.key)] = r.note
            return r.data
        }
        if url.hasPrefix("app://") {
            let name = String(url.dropFirst(6).prefix { $0 != "/" && $0 != "?" })
            guard let app = apps[name] else { throw SpotterStore.Failure(message: "Spotter can't read \(url)") }
            return try await app()
        }
        guard Spotter.isWeb(url), let u = URL(string: url) else { throw SpotterStore.Failure(message: "\(url) isn't a source Spotter can read") }
        var req = URLRequest(url: u)
        if !s.headers.isEmpty {
            if u.scheme != "https", s.headers.values.contains(where: { $0.contains("{secret:") }) { throw SpotterStore.Failure(message: "secrets only go over https") }
            let host = u.host() ?? ""
            var secrets: [String: String]?
            for (name, value) in s.headers.sorted(by: { $0.key < $1.key }) {
                var v = value
                for m in value.matches(of: /\{secret:([A-Za-z0-9_.-]+)\}/) {
                    let key = String(m.1)
                    // a secret goes only to a host you allowed it for, so a file can't send your token elsewhere
                    try needOK("secret:\(key)@\(host)", id, "send your secret \"\(key)\" to \(host)")
                    if secrets == nil { secrets = try Local.secrets(store.dir) }
                    guard let x = secrets?[key] else { throw SpotterStore.Failure(message: "no \"\(key)\" in secrets.json") }
                    v = v.replacingOccurrences(of: String(m.0), with: x)
                }
                req.setValue(v, forHTTPHeaderField: name)
            }
        }
        return try await fetch(req)
    }

    private func needOK(_ key: String, _ id: String, _ what: String) throws {
        if approvals.allows(key) { return }
        if pending[key] == nil { log.notice("\(id, privacy: .public): waiting for your OK to \(what, privacy: .public)") }
        pending[key] = Request(key: key, spotter: id, what: what)
        throw SpotterStore.Failure(message: "waiting for your OK to \(what)")
    }

    private func finish(_ k: Key, _ s: Spotter.Source, _ g: Int, _ result: Result<JSON, any Error>) {
        busy.remove(k)
        guard g == gen[k.id, default: 0] else { return schedule() }  // the spotter's sources changed meanwhile
        var r = readings[k.id]?[k.key] ?? Reading()
        switch result {
        case let .success(j):
            if r.failures > 0 { log.info("\(k.id, privacy: .public).\(k.key, privacy: .public): back after \(r.failures) failed runs") }
            r = Reading(data: j, at: Date(), note: notes.removeValue(forKey: k))
        case let .failure(e):
            r.failures += 1
            r.error = (e as? SpotterStore.Failure)?.message ?? (e as? JSON.ParseError).map { "the reply is not JSON: \($0.message)" } ?? e.localizedDescription
            // the first failure only: a source that stays down backs off and would otherwise fill the log
            if r.failures == 1, !(r.error ?? "").hasPrefix("waiting for your OK") { log.error("\(k.id, privacy: .public).\(k.key, privacy: .public): \(r.error ?? "", privacy: .public)") }
        }
        readings[k.id, default: [:]][k.key] = r
        due[k] = Date().addingTimeInterval(Self.delay(every: every(s), failures: r.failures))
        schedule()
    }

    /// GET a JSON source: at most 1 MB, 10 s in all. A non-2xx status, or a reply with an "error" (as the web engine
    /// reads it), is a failure.
    public static let http: Fetch = { req in
        // a file's own headers (a secret, say) never follow a redirect to another site: URLSession would re-send
        // every header but Authorization to wherever the redirect points
        let guarded = req.allHTTPHeaderFields?.isEmpty == false
        var r = req
        r.cachePolicy = .reloadIgnoringLocalCacheData
        r.timeoutInterval = 6
        if r.value(forHTTPHeaderField: "User-Agent") == nil { r.setValue("Mozilla/5.0 (Macintosh) Spotter/0.1", forHTTPHeaderField: "User-Agent") }
        let req = r
        let data = try await withThrowingTaskGroup(of: Data.self) { g in
            g.addTask {
                let (bytes, resp) = try await URLSession.shared.bytes(for: req, delegate: guarded ? SameSiteRedirects() : nil)
                if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
                    if guarded, (300..<400).contains(h.statusCode) { throw SpotterStore.Failure(message: "HTTP \(h.statusCode): it sends its headers, so a redirect to another site isn't followed") }
                    throw SpotterStore.Failure(message: "HTTP \(h.statusCode)")
                }
                let tooBig = SpotterStore.Failure(message: "the reply is over 1 MB")
                if resp.expectedContentLength > maxReply { throw tooBig }
                var d = Data()
                for try await b in bytes { d.append(b); if d.count > maxReply { throw tooBig } }
                return d
            }
            g.addTask { try await Task.sleep(for: .seconds(maxSeconds)); throw SpotterStore.Failure(message: "no reply in \(Int(maxSeconds)) s") }
            defer { g.cancelAll() }
            return try await g.next()!
        }
        let j = try JSON.parse(data)
        switch j["error"] {
        case let .string(e)? where !e.isEmpty: throw SpotterStore.Failure(message: e)
        case .bool(true)?: throw SpotterStore.Failure(message: "the source reports an error")
        default: return j
        }
    }
}

/// Follows a redirect only to the same scheme and host.
final class SameSiteRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest: URLRequest) async -> URLRequest? {
        let from = task.originalRequest?.url, to = newRequest.url
        return from?.host() == to?.host() && from?.scheme == to?.scheme ? newRequest : nil
    }
}

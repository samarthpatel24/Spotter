import AppKit
import Observation
import SpotterCore

/// Ties the core together: the store's folder watch feeds the source runner, and every new reading recomputes each
/// spotter's state, bar item and alerts. The bar and popovers read `shown`; firings go to `onFire`.
@MainActor @Observable final class Engine {
    struct Shown: Equatable {
        var state: SpotterState
        var bar: BarItem
        var subtitle: String
    }

    let store: SpotterStore
    let runner: SourceRunner
    let local = LocalBlocks()
    /// By spotter id.
    private(set) var shown: [String: Shown] = [:]
    /// Muted until, by spotter id: alerts only tint. Kept in the app's preferences.
    private(set) var muted: [String: Date] = [:]

    @ObservationIgnored let eval = Evaluator()
    @ObservationIgnored private let alerts = AlertTracker()
    @ObservationIgnored var onFire: ((Firing) -> Void)?
    /// After every recompute (the bar redraws).
    @ObservationIgnored var onUpdate: (() -> Void)?

    init(store: SpotterStore = SpotterStore()) {
        self.store = store
        runner = SourceRunner(store: store)
        let now = Date()
        muted = (UserDefaults.standard.dictionary(forKey: "muted") as? [String: Date] ?? [:]).filter { $0.value > now }
        store.onChange = { [weak self] ch in
            guard let self else { return }
            for id in ch.changed.union(ch.removed) { self.alerts.reset(id) }
            self.runner.sync()
        }
        local.block = { [weak store] k in
            let parts = k.split(separator: "/", maxSplits: 1).map(String.init)
            return parts.count == 2 ? store?.spotter(parts[0])?.blocks.first { $0.id == parts[1] } : nil
        }
        store.watch()
        runner.start()
        observe()
        // the Mac sleeping is not the data going stale: stop runs, then run everything at once on wake
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.runner.pause() } }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.runner.resume() } }
    }

    /// Recompute whenever the files, settings or readings change.
    private func observe() {
        let (next, fired) = withObservationTracking {
            compute()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        if next != shown { shown = next }
        saveSnapshot()
        onUpdate?()
        for f in fired {
            log.info("\(f.spotter, privacy: .public): alert \(f.rule) fired: \(f.say, privacy: .public)")
            onFire?(f)
        }
    }

    /// Each spotter's state, bar item and line, and the alerts that fire now.
    private func compute(now: Date = Date()) -> ([String: Shown], [Firing]) {
        let quiet = store.settings.inQuiet(now)
        var next: [String: Shown] = [:], fired: [Firing] = []
        for s in store.on {
            let r = runner.readings[s.id]
            let st = s.state(fileError: store.errors[s.id], readings: r, eval: eval, timerRunning: local.running(s.id))
            next[s.id] = Shown(state: st, bar: s.barItem(state: st, readings: r, eval: eval) { [local] b in local.barPart(s.id, b) },
                               subtitle: s.subtitle(placeholder: store.placeholders.contains(s.id), readings: r, eval: eval))
            guard store.errors[s.id] == nil else { continue }
            let d = s.data(r), calm = quiet || isMuted(s.id, now)
            for (i, rule) in s.alerts.enumerated() {
                let v = rule.when.flatMap { eval.value($0, data: d) }
                if let f = alerts.check(spotter: s.id, name: s.name, index: i, rule: rule, state: st.text, value: v, hasData: d != nil, now: now, calm: calm) {
                    fired.append(f)
                }
            }
        }
        return (next, fired)
    }

    /// For `spotter mcp`: each spotter's status word and last update, written only when one changes.
    @ObservationIgnored private var snapshot: JSON?
    private func saveSnapshot() {
        let rows = store.spotters.map { s in
            (id: s.id, name: s.name, state: shown[s.id]?.state ?? SpotterState(text: s.off ? "Off" : "", tone: nil),
             updated: s.sources.first.flatMap { runner.readings[s.id]?[$0.key]?.at }, broken: store.errors[s.id] != nil)
        }
        let snap = MCP.snapshot(rows)
        guard snap["spotters"] != snapshot?["spotters"] else { return }
        snapshot = snap
        snap.savePrivately(to: store.stateURL)
    }

    /// Allow or deny an agent's request. The hook claims the answer through a file rename, so it runs off the main thread;
    /// the sources run again after, so the row updates at once.
    func answer(rid: String, allow: Bool, spotter: String?) {
        guard Agents.waiting(rid: rid) != nil else { return }  // only a request a hook is really waiting on
        Task {
            _ = await Task.detached { Agents.answer(rid: rid, allow: allow) }.value
            if let spotter { runner.refresh(spotter) } else { store.on.forEach { runner.refresh($0.id) } }
        }
    }

    /// Why a spotter's last button failed, by spotter id; cleared by its next press.
    private(set) var actionError: [String: String] = [:]

    /// Run a table action's command. Without the user's OK it waits like a command source (the popover asks).
    func act(_ argv: [String], spotter: String) {
        guard spotter != "draft" else { return }  // previews in New spotter never run anything
        actionError[spotter] = nil
        Task {
            do { _ = try await runner.act(argv, spotter: spotter) } catch {
                let msg = (error as? SpotterStore.Failure)?.message ?? error.localizedDescription
                if !msg.hasPrefix("waiting for your OK") { actionError[spotter] = msg }
            }
        }
    }

    /// Stop a process from a Ports row, once you confirm.
    func stop(pid: Int, port: Int, row: JSON, spotter: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Stop what's on port \(port)?"
        alert.informativeText = [row["command"]?.string, row["folder"]?.string].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
            + "\n\nIt's asked to quit, as Ctrl-C would. Unsaved work in it may be lost."
        alert.addButton(withTitle: "Stop")
        alert.addButton(withTitle: "Cancel")
        alert.buttons[0].hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        actionError[spotter] = Ports.stop(pid: pid, port: port) ? nil : "Couldn't stop it: nothing of yours listens on port \(port) any more"
        runner.refresh(spotter)
    }

    /// One snapshot holder per clip block, so a popover redraw keeps the picture it took.
    @ObservationIgnored private var clips: [String: ClipShot] = [:]
    func clip(_ key: String) -> ClipShot {
        if let c = clips[key] { return c }
        let c = ClipShot()
        clips[key] = c
        return c
    }

    /// A newer Spotter, once the daily check finds one.
    private(set) var update: Updates.Release?
    static let version = Updates.current

    /// Once soon after launch, then daily, while the setting is on.
    func checkForUpdates() {
        Task {
            try? await Task.sleep(for: .seconds(10))
            while true {
                if store.settings.checkUpdates, let r = await Updates.check(current: Self.version) { update = r }
                try? await Task.sleep(for: .seconds(86_400))
            }
        }
    }

    func isMuted(_ id: String, _ now: Date = Date()) -> Bool { (muted[id] ?? .distantPast) > now }

    /// nil unmutes.
    func mute(_ id: String, for seconds: Double?) {
        muted[id] = seconds.map { Date().addingTimeInterval($0) }
        UserDefaults.standard.set(muted, forKey: "muted")
    }
}

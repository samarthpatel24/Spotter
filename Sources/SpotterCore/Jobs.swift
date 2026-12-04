import Foundation

/// Background jobs: `spotter run -- npm run dev` starts a command that outlives the shell that started it (an agent's,
/// usually) and keeps `jobs/<id>.json` current, so a spotter with a `file://~/.config/spotter/jobs` source shows it.
/// A small supervisor process (`spotter __supervise <id>`) runs the command, logs it, and records how it ended.
public enum Jobs {
    public static var dir: URL { SpotterStore.defaultDir.deletingLastPathComponent().appending(path: "jobs") }
    static let maxLog: UInt64 = 1 << 20
    static let tailLines = 20

    // MARK: files

    static func file(_ id: String, in dir: URL) -> URL { dir.appending(path: id + ".json") }
    public static func log(_ id: String, in dir: URL = dir) -> URL { dir.appending(path: id + ".log") }

    public static func read(_ id: String, in dir: URL = dir) -> JSON? { .load(file(id, in: dir)) }
    /// Readable only by you: a command's arguments can hold secrets.
    static func write(_ j: JSON, _ id: String, in dir: URL) { j.savePrivately(to: file(id, in: dir)) }

    static func update(_ id: String, in dir: URL, _ change: (inout JSON) -> Void) {
        guard var j = read(id, in: dir) else { return }
        let old = j
        change(&j)
        if j != old { write(j, id, in: dir) }
    }

    static var now: JSON { .number((Date().timeIntervalSince1970 * 1000).rounded() / 1000) }

    /// The supervisor rewrites `seen` this often while a job runs.
    public static let heartbeat = 5.0
    public static let staleAfter = 15.0

    /// A job's status, the same for every reader (menu bar, CLI, MCP): a `running` or `starting` job is current only
    /// while its heartbeat (`seen`) is at most 15 s old. A stale or missing one (a supervisor gone, or a record from
    /// before heartbeats) reads as `lost`. Nothing writes "lost": it is worked out, so a live job is never marked lost.
    /// The Jobs spotter (Fixtures/jobs.json) states the same rule in its expressions; a test keeps the two in step.
    public static func status(_ j: JSON, now: Double = Date().timeIntervalSince1970) -> String {
        let s = j["status"]?.string ?? "lost"
        guard s == "running" || s == "starting" else { return s }
        guard let seen = j["seen"]?.number, now - seen <= staleAfter else { return "lost" }
        return s
    }

    /// "dev server" → "dev-server", then -2, -3…: the first id nobody holds, claimed by creating its file exclusively
    /// (O_EXCL) with `job` in it, so two launches at once never share an id, a record or a log.
    static func reserve(_ name: String, _ job: JSON, in dir: URL, fallback: String = "job") throws -> String {
        var base = String(name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.prefix(40))
        base = base.split(separator: "-").joined(separator: "-")
        if base.isEmpty || !base.first!.isASCII || !SpotterStore.isID(base) { base = fallback }
        let data = Data(job.pretty().utf8)
        for k in 1...10_000 {
            let id = k == 1 ? base : "\(base)-\(k)"
            let fd = open(file(id, in: dir).path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
            if fd < 0 {
                if errno == EEXIST { continue }
                throw SpotterStore.Failure(message: "can't write in \(dir.path): \(String(cString: strerror(errno)))")
            }
            _ = data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, data.count) }
            close(fd)
            return id
        }
        throw SpotterStore.Failure(message: "too many named \(base)")
    }

    // MARK: starting

    /// Reserves the job, starts its supervisor detached (its own session, so closing the shell doesn't end it), returns
    /// the id. From then on only the supervisor writes the job's status.
    public static func start(_ argv: [String], name: String? = nil, url: String? = nil, cwd: String = FileManager.default.currentDirectoryPath,
                             in dir: URL = dir, supervisor: String) throws -> String {
        guard !argv.isEmpty else { throw SpotterStore.Failure(message: "say what to run: spotter run -- npm run dev") }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        cleanUp(in: dir)
        let name = name ?? argv.prefix(3).joined(separator: " ")
        var j = JSON.object([("name", .string(name)), ("command", .array(argv.map(JSON.string))), ("folder", .string(cwd)),
                             ("status", .string("starting")), ("started", now), ("seen", now)])
        if let url { j.set("url", .string(url)) }
        let id = try reserve(name, j, in: dir)
        do { _ = try spawn([supervisor, "__supervise", id, dir.path], cwd: cwd, newSession: true, quiet: true) }
        catch { try? FileManager.default.removeItem(at: file(id, in: dir)); throw error }
        return id
    }

    /// posix_spawn: stdio to /dev/null (or the log), optionally a new session or process group.
    static func spawn(_ argv: [String], cwd: String, newSession: Bool = false, newGroup: Bool = false, quiet: Bool = false, log: Int32? = nil) throws -> pid_t {
        var fa: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&fa)
        defer { posix_spawn_file_actions_destroy(&fa) }
        posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0)
        if let log { posix_spawn_file_actions_adddup2(&fa, log, 1); posix_spawn_file_actions_adddup2(&fa, log, 2) }
        else if quiet { posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0); posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0) }
        posix_spawn_file_actions_addchdir(&fa, cwd)
        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        var flags = Int16(POSIX_SPAWN_CLOEXEC_DEFAULT)
        if newSession { flags |= Int16(POSIX_SPAWN_SETSID) }
        if newGroup { flags |= Int16(POSIX_SPAWN_SETPGROUP); posix_spawnattr_setpgroup(&attr, 0) }
        posix_spawnattr_setflags(&attr, flags)
        var pid: pid_t = 0
        let cargs = argv.map { strdup($0) } + [nil]
        defer { cargs.forEach { free($0) } }
        let rc = posix_spawnp(&pid, argv[0], &fa, &attr, cargs, environ)
        guard rc == 0 else { throw SpotterStore.Failure(message: "can't run \(argv[0]): \(String(cString: strerror(rc)))") }
        return pid
    }

    // MARK: supervising

    /// Runs the job's command in its own process group with output to the log, keeps the tail and status current,
    /// and records how it ended: done (exit 0), failed (other codes), or stopped (a signal).
    public static func supervise(_ id: String, in dir: URL = dir) {
        guard let j = read(id, in: dir), let argv = j["command"]?.array?.compactMap(\.string), !argv.isEmpty else { return }
        let logPath = log(id, in: dir).path
        let fd = open(logPath, O_WRONLY | O_CREAT | O_APPEND, 0o600)
        guard fd >= 0 else { return update(id, in: dir) { $0.set("status", .string("failed")); $0.set("error", .string("can't open the log")) } }
        defer { close(fd) }
        let pid: pid_t
        do { pid = try spawn(argv, cwd: j["folder"]?.string ?? NSHomeDirectory(), newGroup: true, log: fd) } catch {
            return update(id, in: dir) { $0.set("status", .string("failed")); $0.set("error", .string("\(error)")); $0.set("ended", now) }
        }
        update(id, in: dir) {
            $0.set("status", .string("running")); $0.set("seen", now)
            $0.set("supervisor", .number(Double(getpid()))); $0.set("supervisor_started", started(getpid()).map(JSON.number))
            $0.set("session", .number(Double(getsid(0))))  // the job's processes stay in it, even after its first one ends
            $0.set("pid", .number(Double(pid))); $0.set("pid_started", started(pid).map(JSON.number)); $0.set("log", .string(logPath))
        }
        var status: Int32 = 0, n = 0
        while waitpid(pid, &status, WNOHANG) == 0 {
            usleep(200_000)  // an exit shows within 0.2 s; the tail refreshes each second
            n += 1
            guard n % 5 == 0 else { continue }
            trimLog(fd: fd, path: logPath)
            update(id, in: dir) {
                let t = tail(logPath)
                $0.set("tail", .array(t.map(JSON.string)))
                noteProgress(&$0, lines: t, at: Date().timeIntervalSince1970)
                if n % Int(heartbeat / 0.2) == 0 { $0.set("seen", now) }  // the heartbeat
            }
        }
        let signalled = status & 0x7f != 0, code = (status >> 8) & 0xff
        update(id, in: dir) {
            $0.set("status", .string(signalled ? "stopped" : code == 0 ? "done" : "failed"))
            $0.set("exit", signalled ? nil : .number(Double(code)))
            $0.set("ended", now)
            let t = tail(logPath)
            $0.set("tail", .array(t.map(JSON.string)))
            noteProgress(&$0, lines: t, at: Date().timeIntervalSince1970)
        }
    }

    /// Keeps the log under 1 MB: past that, only its newest half stays.
    // ponytail: output written between the read and the truncate is lost; a pipe through the supervisor would keep it.
    static func trimLog(fd: Int32, path: String) {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? UInt64, size > maxLog,
              let h = FileHandle(forReadingAtPath: path) else { return }
        defer { try? h.close() }
        try? h.seek(toOffset: size - maxLog / 2)
        guard let keep = try? h.readToEnd() else { return }
        ftruncate(fd, 0)
        _ = keep.withUnsafeBytes { pwrite(fd, $0.baseAddress, keep.count, 0) }
    }

    /// The newest progress in a job's output: a count like `[101/500]` or `101/500`, or a percent like `45%`. A tqdm line
    /// has both; the count wins. Dates (`12/03/2026`) and paths (`a/1/2`) don't count.
    // ponytail: a pattern, not a protocol: "page 3/10" in a log reads as progress too; add an opt-out flag if it misleads
    static func progress(_ lines: [String]) -> (done: Double, total: Double)? {
        for l in lines.reversed() {
            let r = NSRange(l.startIndex..., in: l)
            if let m = countRule.firstMatch(in: l, range: r), let d = Double(l[Range(m.range(at: 1), in: l)!]),
               let t = Double(l[Range(m.range(at: 2), in: l)!]), t > 0, d <= t { return (d, t) }
            if let m = percentRule.firstMatch(in: l, range: r), let p = Double(l[Range(m.range(at: 1), in: l)!]), p <= 100 { return (p, 100) }
        }
        return nil
    }
    nonisolated(unsafe) static let countRule = try! NSRegularExpression(pattern: #"(?<![\d/.:])(\d+)\s*/\s*(\d+)(?![\d/.:])"#)
    nonisolated(unsafe) static let percentRule = try! NSRegularExpression(pattern: #"(?<![\d.])(\d{1,3}(?:\.\d+)?)\s*%"#)

    /// Sets `progress` ({done, total, eta}) from the newest output. The ETA is the pace since progress first showed
    /// (`progress_from`); a count that goes back (a second pass) starts the pace over.
    static func noteProgress(_ j: inout JSON, lines: [String], at: Double) {
        guard let p = progress(lines) else { return }
        var from = j["progress_from"]?.array?.compactMap(\.number) ?? []
        if from.count != 2 || p.done < (j["progress"]?["done"]?.number ?? 0) {
            from = [at, p.done]
            j.set("progress_from", .array(from.map(JSON.number)))
        }
        let rate = at > from[0] ? (p.done - from[1]) / (at - from[0]) : 0
        j.set("progress", .object([("done", .number(p.done)), ("total", .number(p.total))]
            + (rate > 0 && p.done < p.total ? [("eta", .number((at + (p.total - p.done) / rate).rounded()))] : [])))
    }

    /// The newest lines of the log, without colour codes, each at most 300 characters.
    static func tail(_ path: String) -> [String] {
        guard let h = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 16384 ? size - 16384 : 0)
        let text = String(decoding: (try? h.readToEnd()) ?? Data(), as: UTF8.self)
            .replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
        return text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }).suffix(tailLines).map { String($0.prefix(300)) }
    }

    // MARK: listing

    /// Every job, oldest first, with `status` as `status(_:)` works it out. Reads only.
    public static func list(in dir: URL = dir) -> [(id: String, job: JSON)] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }
        return names.compactMap { n -> (String, JSON)? in
            let id = String(n.dropLast(5))
            guard var j = read(id, in: dir) else { return nil }
            j.set("status", .string(status(j)))
            return (id, j)
        }.sorted { ($0.1["started"]?.number ?? 0) < ($1.1["started"]?.number ?? 0) }
    }

    // MARK: knowing a job's processes

    /// What the kernel says about a process or group. `unknown` (it couldn't say, or an old record can't be checked)
    /// never counts as gone, and never allows a signal.
    public enum Liveness: Sendable { case alive, gone, unknown }

    /// The live processes for a kernel query, without zombies (a zombie has ended; it only waits to be collected),
    /// or nil when the kernel couldn't answer.
    static func processes(_ query: Int32, _ arg: pid_t) -> [kinfo_proc]? {
        guard arg > 0 else { return [] }
        var mib: [Int32] = [CTL_KERN, KERN_PROC, query, arg]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0 else { return nil }
        if size == 0 { return [] }
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride + 8)
        size = list.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 4, &list, &size, nil, 0) == 0 else { return nil }
        return list.prefix(size / MemoryLayout<kinfo_proc>.stride).filter { Int32($0.kp_proc.p_stat) != SZOMB }
    }

    static func startTime(_ p: kinfo_proc) -> Double { Double(p.kp_proc.p_starttime.tv_sec) + Double(p.kp_proc.p_starttime.tv_usec) / 1e6 }

    /// When a running process started (nil: not running, or the kernel couldn't say). A pid and its start time name
    /// one process for good: pids are reused after a process ends, often after a restart; start times aren't.
    static func started(_ pid: pid_t) -> Double? { processes(KERN_PROC_PID, pid)?.first.map(startTime) }

    /// Is this the recorded process? Without a recorded start time (a record from before they were kept) it can't be told
    /// from a process that reused the pid: unknown.
    static func process(_ pid: Double?, started start: Double?) -> Liveness {
        guard let pid, pid > 1 else { return .gone }
        guard let list = processes(KERN_PROC_PID, pid_t(pid)) else { return .unknown }
        guard let p = list.first else { return .gone }
        guard let start else { return .unknown }
        return abs(startTime(p) - start) < 0.001 ? .alive : .gone
    }

    static func supervisor(_ j: JSON) -> Liveness { process(j["supervisor"]?.number, started: j["supervisor_started"]?.number) }

    /// The job's process group. While its first process (the leader) runs, that must be the recorded process. After it
    /// ends, what is left of the group counts only if it is still in the job's session, so a reused group id alone is
    /// never enough. Old records without these facts are unknown: shown, never signalled, never deleted.
    static func group(_ j: JSON) -> Liveness {
        guard let pid = j["pid"]?.number, pid > 1 else { return .gone }
        guard let members = processes(KERN_PROC_PGRP, pid_t(pid)) else { return .unknown }
        if members.isEmpty { return .gone }
        if let leader = members.first(where: { $0.kp_proc.p_pid == pid_t(pid) }) {
            guard let start = j["pid_started"]?.number else { return .unknown }
            return abs(startTime(leader) - start) < 0.001 ? .alive : .gone
        }
        guard let session = j["session"]?.number else { return .unknown }
        var ours = 0, theirs = 0
        for m in members {
            let sid = getsid(m.kp_proc.p_pid)
            if sid < 0 { if errno == ESRCH { continue }; return .unknown }  // ended just now / can't tell
            if Double(sid) == session { ours += 1 } else { theirs += 1 }
        }
        return ours > 0 && theirs == 0 ? .alive : ours == 0 ? .gone : .unknown
    }

    // MARK: stopping and cleaning up

    /// Ends a job and everything it started (its process group): TERM, then KILL after 3 s. Signals only a group it has
    /// verified as the job's, and says "stopped" only when the group is confirmed gone and the record says so.
    public static func stop(_ id: String, in dir: URL = dir) throws {
        guard SpotterStore.isID(id), let j = read(id, in: dir) else { throw SpotterStore.Failure(message: "no job \"\(id)\"") }
        let pidText = j["pid"].map(Value.text) ?? "?"
        switch group(j) {  // pid > 1 is checked there: kill(-0) would signal this process group, kill(-1) every process you own
        case .gone: throw SpotterStore.Failure(message: "\(id) is not running")
        case .unknown: throw SpotterStore.Failure(message: "can't confirm that process group \(pidText) is still \(id)'s, so nothing was signalled. Check it with: ps -g \(pidText)")
        case .alive: break
        }
        let pid = pid_t(j["pid"]!.number!)
        if kill(-pid, SIGTERM) != 0, errno != ESRCH { throw SpotterStore.Failure(message: "can't stop \(id): \(String(cString: strerror(errno)))") }
        for _ in 0..<30 where group(j) == .alive { usleep(100_000) }
        if group(j) == .alive { kill(-pid, SIGKILL); usleep(200_000) }
        switch group(j) {
        case .alive: throw SpotterStore.Failure(message: "\(id) is still running after TERM and KILL")
        case .unknown: throw SpotterStore.Failure(message: "signalled \(id), but can't confirm it ended. Check it with: ps -g \(pidText)")
        case .gone: break
        }
        let open = { ["running", "starting"].contains(read(id, in: dir)?["status"]?.string ?? "") }
        switch supervisor(j) {
        case .alive:
            for _ in 0..<20 where open() { usleep(100_000) }  // the supervisor records it
            if open() { throw SpotterStore.Failure(message: "\(id) ended, but its record wasn't updated; see spotter jobs") }
        case .gone:
            if open() { update(id, in: dir) { $0.set("status", .string("stopped")); $0.set("exit", nil); $0.set("ended", now) } }  // nobody else will
        case .unknown:
            if open() { throw SpotterStore.Failure(message: "\(id) ended, but its record still says running; see spotter jobs") }
        }
    }

    /// Removes jobs last heard of over a day ago whose supervisor and processes are confirmed gone, with their logs.
    /// A stale heartbeat alone is not enough (after a long sleep a live job's is old too), and neither is a lookup that
    /// failed or an old record that can't be checked: those stay, for you to look at.
    static func cleanUp(in dir: URL) {
        let day = Date().timeIntervalSince1970 - 86400
        for (id, j) in list(in: dir) where (j["ended"]?.number ?? j["seen"]?.number ?? j["started"]?.number ?? 0) < day
            && supervisor(j) == .gone && group(j) == .gone {
            try? FileManager.default.removeItem(at: file(id, in: dir))
            try? FileManager.default.removeItem(at: log(id, in: dir))
        }
    }
}

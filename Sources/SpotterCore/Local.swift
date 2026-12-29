import CryptoKit
import Foundation
import Synchronization

/// Sources on this Mac: `file://` JSON or JSONL files and `command`s that print JSON.
/// A command, or a file outside Spotter's own folder, runs only after the user says OK in the app (see `Approvals`).
public enum Local {
    public static let maxBytes = 1 << 20
    static let timeout = 20.0

    /// A web page served from this Mac (localhost, 127.0.0.1, ::1): a clip of one runs its scripts and stays live.
    public static func onThisMac(_ url: URL) -> Bool {
        guard let h = url.host()?.lowercased() else { return false }
        return h == "localhost" || h.hasSuffix(".localhost") || h == "127.0.0.1" || h == "::1" || h == "[::1]"
    }

    /// `~` and `~/x` to the home folder.
    public static func expand(_ p: String) -> String {
        p == "~" || p.hasPrefix("~/") ? NSHomeDirectory() + p.dropFirst() : p
    }

    /// `file://~/data.json` or `file:///Users/me/data.json` to an absolute path, or nil.
    public static func path(_ url: String) -> String? {
        guard url.hasPrefix("file://") else { return nil }
        let rest = String(url.dropFirst(7))
        let p = expand(rest.removingPercentEncoding ?? rest)
        return p.hasPrefix("/") && p.count > 1 ? p : nil
    }

    /// The real path: symlinks resolved, so a link inside a trusted folder can't point out of it.
    static func real(_ p: String) -> String {
        guard let r = realpath(p, nil) else { return (p as NSString).standardizingPath }
        defer { free(r) }
        return String(cString: r)
    }

    static func isInside(_ path: String, _ folder: String) -> Bool {
        let f = real(folder)
        return path == f || path.hasPrefix(f.hasSuffix("/") ? f : f + "/")
    }

    // MARK: secrets

    /// `~/.config/spotter/secrets.json`: `{"github": "ghp_…"}`. Next to the spotters folder, private to you.
    public static func secretsFile(_ spotters: URL) -> URL { spotters.deletingLastPathComponent().appending(path: "secrets.json") }

    static func secrets(_ spotters: URL) throws -> [String: String] {
        let f = secretsFile(spotters)
        guard let a = try? FileManager.default.attributesOfItem(atPath: f.path) else { throw SpotterStore.Failure(message: "no secrets.json next to the spotters folder") }
        guard (a[.posixPermissions] as? Int ?? 0o777) & 0o077 == 0 else { throw SpotterStore.Failure(message: "secrets.json must be private to you: chmod 600 \(f.path)") }
        guard case let .object(pairs)? = try? readFile(f.path, lines: nil) else { throw SpotterStore.Failure(message: "secrets.json must hold one JSON object of names to text") }
        return Dictionary(pairs.compactMap { k, v in v.string.map { (k, $0) } }) { a, _ in a }
    }

    // MARK: files

    /// A folder gives at most this many files, and this many bytes in all: the newest first.
    static let maxFiles = 500
    static let maxFolderBytes = 4 << 20

    /// A JSON file (at most 1 MB); for `.jsonl` a list of its newest `lines` lines that parse (bad lines are skipped);
    /// for a folder, a list of its `*.json` objects by file name, each with its name as `"_id"` (bad files are skipped).
    /// A folder gives only the regular files directly in it: a link or subfolder could reach past what was approved.
    /// `note` says when a folder had more than its budget (500 files, 4 MB) and the oldest files were left out.
    public static func read(_ path: String, lines: Int?) throws -> (data: JSON, note: String?) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { throw SpotterStore.Failure(message: "nothing at \(path)") }
        guard isDir.boolValue else { return (try readFile(path, lines: lines), nil) }
        let fm = FileManager.default, folder = real(path)
        let files: [(name: String, size: Int, date: Date)] = ((try? fm.contentsOfDirectory(atPath: folder)) ?? []).compactMap { name in
            let child = folder + "/" + name, a = try? fm.attributesOfItem(atPath: child)  // links are not followed
            guard name.hasSuffix(".json"), !name.hasPrefix("."), name != "secrets.json", a?[.type] as? FileAttributeType == .typeRegular, real(child) == child,
                  let size = a?[.size] as? Int, size <= maxBytes else { return nil }
            return (name, size, a?[.modificationDate] as? Date ?? .distantPast)
        }
        var total = 0
        let kept = files.sorted { $0.date > $1.date }.prefix { f in
            total += f.size
            return total <= maxFolderBytes
        }.prefix(maxFiles)
        let list: [JSON] = kept.map(\.name).sorted().compactMap { name in
            guard case let .object(pairs)? = try? readFile(folder + "/" + name, lines: nil) else { return nil }
            return .object([("_id", .string(String(name.dropLast(5))))] + pairs.filter { $0.0 != "_id" })
        }
        let note = kept.count < files.count ? "showing the newest \(kept.count) of \(files.count) files (a folder reads at most \(maxFiles) files and 4 MB)" : nil
        return (.array(list), note)
    }

    static func readFile(_ path: String, lines: Int?) throws -> JSON {
        guard let h = FileHandle(forReadingAtPath: path) else { throw SpotterStore.Failure(message: "can't read \(path)") }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        if path.hasSuffix(".jsonl") || path.hasSuffix(".ndjson") {
            try h.seek(toOffset: size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0)
            var all = String(decoding: try h.readToEnd() ?? Data(), as: UTF8.self).split(separator: "\n")
            if size > UInt64(maxBytes), !all.isEmpty { all.removeFirst() }  // probably cut mid-line
            return .array(all.suffix(lines ?? 200).compactMap { try? JSON.parse(String($0)) })
        }
        guard size <= UInt64(maxBytes) else { throw SpotterStore.Failure(message: "\(path) is over 1 MB") }
        try h.seek(toOffset: 0)
        return try JSON.parse(try h.readToEnd() ?? Data())
    }

    // MARK: commands

    /// The first word as a full path: `~` expanded, a bare name looked up in the usual folders.
    static func executable(_ name: String) -> String? {
        let n = expand(name)
        if n.contains("/") { return FileManager.default.isExecutableFile(atPath: n) ? n : nil }
        return env["PATH"]!.split(separator: ":").map { "\($0)/\(n)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// What a command gets: no secrets from Spotter's own environment, just the basics.
    static let env: [String: String] = {
        let e = ProcessInfo.processInfo.environment
        var out = ["PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin", "HOME": NSHomeDirectory(), "LANG": e["LANG"] ?? "en_US.UTF-8", "SPOTTER": "1"]
        for k in ["USER", "LOGNAME", "TMPDIR"] { out[k] = e[k] }
        return out
    }()

    /// Where commands run: the home folder, so `python3 x.py` runs ~/x.py.
    public static let folder = NSHomeDirectory()

    /// What the user approves: the exact arguments plus the contents of every file they name (the script itself,
    /// `python3 ~/x.py`'s x.py, or `python3 x.py`'s, read from the folder commands run in), so editing a script asks again.
    /// Kept while those files keep their size and date: a source runs every few seconds and its script rarely changes.
    public static func approvalKey(_ argv: [String], in folder: String = folder) -> String {
        let full = [executable(argv[0]) ?? argv[0]] + argv.dropFirst().map(expand)
        let files: [(arg: String, path: String?)] = full.map { a in
            let p = a.hasPrefix("/") ? a : folder + "/" + a
            var isDir: ObjCBool = false
            return (a, FileManager.default.fileExists(atPath: p, isDirectory: &isDir) && !isDir.boolValue ? p : nil)
        }
        let stamp = files.map { f in
            let at = f.path.flatMap { try? FileManager.default.attributesOfItem(atPath: $0) }
            return [f.arg, "\(at?[.size] ?? "")", "\((at?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"].joined(separator: "\u{0}")
        }.joined(separator: "\u{1}")
        if let k = keys.withLock({ $0[stamp] }) { return k }
        var h = SHA256()
        for f in files {
            h.update(data: Data(f.arg.utf8)); h.update(data: Data([0]))
            if let p = f.path, let attrs = try? FileManager.default.attributesOfItem(atPath: p), (attrs[.size] as? Int ?? 0) <= 16 * maxBytes,
               let d = FileManager.default.contents(atPath: p) {
                h.update(data: d)
            }
        }
        let k = "run:" + h.finalize().map { String(format: "%02x", $0) }.joined()
        keys.withLock { if $0.count > 256 { $0 = [:] }; $0[stamp] = k }
        return k
    }
    /// Approval keys by the arguments and their files' sizes and dates.
    private static let keys = Mutex<[String: String]>([:])

    /// Runs a command (no shell) in the home folder and reads its output as JSON. Killed after 20 s; output capped at 1 MB.
    // ponytail: only the command itself is killed on time-out; a child it leaves running keeps its own course.
    static func run(_ argv: [String]) async throws -> JSON {
        guard let exe = executable(argv[0]) else { throw SpotterStore.Failure(message: "can't find \(argv[0])") }
        return try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global().async {
                let p = Process(), out = Pipe()
                let errURL = FileManager.default.temporaryDirectory.appending(path: "spotter-\(UUID().uuidString).err")
                FileManager.default.createFile(atPath: errURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
                let errFile = try? FileHandle(forWritingTo: errURL)
                defer { try? errFile?.close(); try? FileManager.default.removeItem(at: errURL) }
                p.executableURL = URL(fileURLWithPath: exe)
                p.arguments = argv.dropFirst().map(expand)
                p.environment = env
                p.currentDirectoryURL = URL(fileURLWithPath: folder)
                p.standardInput = FileHandle.nullDevice
                p.standardOutput = out
                p.standardError = errFile ?? FileHandle.nullDevice
                do { try p.run() } catch { return cont.resume(throwing: SpotterStore.Failure(message: "can't run \(argv[0]): \(error.localizedDescription)")) }
                let pid = p.processIdentifier
                // cancelled once it exits, so a reused process id is never signalled
                let term = DispatchWorkItem { kill(pid, SIGTERM) }, stop = DispatchWorkItem { kill(pid, SIGKILL) }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: term)
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout + 2, execute: stop)
                // read until the command itself exits, then take what it left in the pipe: a child it started in the
                // background (a server, `sleep 1000 &`) inherits the pipe and would otherwise hold the run open for good
                var data = Data(), over = false, buf = [UInt8](repeating: 0, count: 65536)
                let fd = out.fileHandleForReading.fileDescriptor
                while true {
                    var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                    if poll(&pfd, 1, 100) > 0 {
                        let n = Darwin.read(fd, &buf, buf.count)
                        if n <= 0 { break }  // every writer closed it
                        if data.count + n > maxBytes { if !over { over = true; kill(pid, SIGTERM) } } else { data.append(contentsOf: buf[..<n]) }
                        if !over || p.isRunning { continue }
                    }
                    if !p.isRunning { break }
                }
                p.waitUntilExit()
                term.cancel(); stop.cancel()
                if over { return cont.resume(throwing: SpotterStore.Failure(message: "\(argv[0]) printed over 1 MB")) }
                guard p.terminationReason == .exit, p.terminationStatus == 0 else {
                    let err = (try? String(contentsOf: errURL, encoding: .utf8))?.split(separator: "\n").last.map(String.init) ?? ""
                    let why = p.terminationReason == .uncaughtSignal ? "stopped after \(Int(timeout)) s" : "exited with \(p.terminationStatus)"
                    return cont.resume(throwing: SpotterStore.Failure(message: "\(argv[0]) \(why)" + (err.isEmpty ? "" : ": " + String(err.prefix(200)))))
                }
                do { cont.resume(returning: try JSON.parse(data)) } catch { cont.resume(throwing: error) }
            }
        }
    }
}

/// What the user has allowed: commands (by `Local.approvalKey`) and files outside Spotter's folder (by real path).
/// Kept in the app's own preferences, which spotter files and the MCP can't reach. An agent with a shell could still
/// write them (`defaults write`), as it could edit any of your files; this guards against files, not against a shell.
@MainActor public final class Approvals {
    private let defaults: UserDefaults
    private let key = "approved-local-sources"
    private var keys: Set<String>

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        keys = Set(defaults.stringArray(forKey: key) ?? [])
    }
    public func allows(_ k: String) -> Bool { keys.contains(k) }
    public func allow(_ k: String) { keys.insert(k); defaults.set(keys.sorted(), forKey: key) }
    public func revoke(_ k: String) { keys.remove(k); defaults.set(keys.sorted(), forKey: key) }
    public var count: Int { keys.count }
    public func revokeAll() { keys = []; defaults.set([String](), forKey: key) }
}

/// The cut-over gives the app a new bundle id, and with it a new preferences domain. On first launch under the new id
/// this brings over what the preview kept (approvals, mutes, counters and checklists, menu bar places, the window
/// frame), once, never over anything already set.
public enum Preferences {
    public static let previewID = "dev.spotter.native"

    @discardableResult
    public static func bring(from old: String = previewID, into d: UserDefaults = .standard, me: String? = Bundle.main.bundleIdentifier) -> Int {
        let flag = "brought-from-" + old
        guard let me, me != old, !d.bool(forKey: flag), let prev = d.persistentDomain(forName: old) else { return 0 }
        let mine = d.persistentDomain(forName: me) ?? [:]
        var n = 0
        for (k, v) in prev where mine[k] == nil { d.set(v, forKey: k); n += 1 }
        d.set(true, forKey: flag)
        return n
    }
}

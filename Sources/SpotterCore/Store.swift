import CoreServices
import Foundation
import Observation

/// settings.json, next to the spotters folder. Kept as written (unknown keys survive a save), read through
/// accessors with the web engine's defaults.
public struct Settings: Equatable, Sendable {
    public var raw: JSON
    public init(raw: JSON = .object([])) { self.raw = raw }

    /// Spotter ids in bar order; the rest follow, sorted by id.
    public var order: [String] {
        get { raw["order"]?.array?.compactMap(\.string) ?? [] }
        set { raw.set("order", .array(newValue.map(JSON.string))) }
    }
    public var switcher: Hotkey { raw["switcher"]?.string.flatMap(Hotkey.init) ?? Hotkey("option+space")! }
    /// "22:00-07:00"; may wrap midnight. Empty means none.
    public var quietHours: String { raw["quiet_hours"]?.string ?? "" }
    public var theme: String { raw["theme"]?.string ?? "native" }
    /// How often a source without its own `every` runs, in seconds.
    public var every: Double { Value.duration(raw["every"]?.string).flatMap { $0 > 0 ? $0 : nil } ?? 5 }
    public var showIcon: Bool { raw["show_icon"]?.bool != false }
    /// ⌥1–9 opens spotters by their place in the bar.
    public var slots: Bool { raw["slots"]?.bool == true }  // off by default: ⌥ and a digit types a character on many keyboards
    /// Ask GitHub once a day whether a newer Spotter is out.
    public var checkUpdates: Bool { raw["check_updates"]?.bool != false }

    public func inQuiet(_ now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let p = quietHours.split(whereSeparator: { $0 == "-" || $0 == ":" }).compactMap { Int($0) }
        guard p.count == 4, quietHours.range(of: #"^\d{1,2}:\d{2}-\d{1,2}:\d{2}$"#, options: .regularExpression) != nil else { return false }
        let c = calendar.dateComponents([.hour, .minute], from: now)
        let t = c.hour! * 60 + c.minute!, a = p[0] * 60 + p[1], b = p[2] * 60 + p[3]
        return a <= b ? t >= a && t < b : t >= a || t < b
    }
}

/// The spotters folder: loads every `<id>.json`, keeps them in bar order, writes atomically, and watches for edits.
/// A broken file keeps its last good version (or, if it never had one, shows as a placeholder) with its error.
@MainActor @Observable public final class SpotterStore {
    public struct Changes: Equatable, Sendable {
        public var added = Set<String>(), changed = Set<String>(), removed = Set<String>()
        public var isEmpty: Bool { added.isEmpty && changed.isEmpty && removed.isEmpty }
    }
    public struct Failure: Error, CustomStringConvertible {
        public let message: String
        public var description: String { message }
    }

    nonisolated public static let maxBytes = 256 * 1024
    nonisolated static let idPattern = "^[a-z0-9][a-z0-9_-]{0,63}$"
    nonisolated public static func isID(_ s: String) -> Bool { s.range(of: idPattern, options: .regularExpression) != nil }

    public let dir: URL
    /// Reads only: no folder made, no order written back, saves refused. For readers such as the MCP server.
    public let readOnly: Bool
    public var settingsURL: URL { dir.deletingLastPathComponent().appending(path: "settings.json") }
    /// What the running app shows, for `spotter mcp` (see `MCP.snapshot`).
    public var stateURL: URL { dir.deletingLastPathComponent().appending(path: "state.json") }

    /// In bar order.
    public private(set) var spotters: [Spotter] = []
    /// The ones not turned off: in the bar, running, alerting.
    public var on: [Spotter] { spotters.filter { !$0.off } }
    /// What is wrong with a file, by id.
    public private(set) var errors: [String: String] = [:]
    /// Broken files that never loaded: shown by id only until fixed.
    public private(set) var placeholders: Set<String> = []
    public private(set) var settings = Settings()
    public private(set) var settingsError: String?

    /// Called after a reload that added, changed or removed spotters (the scheduler and alerts reset on these).
    @ObservationIgnored public var onChange: (@MainActor (Changes) -> Void)?
    @ObservationIgnored private var texts: [String: String] = [:]
    @ObservationIgnored private var settingsText: String?
    @ObservationIgnored private var watcher: FolderWatch?

    /// `SPOTTER_DIR`, or ~/.config/spotter/spotters.
    nonisolated public static var defaultDir: URL {
        let p = ProcessInfo.processInfo.environment["SPOTTER_DIR"].flatMap { $0.isEmpty ? nil : $0 } ?? "~/.config/spotter/spotters"
        return URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL
    }

    public init(dir: URL = SpotterStore.defaultDir, readOnly: Bool = false) {
        self.dir = dir
        self.readOnly = readOnly
        if !readOnly {
            // private to you: a source url can hold a token
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        }
        reload()
    }

    public func spotter(_ id: String) -> Spotter? { spotters.first { $0.id == id } }

    // MARK: loading

    /// Reads the folder and settings.json. Files whose text didn't change keep their spotter as is.
    @discardableResult public func reload() -> Changes {
        loadSettings()
        var ch = Changes(), byId = Dictionary(uniqueKeysWithValues: spotters.map { ($0.id, $0) }), seen = Set<String>()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        for name in names where name.hasSuffix(".json") {
            let id = String(name.dropLast(5))
            guard Self.isID(id) else { continue }
            seen.insert(id)
            let text = read(dir.appending(path: name))
            guard texts[id] != text else { continue }
            texts[id] = text
            switch Self.load(id: id, text: text) {
            case let .success(s):
                errors[id] = nil
                if placeholders.remove(id) != nil || byId[id].map({ $0.raw != s.raw }) == true { ch.changed.insert(id) }
                else if byId[id] == nil { ch.added.insert(id) }
                byId[id] = s
            case let .failure(e):
                if errors[id] != e.message { log.error("\(id, privacy: .public).json: \(e.message, privacy: .public)") }
                errors[id] = e.message
                if byId[id] == nil {
                    byId[id] = Spotter(id: id, raw: .object([("name", .string(id)), ("icon", .string("file")), ("blocks", .array([]))]))
                    placeholders.insert(id)
                    ch.added.insert(id)
                }
            }
        }
        for id in byId.keys where !seen.contains(id) {
            byId[id] = nil; texts[id] = nil; errors[id] = nil; placeholders.remove(id)
            ch.removed.insert(id)
        }
        let sorted = sortedByOrder(Array(byId.values))
        if sorted != spotters { spotters = sorted }
        writeOrderBack()
        if !ch.isEmpty { onChange?(ch) }
        return ch
    }

    static func load(id: String, text: String?) -> Result<Spotter, Failure> {
        guard let text else { return .failure(Failure(message: "the file can't be read, or is over 256 KB")) }
        do {
            let j = try JSON.parse(text)
            if let problem = Spotter.check(j) { return .failure(Failure(message: problem)) }
            return .success(Spotter(id: id, raw: j))
        } catch { return .failure(Failure(message: error.message)) }
    }

    private func read(_ url: URL) -> String? {
        guard let d = try? Data(contentsOf: url), d.count <= Self.maxBytes else { return nil }
        return String(decoding: d, as: UTF8.self)
    }

    private func loadSettings() {
        let text = FileManager.default.fileExists(atPath: settingsURL.path) ? read(settingsURL) ?? "" : ""
        guard text != settingsText else { return }
        settingsText = text
        if text.isEmpty { settings = Settings(); settingsError = nil; return }
        do {
            let j = try JSON.parse(text)
            guard j.object != nil else { settingsError = "settings.json must hold one JSON object"; return }
            if settings.raw != j { settings = Settings(raw: j) }
            settingsError = nil
        } catch { settingsError = "settings.json: \(error.message)" }
    }

    /// `settings.order` first, then the rest by id.
    private func sortedByOrder(_ list: [Spotter]) -> [Spotter] {
        let at = Dictionary(settings.order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return list.sorted { (at[$0.id] ?? .max, $0.id) < (at[$1.id] ?? .max, $1.id) }
    }

    /// Keeps settings.order in step with the files (as the web engine's `order()` does). Never over a broken settings.json.
    private func writeOrderBack() {
        guard settingsError == nil, !readOnly else { return }
        let ids = spotters.map(\.id).filter { !placeholders.contains($0) }, o = settings.order
        guard ids != o.filter(ids.contains) || ids.contains(where: { !o.contains($0) }) else { return }
        var s = settings
        s.order = ids
        try? saveSettings(s)
    }

    // MARK: writing

    /// An id made from a name that no file uses yet: "API health" → "api-health", then "api-health-2".
    public func freeID(for name: String) -> String {
        let words = name.folding(options: .diacriticInsensitive, locale: nil).lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }
        let base = String(String(words).split(separator: "-").joined(separator: "-").prefix(40))
        let start = base.isEmpty ? "spotter" : base
        var id = start, n = 2
        while spotter(id) != nil || FileManager.default.fileExists(atPath: dir.appending(path: id + ".json").path) { id = "\(start)-\(n)"; n += 1 }
        return id
    }

    /// Checks and writes a spotter file, then reloads. A file with a problem is not written, and neither is one that
    /// changed on disk since `expecting` (the text the edit started from; by default, the text the store last loaded),
    /// so an edit never overwrites newer work by hand or by an agent.
    public func save(_ s: Spotter, expecting: String? = nil) throws(Failure) {
        guard Self.isID(s.id) else { throw Failure(message: "a spotter id is lowercase letters, digits, - and _") }
        if let problem = Spotter.check(s.raw) { throw Failure(message: problem) }
        let url = dir.appending(path: s.id + ".json")
        guard read(url) == (expecting ?? texts[s.id]) else { throw Failure(message: "\(s.id).json changed on disk; reload it before saving") }
        try write(s.raw.pretty(), to: url)
        reload()
    }

    /// Turns a spotter on or off: `"off": true` in its file, removed when it's back on.
    public func turn(_ id: String, on: Bool) throws(Failure) {
        guard var s = spotter(id), !placeholders.contains(id) else { return }
        s.raw.set("off", on ? nil : .bool(true))
        try save(s)
    }

    public func saveSettings(_ s: Settings) throws(Failure) {
        let text = s.raw.pretty()
        try write(text, to: settingsURL)
        settingsText = text
        settingsError = nil
        if s != settings { settings = s }
        let sorted = sortedByOrder(spotters)
        if sorted != spotters { spotters = sorted }
    }

    /// Moves `<id>.json` to `.trash/<id>-YYYYmmdd-HHMMSS.json`, then reloads.
    public func remove(_ id: String) throws(Failure) {
        guard !readOnly else { throw Failure(message: "this store only reads") }
        guard Self.isID(id) else { throw Failure(message: "a spotter id is lowercase letters, digits, - and _") }
        let trash = dir.appending(path: ".trash")
        try? FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        guard rename(dir.appending(path: id + ".json").path, trash.appending(path: "\(id)-\(f.string(from: Date())).json").path) == 0 else {
            throw Failure(message: "could not move \(id).json to .trash: \(String(cString: strerror(errno)))")
        }
        reload()
    }

    /// Writes `.<name>.tmp`, then renames it over the file, so a watcher never sees half a file.
    private func write(_ text: String, to url: URL) throws(Failure) {
        guard !readOnly else { throw Failure(message: "this store only reads") }
        let tmp = url.deletingLastPathComponent().appending(path: "." + url.lastPathComponent + ".tmp")
        do { try Data(text.utf8).write(to: tmp) } catch { throw Failure(message: "could not write \(url.lastPathComponent): \(error.localizedDescription)") }
        guard rename(tmp.path, url.path) == 0 else { throw Failure(message: "could not write \(url.lastPathComponent): \(String(cString: strerror(errno)))") }
    }

    // MARK: watching

    /// Reloads when a spotter file or settings.json changes, including edits in place.
    public func watch() {
        guard watcher == nil else { return }
        watcher = FolderWatch(dir.deletingLastPathComponent().path) { [weak self] in self?.reload() }
    }

    public func stopWatching() { watcher = nil }
}

/// FSEvents on a folder (file-level events, so edits in place are seen too), delivered on the main queue.
/// Coalesces bursts over `latency` seconds; only `.json` paths outside `.trash` count.
// ponytail: watches the whole parent folder; if SPOTTER_DIR sits in a busy tree, watch the folder and settings.json separately.
final class FolderWatch: @unchecked Sendable {  // only touched on the main queue
    private var stream: FSEventStreamRef?
    let onChange: @MainActor () -> Void

    init(_ path: String, latency: Double = 0.3, onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes)
        stream = FSEventStreamCreate(nil, { _, info, _, paths, _, _ in
            guard let info, let paths = unsafeBitCast(paths, to: NSArray.self) as? [String],
                  paths.contains(where: { $0.hasSuffix(".json") && !$0.contains("/.trash/") }) else { return }
            let me = Unmanaged<FolderWatch>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { me.onChange() }
        }, &ctx, [path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags)
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}

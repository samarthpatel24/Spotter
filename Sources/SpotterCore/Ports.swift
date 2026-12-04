import Darwin
import Foundation

/// `app://ports`: every TCP port a process of yours is listening on (dev servers, previews, databases), with its program,
/// folder, and the `spotter run` job or agent session it belongs to. Read from the kernel; nothing is run.
public enum Ports {
    /// Programs that belong to macOS (AirPlay on 5000 and 7000, say), never something you started.
    static let system = ["/System/", "/usr/libexec/", "/usr/sbin/"]

    /// Something you'd look for here, not a desktop app's own port (a browser's debugging port, an editor's): the main
    /// program of an app right in an Applications folder is left out, but tools inside one stay (Xcode's python3 runs
    /// from Xcode.app/…/Python.app/Contents/MacOS/Python). Docker and OrbStack stay too: their ports are your containers'.
    // ponytail: by where the program lives; a "show" list in settings if someone's dev server is a desktop app
    static func isDev(_ exe: String) -> Bool {
        if system.contains(where: exe.hasPrefix) { return false }
        let apps = ["/Applications/", NSHomeDirectory() + "/Applications/", "/private/var/folders/"]
        let topApp = apps.contains { a in exe.hasPrefix(a) && exe.dropFirst(a.count).range(of: #"^[^/]+\.app/Contents/MacOS/"#, options: .regularExpression) != nil }
        let desktopApp = topApp || exe.contains(".app.bundle/Contents/MacOS/")
        return !desktopApp || ["docker", "orbstack"].contains { exe.lowercased().contains($0) }
    }

    public static func list(jobs: URL = Jobs.dir, agents: URL = Agents.dir) -> JSON {
        let running = Jobs.list(in: jobs).compactMap { j -> (pid: Int, name: String)? in
            guard j.job["status"]?.string == "running", let pid = j.job["pid"]?.number else { return nil }
            return (Int(pid), j.job["name"]?.string ?? j.id)
        }
        let sessions = ((try? FileManager.default.contentsOfDirectory(at: agents, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }.compactMap(JSON.load)
            .filter { $0["status"]?.string != "done" && !($0["folder"]?.string ?? "").isEmpty }
        var seen = Set<[Int]>(), rows: [JSON] = []
        for (pid, port) in listening() where seen.insert([Int(pid), port]).inserted {
            let exe = path(pid)
            if !isDev(exe) { continue }
            let folder = cwd(pid), group = Jobs.processes(KERN_PROC_PID, pid)?.first.map { Int($0.kp_eproc.e_pgid) }
            // a job's command runs in its own process group, led by the pid the job records
            let job = running.first { $0.pid == group }?.name
            // ponytail: an agent's server is matched by folder; two sessions in one folder show the deepest match
            let agent = sessions.filter { s in s["folder"]?.string.map { folder == $0 || folder.hasPrefix($0 + "/") } == true }
                .max { ($0["folder"]?.string?.count ?? 0) < ($1["folder"]?.string?.count ?? 0) }
            // paths shortened to their last part: "python3.12 uvicorn main:app", not two home folders
            let args = arguments(pid).map { $0.hasPrefix("/") ? ($0 as NSString).lastPathComponent : $0 }
            // who started it: a job's name, or the agent working in that folder
            var from = job ?? ""
            if job == nil, let a = agent {
                let who: String? = a["agent"]?.string.map { Agents.names[$0] ?? $0 }
                from = [who, a["project"]?.string].compactMap { $0 }.joined(separator: " · ")
            }
            let name = (exe.isEmpty ? args.first ?? "?" : exe) as NSString
            let command = String(args.joined(separator: " ").prefix(120))
            let row: [(String, JSON)] = [
                ("port", .number(Double(port))), ("pid", .number(Double(pid))),
                ("name", .string(name.lastPathComponent)), ("command", .string(command)),
                ("folder", .string((folder as NSString).abbreviatingWithTildeInPath)),
                ("project", .string((folder as NSString).lastPathComponent)),
                ("from", .string(from)), ("url", .string("http://localhost:\(port)")),
            ]
            rows.append(.object(row))
        }
        return .array(rows.sorted { ($0["port"]?.number ?? 0) < ($1["port"]?.number ?? 0) })
    }

    /// Ask the process listening on `port` to quit (SIGTERM, as Ctrl-C would). Only a process of yours that's listening
    /// there now and that this list would show: a spotter file names the pid, so a bare pid could be any process.
    public static func stop(pid: Int, port: Int) -> Bool {
        let p = pid_t(pid)
        guard p > 1, p != getpid(), isDev(path(p)), listening().contains(where: { $0.0 == p && $0.1 == port }) else { return false }
        return kill(p, SIGTERM) == 0
    }

    /// (pid, port) for every listening TCP socket the kernel lets us see (your own processes).
    static func listening() -> [(pid_t, Int)] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        var out: [(pid_t, Int)] = []
        for pid in pids.prefix(max(0, n)) where pid > 0 {
            let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard size > 0 else { continue }
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / MemoryLayout<proc_fdinfo>.stride)
            let got = Int(proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, size)) / MemoryLayout<proc_fdinfo>.stride
            for fd in fds.prefix(got) where fd.proc_fdtype == PROX_FDTYPE_SOCKET {
                var si = socket_fdinfo()
                let want = Int32(MemoryLayout<socket_fdinfo>.size)
                guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &si, want) == want,
                      si.psi.soi_kind == SOCKINFO_TCP, si.psi.soi_proto.pri_tcp.tcpsi_state == TSI_S_LISTEN else { continue }
                out.append((pid, Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: si.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport)))))
            }
        }
        return out
    }

    static func path(_ pid: pid_t) -> String {
        var buf = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buf, 4096) > 0 else { return "" }
        return String(decoding: buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    static func cwd(_ pid: pid_t) -> String {
        var vp = proc_vnodepathinfo()
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vp, Int32(MemoryLayout<proc_vnodepathinfo>.size)) > 0 else { return "" }
        return withUnsafeBytes(of: vp.pvi_cdir.vip_path) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
    }

    /// A process's arguments, argv[0] first (KERN_PROCARGS2: argc, the program's path, padding, then argv).
    static func arguments(_ pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0, size > 4 else { return [] }
        let argc = Int(buf.withUnsafeBytes { $0.load(as: Int32.self) })
        // never past argv: the environment follows it, and a process that retitles itself (node) leaves argv blank
        guard var i = buf[4..<size].firstIndex(of: 0) else { return [] }
        while i < size, buf[i] == 0 { i += 1 }
        return buf[i..<size].split(separator: 0, omittingEmptySubsequences: false).prefix(argc)
            .map { String(decoding: $0, as: UTF8.self) }.filter { !$0.isEmpty }
    }
}

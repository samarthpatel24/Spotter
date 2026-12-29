import Darwin
import Foundation
import Testing
@testable import SpotterCore

struct PortTests {
    @Test func listsAListeningPortWithWhoStartedIt() throws {
        // a real listening socket in this process
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(fd) }
        var a = sockaddr_in(sin_len: UInt8(MemoryLayout<sockaddr_in>.size), sin_family: sa_family_t(AF_INET), sin_port: 0,
                            sin_addr: in_addr(s_addr: inet_addr("127.0.0.1")), sin_zero: (0, 0, 0, 0, 0, 0, 0, 0))
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        try #require(withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, len) == 0 && listen(fd, 1) == 0 && getsockname(fd, $0, &len) == 0 } })
        let port = Double(UInt16(bigEndian: a.sin_port))

        let tmp = FileManager.default.temporaryDirectory.appending(path: "spotter-ports-\(UUID().uuidString)")
        let jobs = tmp.appending(path: "jobs"), agents = tmp.appending(path: "agents")
        for d in [jobs, agents] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        defer { try? FileManager.default.removeItem(at: tmp) }
        let here = Ports.cwd(getpid())
        JSON.object([("agent", .string("codex")), ("project", .string("web")), ("folder", .string(here)), ("status", .string("working"))])
            .savePrivately(to: agents.appending(path: "codex-1.json"))
        // this process's row: a child another test starts meanwhile can inherit the socket and list the same port
        let row = { Ports.list(jobs: jobs, agents: agents).array?.first { $0["port"]?.number == port && $0["pid"]?.number == Double(getpid()) } }

        let r = try #require(row())
        #expect(r["pid"]?.number == Double(getpid()) && r["url"]?.string == "http://localhost:\(Int(port))")
        #expect(r["from"]?.string == "Codex · web")
        #expect(Ports.arguments(getpid()) == CommandLine.arguments.filter { !$0.isEmpty })  // argv, never the environment after it  // the agent working in its folder

        // a job's command leads its own process group, so a server in that group is the job's
        let now = Date().timeIntervalSince1970
        Jobs.write(.object([("name", .string("Dev server")), ("status", .string("running")), ("pid", .number(Double(getpgrp()))),
                            ("started", .number(now)), ("seen", .number(now))]), "dev", in: jobs)
        #expect(row()?["from"]?.string == "Dev server")
    }

    @Test func leavesOutDesktopAppsButNotToolsInsideThem() {
        #expect(!Ports.isDev("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"))
        #expect(!Ports.isDev("/System/Library/CoreServices/ControlCenter.app/Contents/MacOS/ControlCenter"))
        #expect(Ports.isDev("/Applications/Xcode.app/Contents/Developer/usr/bin/python3"))
        #expect(Ports.isDev("/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/Resources/Python.app/Contents/MacOS/Python"))
        #expect(Ports.isDev("/opt/homebrew/Cellar/python@3.14/3.14.7/Frameworks/Python.framework/Versions/3.14/Resources/Python.app/Contents/MacOS/Python"))
        #expect(Ports.isDev("/Applications/Docker.app/Contents/MacOS/com.docker.backend"))
    }

    @Test func stopsOnlyWhatListensThere() throws {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = ["-c", "import socket,time;s=socket.socket();s.bind(('127.0.0.1',0));s.listen();print(s.getsockname()[1],flush=True);time.sleep(30)"]
        p.standardOutput = out
        try p.run()
        defer { if p.isRunning { p.terminate() } }
        let line = String(decoding: out.fileHandleForReading.availableData, as: UTF8.self)
        let port = try #require(Int(line.trimmingCharacters(in: .whitespacesAndNewlines)))
        let pid = Int(p.processIdentifier)
        #expect(!Ports.stop(pid: pid, port: port + 1))  // not what listens there
        #expect(!Ports.stop(pid: Int(getpid()), port: port))  // a pid that isn't the one listening
        #expect(Ports.stop(pid: pid, port: port))
        p.waitUntilExit()
        #expect(p.terminationReason == .uncaughtSignal && p.terminationStatus == SIGTERM)
    }
}

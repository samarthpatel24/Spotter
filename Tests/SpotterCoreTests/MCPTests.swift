import Foundation
import Testing
@testable import SpotterCore

@MainActor @Suite struct MCPTests {
    func send(_ store: SpotterStore, _ json: String) throws -> JSON? { try MCP.handle(json, store: store).map { try JSON.parse($0) } }
    func text(_ r: JSON?) -> String? { r?["result"]?["content"]?[0]?["text"]?.string }

    @Test func speaksMCPAndOnlyReads() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "spotter-mcp-\(UUID().uuidString)"), dir = root.appending(path: "spotters")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try #"{"name":"Status","sources":{"s":{"url":"https://example.com/s.json"}},"blocks":[]}"#.write(to: dir.appending(path: "status.json"), atomically: true, encoding: .utf8)
        try #"{"blocks":[]}"#.write(to: dir.appending(path: "broken.json"), atomically: true, encoding: .utf8)
        let store = SpotterStore(dir: dir, readOnly: true)

        let hello = try send(store, #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#)
        #expect(hello?["result"]?["serverInfo"]?["name"]?.string == "spotter" && hello?["id"] == .number(1))
        #expect(MCP.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, store: store) == nil)
        #expect(try send(store, #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)?["result"]?["tools"]?.array?.compactMap { $0["name"]?.string } == ["guide", "list", "get", "check", "state"])

        let list = try #require(text(send(store, #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"list","arguments":{}}}"#)))
        #expect(list.contains(#""id": "status""#) && list.contains(#""problem": "\"name\" must be text""#))
        #expect(text(try send(store, #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"get","arguments":{"id":"status"}}}"#))?.contains("example.com") == true)
        let escape = try send(store, #"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"get","arguments":{"id":"../settings"}}}"#)
        #expect(escape?["result"]?["isError"] == .bool(true))
        #expect(text(try send(store, #"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"check","arguments":{"text":"{\"name\":\"A\",\"blocks\":[]}"}}}"#)) == "ok")
        #expect(text(try send(store, #"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"check","arguments":{"text":"{\"name\":\"A\",\"blocks\":[],\"link\":\"file:///x\"}"}}}"#)) == #""link" must start with http:// or https://"#)
        #expect(try send(store, #"{"jsonrpc":"2.0","id":8,"method":"nope"}"#)?["error"]?["code"] == .number(-32601))
        #expect(try send(store, "not json")?["error"]?["code"] == .number(-32700))

        // state: the app's snapshot only while the app runs; jobs and agents by status, never their commands
        let jobs = root.appending(path: "jobs"), agents = root.appending(path: "agents")
        try FileManager.default.createDirectory(at: jobs, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)
        try #"{"name":"dev","command":["npm","run","dev","--token=SECRET"],"status":"failed","exit":1,"started":1,"tail":["SECRET log"]}"#.write(to: jobs.appending(path: "dev.json"), atomically: true, encoding: .utf8)
        try #"{"agent":"claude-code","project":"api","status":"needs_you","cmd":"curl SECRET","last":2}"#.write(to: agents.appending(path: "claude-code-s.json"), atomically: true, encoding: .utf8)
        MCP.snapshot([(id: "status", name: "Status", state: SpotterState(text: "Offline", tone: .bad), updated: nil, broken: false)]).savePrivately(to: store.stateURL)
        var s = MCP.state(store: store, jobs: jobs, agents: agents)
        #expect(s["spotter_running"] == .bool(false) && s["spotters"] == .null)  // a closed app's snapshot is old news
        let app = Agents.holdAppLock(in: agents); defer { close(app) }
        s = MCP.state(store: store, jobs: jobs, agents: agents)
        #expect(s["spotters"]?[0]?["status"]?.string == "Offline")
        #expect(s["jobs"]?[0]?["status"]?.string == "failed" && s["jobs"]?[0]?["exit"] == .number(1))
        #expect(s["agents"]?[0]?["status"]?.string == "needs_you")
        #expect(!s.compact().contains("SECRET"))
        #expect(!FileManager.default.fileExists(atPath: dir.appending(path: ".trash").path))
    }
}

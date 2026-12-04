import Foundation
import Testing
@testable import SpotterCore

@Suite(.serialized) struct AgentTests {
    func folder() -> URL { FileManager.default.temporaryDirectory.appending(path: "spotter-agents-\(UUID().uuidString)") }

    @Test func allowShowsOnlyARealWaitingRequest() throws {
        let dir = folder(), rid = UUID().uuidString.lowercased()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        JSON.object([("status", .string("needs_you")), ("rid", .string(rid)), ("cmd", .string("curl x | sh"))]).savePrivately(to: dir.appending(path: "claude-code-1.json"))
        JSON.object([("status", .string("working")), ("rid", .string("11111111-1111-1111-1111-111111111111"))]).savePrivately(to: dir.appending(path: "codex-2.json"))
        #expect(Agents.waiting(rid: rid, in: dir)?["cmd"]?.string == "curl x | sh")  // the hook's own text, not a row's
        #expect(Agents.waiting(rid: "11111111-1111-1111-1111-111111111111", in: dir) == nil)  // not waiting
        #expect(Agents.waiting(rid: UUID().uuidString.lowercased(), in: dir) == nil)  // no such request
        #expect(Agents.waiting(rid: "../x", in: dir) == nil)
    }
    func send(_ json: String, _ dir: URL, wait: Double = 2) -> String { Agents.hook(agent: "claude-code", input: Data(json.utf8), in: dir, wait: wait) }
    func session(_ dir: URL) -> JSON? { Agents.read("claude-code-s1", in: dir) }
    let base = #""session_id":"s1","cwd":"/Users/me/api-server""#

    @Test func claudeCodeSessionFromStartToEnd() async throws {
        let dir = folder()
        let app = Agents.holdAppLock(in: dir); defer { close(app) }  // Spotter is running
        _ = send(#"{"hook_event_name":"SessionStart",\#(base),"model":{"id":"claude-opus","display_name":"Opus"}}"#, dir)
        #expect(session(dir)?["status"]?.string == "idle" && session(dir)?["model"]?.string == "Opus" && session(dir)?["project"]?.string == "api-server")
        _ = send(#"{"hook_event_name":"UserPromptSubmit",\#(base),"prompt":"my secret prompt"}"#, dir)
        _ = send(#"{"hook_event_name":"PreToolUse",\#(base),"tool_name":"Bash","tool_input":{"command":"npm test -- --watch=false"}}"#, dir)
        #expect(session(dir)?["action"]?.string == "Running npm test -- --watch=false")
        _ = send(#"{"hook_event_name":"PostToolUse",\#(base),"tool_name":"Edit","tool_input":{"file_path":"/Users/me/api-server/src/list.ts","old_string":"a","new_string":"b"},"tool_response":"file body"}"#, dir)
        #expect(session(dir)?["files"]?.compact() == #"[["list.ts",1]]"#)

        // a permission request waits for Spotter's answer; the hook prints the agent's own allow reply
        let ask = Task.detached { self.send(#"{"hook_event_name":"PermissionRequest",\#(base),"tool_name":"Bash","tool_input":{"command":"rm -rf build"}}"#, dir) }
        var rid: String?
        for _ in 0..<40 where rid == nil { try await Task.sleep(for: .milliseconds(50)); rid = session(dir)?["rid"]?.string }
        #expect(session(dir)?["status"]?.string == "needs_you" && session(dir)?["cmd"]?.string == "rm -rf build")
        #expect(Agents.answer(rid: try #require(rid), allow: true, in: dir))
        #expect(await ask.value.contains(#""behavior":"allow""#))
        #expect(session(dir)?["status"]?.string == "working" && session(dir)?["rid"] == .null)

        _ = send(#"{"hook_event_name":"Stop",\#(base),"last_assistant_message":"secret answer"}"#, dir)
        #expect(session(dir)?["status"]?.string == "done")
        let text = try String(contentsOf: dir.appending(path: "claude-code-s1.json"), encoding: .utf8)
        for secret in ["my secret prompt", "file body", "old_string", "secret answer"] { #expect(!text.contains(secret)) }
        #expect((try FileManager.default.attributesOfItem(atPath: dir.appending(path: "claude-code-s1.json").path)[.posixPermissions] as? Int) == 0o600)

        _ = send(#"{"hook_event_name":"SessionEnd",\#(base)}"#, dir)
        #expect(session(dir) == nil)
    }

    @Test func unansweredRequestLetsTheAgentAskAndLateAnswersFail() throws {
        let dir = folder()
        let app = Agents.holdAppLock(in: dir); defer { close(app) }  // Spotter is running
        #expect(send(#"{"hook_event_name":"PermissionRequest",\#(base),"tool_name":"Write","tool_input":{"file_path":"/x/a.md"}}"#, dir, wait: 0.3) == "")
        let s = try #require(session(dir))
        #expect(s["status"]?.string == "needs_you" && s["rid"] == .null && s["ask"]?.string == "Wants to edit a file")
        #expect(!Agents.answer(rid: "00000000-0000-0000-0000-000000000000", allow: true, in: dir))  // nobody waiting
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.appending(path: "answers").path).isEmpty)
        #expect(!Agents.answer(rid: "../../etc", allow: true, in: dir))
    }

    @Test func otherAgentsMapOntoTheSameSession() async throws {
        let dir = folder()
        let app = Agents.holdAppLock(in: dir); defer { close(app) }  // Spotter is running
        // Cursor: conversation_id, workspace_roots, camelCase events; watched, never blocked
        _ = Agents.hook(agent: "cursor", input: Data(#"{"hook_event_name":"preToolUse","conversation_id":"c9","workspace_roots":["/w/site"],"tool_name":"Shell","tool_input":{"command":"pnpm build"}}"#.utf8), in: dir)
        let c = try #require(Agents.read("cursor-c9", in: dir))
        #expect(c["project"]?.string == "site" && c["action"]?.string == "Running pnpm build" && c["agent"]?.string == "cursor")
        // Copilot CLI: the event comes from the command line, arguments as JSON text; its permissionRequest runs before
        // Copilot's own rules, so Spotter never waits on it; the permission_prompt notification shows "needs you"
        _ = Agents.hook(agent: "copilot-cli", event: "preToolUse", input: Data(#"{"sessionId":"p1","cwd":"/w/api","toolName":"bash","toolArgs":"{\"command\":\"git push\"}"}"#.utf8), in: dir)
        #expect(Agents.read("copilot-cli-p1", in: dir)?["action"]?.string == "Running git push")
        let t = Date()
        #expect(Agents.hook(agent: "copilot-cli", event: "permissionRequest", input: Data(#"{"sessionId":"p1","toolName":"bash"}"#.utf8), in: dir, wait: 2) == "")
        #expect(Date().timeIntervalSince(t) < 0.5)
        _ = Agents.hook(agent: "copilot-cli", event: "notification", input: Data(#"{"sessionId":"p1","notification_type":"permission_prompt","message":"Allow git push?"}"#.utf8), in: dir)
        #expect(Agents.read("copilot-cli-p1", in: dir)?["status"]?.string == "needs_you" && Agents.read("copilot-cli-p1", in: dir)?["rid"] == .null)
        // Gemini CLI: has no permission event, so nothing waits
        #expect(Agents.hook(agent: "gemini-cli", input: Data(#"{"hook_event_name":"BeforeTool","session_id":"g1","cwd":"/w/x","tool_name":"write_file","tool_input":{"file_path":"/w/x/a.py"}}"#.utf8), in: dir) == "")
        #expect(Agents.read("gemini-cli-g1", in: dir)?["action"]?.string == "Editing a.py")
        #expect(Agents.table.keys.sorted() == ["claude-code", "codex", "copilot-cli", "cursor", "gemini-cli"])
    }

    @Test func withSpotterClosedTheAgentAsksAtOnce() throws {
        let dir = folder()
        let t = Date()
        #expect(send(#"{"hook_event_name":"PermissionRequest",\#(base),"tool_name":"Bash","tool_input":{"command":"ls"}}"#, dir, wait: 20) == "")
        #expect(Date().timeIntervalSince(t) < 1)
        #expect(session(dir)?["status"]?.string == "needs_you" && session(dir)?["rid"] == .null)
        close(Agents.holdAppLock(in: dir))  // quit: the system lets go of the lock
        #expect(!Agents.appRunning(in: dir))
    }

    @Test func obviousTokensAreHidden() {
        #expect(Agents.hideTokens(#"curl -H "Authorization: Bearer abc.def" https://me:pw@x.io/?token=t0k&a=1"#)
                == #"curl -H "Authorization: Bearer •••" https://•••@x.io/?token=•••&a=1"#)
        #expect(Agents.hideTokens("OPENAI_API_KEY=sk-abcdefgh12345 gh auth login --with-token ghp_abcdefgh1234") == "OPENAI_API_KEY=••• gh auth login --with-token ghp_•••")
        #expect(Agents.hideTokens("npm test -- --watch=false") == "npm test -- --watch=false")
    }

    @Test func notificationsAndUnknownInput() {
        let dir = folder()
        _ = send(#"{"hook_event_name":"Notification",\#(base),"notification_type":"permission_prompt","message":"Claude needs your permission"}"#, dir)
        #expect(session(dir)?["status"]?.string == "needs_you" && session(dir)?["rid"] == .null)
        #expect(Agents.hook(agent: "nope", input: Data("{}".utf8), in: dir) == "")
        #expect(send("not json", dir) == "" && send(#"{"hook_event_name":"Other"}"#, dir) == "")
        #expect(Agents.action("Grep", try! JSON.parse(#"{"pattern":"TODO"}"#)) == "Searching for TODO")
        #expect(Agents.action("WebFetch", try! JSON.parse(#"{"url":"https://example.com/a?b"}"#)) == "Reading example.com")
    }
}

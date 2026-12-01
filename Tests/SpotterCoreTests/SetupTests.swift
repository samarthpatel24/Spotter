import Foundation
import Testing
@testable import SpotterCore

@Suite struct SetupTests {
    let bin = "/Users/me/.local/bin/spotter"

    @Test func claudeCodeKeepsWhatWasThereAndAddsOnce() throws {
        let before = try JSON.parse(#"{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]},"permissions":{"allow":["Bash(ls)"]}}"#)
        let once = Setup.apply(before, agent: "claude-code", spotter: bin)
        #expect(once["model"]?.string == "opus" && once["permissions"] == before["permissions"])
        #expect(once["hooks"]?["Stop"]?.array?.count == 2)  // theirs, then Spotter's
        #expect(once["hooks"]?["Stop"]?[0] == before["hooks"]?["Stop"]?[0])
        #expect(once["hooks"]?["PermissionRequest"]?[0]?["hooks"]?[0]?["command"]?.string == "\(bin) hook claude-code")
        #expect(once["hooks"]?.object?.count == 8)
        #expect(once["hooks"]?["PreToolUse"]?[0]?["hooks"]?[0]?["async"] == .bool(true) && once["hooks"]?["PermissionRequest"]?[0]?["hooks"]?[0]?["async"] == nil)
        #expect(Setup.apply(once, agent: "claude-code", spotter: bin) == once)  // again: no change
        #expect(Setup.apply(once, agent: "claude-code", spotter: bin, remove: true) == before)
    }

    @Test func otherShapes() {
        let cursor = Setup.apply(nil, agent: "cursor", spotter: bin)
        #expect(cursor["version"] == .number(1) && cursor["hooks"]?["preToolUse"]?[0]?["command"]?.string == "\(bin) hook cursor")
        let copilot = Setup.apply(nil, agent: "copilot-cli", spotter: "/Apps/My Tools/spotter")
        #expect(copilot["hooks"]?["preToolUse"]?[0]?["bash"]?.string == #""/Apps/My Tools/spotter" hook copilot-cli preToolUse"#)
        #expect(copilot["hooks"]?["PreToolUse"] == nil)  // only the CLI's own event names
        #expect(Setup.apply(Setup.apply(nil, agent: "codex", spotter: bin), agent: "codex", spotter: bin, remove: true)["hooks"] == nil)
    }

    @Test func writesWithABackupAndKeepsThePermissions() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "spotter-setup-\(UUID().uuidString)"), f = dir.appending(path: "settings.json")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try #"{"a":1}"#.write(to: f, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: f.path)
        try Setup.write(Setup.apply(try JSON.parse(#"{"a":1}"#), agent: "claude-code", spotter: bin), to: f)
        #expect(try String(contentsOf: dir.appending(path: "settings.json.before-spotter"), encoding: .utf8) == #"{"a":1}"#)
        #expect((try FileManager.default.attributesOfItem(atPath: f.path)[.posixPermissions] as? Int) == 0o600)
        #expect(try JSON.parse(Data(contentsOf: f))["hooks"]?["Stop"] != nil)
    }
}

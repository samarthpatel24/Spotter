import Foundation
import Testing
@testable import SpotterCore

/// The agent guide stays true to the app: its full examples pass `check`, it lists every block type, look and icon,
/// and the Claude Code skill is exactly `spotter guide --skill`.
struct GuideTests {
    /// Every ```json block in the guide that is a whole file (it has "blocks").
    var files: [String] {
        Guide.text.components(separatedBy: "```json\n").dropFirst().map { $0.components(separatedBy: "\n```")[0] }
            .filter { $0.hasPrefix("{") && $0.contains("\"blocks\"") }
    }

    @Test func everyFullExampleIsAValidSpotterFile() throws {
        #expect(files.count >= 4)
        for f in files { #expect(Spotter.check(try JSON.parse(f)) == nil, "\(f.prefix(60))") }
    }

    @Test func listsEveryBlockTypeLookAndIcon() {
        for t in Spotter.blockTypes { #expect(Guide.text.contains("| `\(t)` |"), "block type \(t)") }
        for l in Spotter.looks { #expect(Guide.text.contains("`\(l)`"), "look \(l)") }
        for (group, icons) in Spotter.iconGroups {
            #expect(Guide.text.contains("- \(group): " + icons.map { "`\($0)`" }.joined(separator: ", ")), "icons in \(group)")
        }
    }

    @Test func theClaudeCodeSkillIsTheGuide() throws {
        let skill = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../claude-plugin/skills/spotter/SKILL.md")
        let text = try String(contentsOf: skill, encoding: .utf8)
        #expect(text == Guide.skill, "SKILL.md is out of date: run  swift run spotter guide --skill > claude-plugin/skills/spotter/SKILL.md")
    }
}

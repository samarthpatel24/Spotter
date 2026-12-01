import Foundation
import Testing
@testable import SpotterCore

@Suite struct DraftTests {
    let sample = try! JSON.parse(#"{"latency_ms":182,"p99":410,"uptime":99.98,"errors":0,"status":"ok","region":"eu","up":true,"recent_ms":[171,190,182],"checks":[{"name":"db","status":"ok","ms":4}],"build":{"id":12,"state":"running"},"weird key":1}"#)

    @Test func fieldsAndWhatStartsTicked() {
        let f = Draft.fields(sample)
        #expect(f.map(\.path) == ["latency_ms", "p99", "uptime", "errors", "status", "region", "up", "recent_ms", "checks", "build.id", "build.state"])
        #expect(f.filter(\.likely).map(\.path) == ["latency_ms", "p99", "uptime", "status", "recent_ms", "checks", "build.state"])
        #expect(f.first { $0.path == "recent_ms" }?.sample == "171, 190, 182")
        #expect(Draft.fields(try! JSON.parse(#"[{"a":1}]"#)).map(\.path) == [""])  // a reply that is a list is one table
    }

    @Test func aSpotterFromPickedFields() throws {
        let picked = Draft.fields(sample).filter(\.likely)
        let j = Draft.spotter(name: "API health", icon: "globe", source: .object([("url", .string("https://x.io/h")), ("every", .string("30s"))]), picked: picked, sample: sample)
        #expect(Spotter.check(j) == nil)
        let s = Spotter(id: "api-health", raw: j)
        #expect(s.blocks.map(\.type) == ["value", "value", "value", "chart", "table", "value"])
        #expect(s.blocks[0]["unit"]?.string == "ms" && s.blocks[0].title == "Latency")
        #expect(s.status.word == .string("status") && s.bar.blocks == ["latency-ms"])
        #expect(s.blocks[4]["columns"]?.array?.compactMap { $0["value"]?.string } == ["name", "status", "ms"])
        #expect(s.blocks[4]["columns"]?[1]?["fmt"]?.string == "badge")
        #expect(s.alerts.count == 1)
    }

    @Test func checksTheModelsReply() throws {
        let reply = #"Here you go: {"name":"API","sources":{"x":{"url":"https://wrong"}},"blocks":[{"id":"l","type":"value","value":"latency_ms"}],"alerts":[{"when":"latency_ms","above":800,"say":"Slow"}]} hope it helps"#
        let j = try Draft.fromReply(reply, url: "https://x.io/h").get()
        #expect(j["sources"]?["main"]?["url"]?.string == "https://x.io/h" && j["sources"]?["main"]?["every"]?.string == "30s")
        #expect(throws: (any Error).self) { try Draft.fromReply(#"{"name":"A","blocks":[{"id":"a","type":"gauge"}]}"#, url: "").get() }
        #expect(throws: (any Error).self) { try Draft.fromReply("sorry, I can't", url: "").get() }
        #expect(Draft.prompt("tell me when it's slow", url: "https://x.io/h", fields: Draft.fields(sample)).contains("latency_ms: 182"))
    }

    @Test func templatesMatchTheirFilesAndAreValid() throws {
        let files = Dictionary(uniqueKeysWithValues: try fixtures())
        for t in Templates.all {
            #expect(files[t.id + ".json"]?.trimmingCharacters(in: .newlines) == t.text, "\(t.id)")
            #expect(Spotter.check(try JSON.parse(t.text)) == nil, "\(t.id)")
        }
    }

    @Test func pagePicks() {
        let parts = [Draft.Part(selector: "header.hdr", what: "<header> name, logo, 4 links"), Draft.Part(selector: "#work", what: "<section> projects")]
        let ok = Draft.fromPageReply(#"Sure: {"name":"My header","part":1,"icon":"user"}"#, url: "https://me.example", parts: parts)
        #expect((try? ok.get())?["blocks"]?[0]?["selector"]?.string == "header.hdr")
        #expect((try? ok.get())?["icon"]?.string == "user")
        #expect((try? Draft.fromPageReply(#"{"name":"X","part":"2","icon":"rocket"}"#, url: "https://me.example", parts: parts).get())?["icon"]?.string == "globe")
        if case .success = Draft.fromPageReply(#"{"part":9}"#, url: "https://me.example", parts: parts) { Issue.record("a part that isn't listed") }
    }
}

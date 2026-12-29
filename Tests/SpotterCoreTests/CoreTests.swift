import Foundation
import Testing
@testable import SpotterCore

/// Files the web engine wrote (JSON.stringify(x, null, 2)), so the native core must read and rewrite them byte for byte.
func fixtures() throws -> [(String, String)] {
    let dir = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
    return try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        .map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
}

@Suite struct JSONTests {
    @Test func rewritesEngineFilesByteForByte() throws {
        let files = try fixtures()
        #expect(files.count >= 5)
        for (name, text) in files { #expect(try JSON.parse(text).pretty() == text, "\(name)") }
    }

    @Test func keepsKeyOrderAndUnknownFields() throws {
        var j = try JSON.parse(#"{"zeta":1,"name":"A","custom":{"x":[1,2]},"blocks":[]}"#)
        j.set("name", .string("B"))
        j.set("added", .bool(true))
        #expect(j.compact() == #"{"zeta":1,"name":"B","custom":{"x":[1,2]},"blocks":[],"added":true}"#)
    }

    @Test func stringsAndNumbers() throws {
        let j = try JSON.parse(#"{"s":"a\"b\\c\né😀/","n":[1,-2.5,1e3,0.1]}"#)
        #expect(j["s"]?.string == "a\"b\\c\né😀/")
        #expect(j["n"]?.compact() == "[1,-2.5,1000,0.1]")
        #expect(throws: JSON.ParseError.self) { try JSON.parse("\"a\u{1}\"") }
    }

    @Test func errorsSayWhere() {
        do { _ = try JSON.parse("{\n  \"a\": 1,\n  \"b\" 2\n}"); Issue.record("should fail") }
        catch { #expect((error as? JSON.ParseError)?.message.contains("line 3") == true) }
        #expect(throws: JSON.ParseError.self) { try JSON.parse("{\"a\":1,}") }
        #expect(throws: JSON.ParseError.self) { try JSON.parse("[1] 2") }
    }
}

@Suite struct ValueTests {
    let d = try! JSON.parse(#"{"evals":[[0,0.5,0.61],[100,0.6,0.72]],"sessions":[{"status":"working"},{"status":"needs_you"}],"run":{"epochs":3}}"#)

    @Test func paths() {
        #expect(Value.path(d, "evals[-1][2]") == .number(0.72))
        #expect(Value.path(d, "evals[0][1]") == .number(0.5))
        #expect(Value.path(d, "sessions[*].status") == .array([.string("working"), .string("needs_you")]))
        #expect(Value.path(d, "evals[*][2]") == .array([.number(0.61), .number(0.72)]))
        #expect(Value.path(d, "run.epochs") == .number(3))
        #expect(Value.path(d, "run.missing.deeper") == nil)
        #expect(Value.path(d, "evals[9]") == nil)
    }

    @Test func durations() {
        #expect(Value.duration("5s") == 5)
        #expect(Value.duration("2m") == 120)
        #expect(Value.duration("1.5h") == 5400)
        #expect(Value.duration("1d") == 86400)
        #expect(Value.duration("soon") == nil)
        #expect(Value.duration("5") == nil)
    }

    @Test func human() {
        #expect(Value.human("needs_you") == "Needs you")
        #expect(Value.human("All Systems Operational") == "All Systems Operational")
    }

    @MainActor @Test func expressions() {
        let e = Evaluator()
        #expect(e.value(.string("= d.run.epochs * 2"), data: d) == .number(6))
        #expect(e.value(.string("= d.sessions.filter(s => s.status == 'needs_you').length"), data: d) == .number(1))
        #expect(e.value(.string("= d.evals.at(-1)[0] + ' steps'"), data: d) == .string("100 steps"))
        #expect(e.value(.string("= r.status"), data: d, row: d["sessions"]?[0]) == .string("working"))
        #expect(e.value(.string("status"), data: d, row: d["sessions"]?[1]) == .string("needs_you"))  // a path in a row reads the row
        #expect(e.value(.string("= d.nope.deeper"), data: d) == nil)  // a thrown error is no value
        #expect(e.value(.string("= (("), data: d) == nil)              // a syntax error is no value
        #expect(e.value(.number(4), data: d) == .number(4))
        #expect(e.value(.string("= ({a: [1, true]})"), data: d)?.compact() == #"{"a":[1,true]}"#)
    }

    @MainActor @Test func expressionsShareOneCopyOfTheDataButCantChangeItForOthers() {
        let e = Evaluator(), data = JSON.object([("list", .array([.number(3), .number(1), .number(2)]))])
        #expect(e.value(.string("= d.list.sort()"), data: data)?.compact() == "[1,2,3]")  // sorting in place still works
        #expect(e.value(.string("= d.list[0]"), data: data) == .number(3))                // and left the next one's d alone
        #expect(e.value(.string("= (d.extra = 1, d.extra)"), data: data) == .number(1))
        #expect(e.value(.string("= d.extra"), data: data) == nil)
    }

    @MainActor @Test func runawayExpressionsStop() {
        let e = Evaluator(), t = Date()
        #expect(e.value(.string("= (() => { while (true) {} })()"), data: nil) == nil)
        #expect(Date().timeIntervalSince(t) < 1)
        #expect(e.value(.string("= d.n * 2"), data: try! JSON.parse(#"{"n":21}"#)) == .number(42))  // still works after
    }

    @MainActor @Test func expressionsCannotReachTheMac() {
        let e = Evaluator()
        #expect(e.value(.string("= typeof fetch + typeof require + typeof XMLHttpRequest"), data: nil) == .string("undefinedundefinedundefined"))
    }

    @MainActor @Test func oneFileCantLeaveDataForAnother() {
        let e = Evaluator(), secret = JSON.object([("k", .string("secret"))])
        _ = e.value(.string("= (globalThis.x = d, Array.prototype.y = d, Object.prototype.z = d, 1)"), data: secret)
        #expect(e.value(.string("= typeof globalThis.x + typeof [].y + typeof ({}).z"), data: nil) == .string("undefinedundefinedundefined"))
        #expect(e.value(.string("= [3, 1, 2].sort().map(n => n * 2).join()"), data: nil) == .string("2,4,6"))  // data is still usable
    }
}

@Suite struct CheckTests {
    @Test func engineFilesAreValid() throws {
        for (name, text) in try fixtures() where !name.hasPrefix("bad-") {
            #expect(Spotter.check(try JSON.parse(text)) == nil, "\(name)")
        }
    }

    @Test func badIconFileSaysWhy() throws {
        let text = try #require(fixtures().first { $0.0 == "bad-icon.json" }?.1)
        #expect(Spotter.check(try JSON.parse(text)) == #"bar.icon "nope" is not an icon (use one like "bell", or "none")"#)
    }

    @Test func messages() throws {
        func c(_ s: String) throws -> String? { Spotter.check(try JSON.parse(s)) }
        #expect(try c("[]") == "the file must hold one JSON object")
        #expect(try c(#"{"blocks":[]}"#) == #""name" must be text"#)
        #expect(try c(#"{"name":"A"}"#) == #""blocks" must be a list"#)
        #expect(try c(#"{"name":"A","blocks":[],"link":"file:///Users/me/x.command"}"#) == #""link" must start with http:// or https://"#)
        #expect(try c(#"{"name":"A","blocks":[],"link":"https://example.com"}"#) == nil)
        #expect(try c(#"{"name":"A","blocks":[{"type":"value"}]}"#) == #"every block needs an "id""#)
        #expect(try c(#"{"name":"A","blocks":[{"id":"x","type":"value"},{"id":"x","type":"log"}]}"#) == #"two blocks share the id "x""#)
        #expect(try c(#"{"name":"A","blocks":[{"id":"x","type":"gauge"}]}"#)?.hasPrefix(#""gauge" is not a block type"#) == true)
        #expect(try c(#"{"name":"A","blocks":[],"bar":{"blocks":["y"]}}"#) == #"bar.blocks names "y", which is not a block here"#)
        #expect(try c(#"{"name":"A","blocks":[],"sources":{"s":{"url":"ftp://x"}}}"#) == #"source "s" needs a url starting with http://, https:// or file://, or a "command""#)
        #expect(try c(#"{"name":"A","blocks":[],"alerts":[{"above":2}]}"#) == #"alerts[0] needs "when": the value to watch"#)
        #expect(try c(#"{"name":"A","blocks":[],"alerts":[{"when":"x","above":"2"}]}"#) == "alerts[0].above must be a number")
        #expect(try c(#"{"name":"A","blocks":[],"alerts":[{"offline":true,"for":"soon"}]}"#) == #"alerts[0].for must be a time like "2m""#)
        #expect(try c(#"{"name":"A","blocks":[],"hotkey":"t"}"#) == #"hotkey "t" needs option, or cmd with control, and one key, like "option+shift+t". Cmd or control alone would take over your apps' shortcuts (⌘C, ⌃C)"#)
        #expect(try c(#"{"name":"A","blocks":[],"look":{"accent":"blue"}}"#) == "look.accent must be a colour like #38bdf8 or #38f")
        #expect(try c(##"{"name":"A","blocks":[],"look":{"accent":"#38bdf8ff"}}"##) != nil)  // the app draws 3 or 6 digits only
    }

    @Test func hotkeys() {
        #expect(Hotkey("option+shift+t")?.label == "⌥⇧T")
        #expect(Hotkey("cmd + control + space")?.label == "⌃⌘Space")
        #expect(Hotkey("cmd+space") == nil && Hotkey("cmd+c") == nil && Hotkey("cmd+shift+v") == nil && Hotkey("ctrl+c") == nil)  // apps' own
        #expect(Hotkey("shift+t") == nil)      // shift alone isn't enough
        #expect(Hotkey("option+tt") == nil)
        #expect(Hotkey("hyper+t") == nil)
    }
}

@Suite struct AlertTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    func rule(_ s: String) -> AlertRule { AlertRule(raw: try! JSON.parse(s)) }

    @Test func aboveWaitsForItsHoldTimeAndFiresOnce() {
        let a = AlertTracker(), r = rule(#"{"when":"loss","above":2,"for":"2m","say":"Loss {value}"}"#)
        func at(_ s: Double, _ v: Double) -> Firing? { a.check(spotter: "t", name: "T", index: 0, rule: r, state: "Live", value: .number(v), hasData: true, now: t0 + s) }
        #expect(at(0, 1) == nil)
        #expect(at(10, 3) == nil)        // above, but not for 2 minutes yet
        #expect(at(129, 3.5) == nil)
        #expect(at(131, 3.25)?.say == "Loss 3.25")
        #expect(at(200, 4) == nil)       // already fired
        #expect(at(300, 1) == nil)       // back below: rearms
        #expect(at(310, 5) == nil)
        #expect(at(500, 5) == nil)       // quiet for 10 minutes after the last firing
        #expect(at(931, 5) != nil)
    }

    @Test func alreadyTrueAtStartIsSilent() {
        let a = AlertTracker(), r = rule(#"{"when":"x","above":0}"#)
        #expect(a.check(spotter: "t", name: "T", index: 0, rule: r, state: "Live", value: .number(5), hasData: true, now: t0) == nil)
        #expect(a.check(spotter: "t", name: "T", index: 0, rule: r, state: "Live", value: .number(5), hasData: true, now: t0 + 60) == nil)
    }

    @Test func changesFiresOnEachNewValue() {
        let a = AlertTracker(), r = rule(#"{"when":"best","changes":true,"tone":"good","say":"MRR {value}","digits":3}"#)
        func at(_ s: Double, _ v: JSON?) -> Firing? { a.check(spotter: "t", name: "T", index: 0, rule: r, state: "Live", value: v, hasData: true, now: t0 + s) }
        #expect(at(0, .number(0.7)) == nil)          // first sight is not a change
        #expect(at(5, .number(0.7)) == nil)
        let f = at(10, .number(0.7123))
        #expect(f?.say == "MRR 0.712")
        #expect(f?.tone == .good)
        #expect(at(15, .null) == nil)                // gone is not news
    }

    @Test func offlineRunsWithoutDataAndQuietHoursOnlyTint() {
        let a = AlertTracker(), r = rule(#"{"offline":true,"show":"banner"}"#)
        #expect(a.check(spotter: "t", name: "Train", index: 0, rule: r, state: "Live", value: nil, hasData: true, now: t0) == nil)
        let f = a.check(spotter: "t", name: "Train", index: 0, rule: r, state: "Offline", value: nil, hasData: false, now: t0 + 1, calm: true)
        #expect(f?.say == "Train is offline")
        #expect(f?.show == .quiet)
        #expect(f?.tone == .bad)
    }

    @Test func clipStyle() throws {
        let clip = { (style: String) in try JSON.parse(#"{"name":"S","blocks":[{"id":"c","type":"clip","page":"https://a.example","selector":".x","style":"# + style + "}]}") }
        #expect(Spotter.check(try clip(#"{"background":"dark","colors":"mono","corners":12,"zoom":1.2,"padding":4}"#)) == nil)
        #expect(Spotter.check(try clip(#"{"background":"blue"}"#))?.contains("background") == true)
        #expect(Spotter.check(try clip(#"{"zoom":-1}"#))?.contains("zoom") == true)
    }
}

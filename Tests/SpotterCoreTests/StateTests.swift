import Foundation
import Testing
@testable import SpotterCore

@MainActor @Suite struct StateTests {
    let eval = Evaluator()
    func sp(_ s: String) -> Spotter { Spotter(id: "t", raw: try! JSON.parse(s)) }
    func got(_ j: String, error: String? = nil) -> [String: SourceRunner.Reading] { ["a": SourceRunner.Reading(data: try! JSON.parse(j), at: Date(), error: error)] }

    @Test func stateWords() {
        let s = sp(#"{"name":"T","sources":{"a":{"url":"http://x"}},"status":{"alive":"up","age":"age_s","stale_after":"1m","word":"state"},"bar":{"alert":"= d.ask"},"blocks":[]}"#)
        #expect(s.state(fileError: "bad", readings: nil, eval: eval).text == "File error")
        #expect(s.state(fileError: nil, readings: nil, eval: eval) == SpotterState(text: "Connecting", tone: .idle, loading: true))
        #expect(s.state(fileError: nil, readings: got(#"{"up":true}"#, error: "HTTP 500"), eval: eval).text == "Offline")
        #expect(s.state(fileError: nil, readings: got(#"{"up":false}"#), eval: eval).text == "Stopped")
        #expect(s.state(fileError: nil, readings: got(#"{"up":true,"age_s":61}"#), eval: eval) == SpotterState(text: "Stale", tone: .warn))
        #expect(s.state(fileError: nil, readings: got(#"{"up":true,"age_s":5,"ask":1}"#), eval: eval).text == "Needs you")
        #expect(s.state(fileError: nil, readings: got(#"{"up":true,"state":"major_outage"}"#), eval: eval) == SpotterState(text: "Major outage", tone: .bad))

        let live = sp(#"{"name":"T","sources":{"a":{"url":"http://x"}},"blocks":[]}"#)
        #expect(live.state(fileError: nil, readings: got("{}"), eval: eval) == SpotterState(text: "Live", tone: .live))
        let local = sp(#"{"name":"T","blocks":[{"id":"f","type":"timer"}]}"#)
        #expect(local.state(fileError: nil, readings: nil, eval: eval, timerRunning: true).text == "Running")
        #expect(local.state(fileError: nil, readings: nil, eval: eval) == SpotterState(text: "", tone: .idle))
    }

    @Test func subtitles() {
        let s = sp(#"{"name":"T","sources":{"a":{"url":"https://ci.example.com/x"}},"subtitle":"= 'build #' + d.n","blocks":[]}"#)
        #expect(s.subtitle(placeholder: false, readings: got(#"{"n":42}"#), eval: eval) == "build #42")
        #expect(s.subtitle(placeholder: false, readings: nil, eval: eval) == "ci.example.com/x")
        #expect(s.subtitle(placeholder: true, readings: nil, eval: eval) == "Not loaded yet")
        #expect(sp(#"{"name":"T","blocks":[]}"#).subtitle(placeholder: false, readings: nil, eval: eval) == "Saved on this Mac")
    }

    @Test func barItems() {
        let s = sp(#"{"name":"Train","icon":"chart","sources":{"a":{"url":"http://x"}},"bar":{"blocks":["loss","done","jobs","t"],"badge":"errors"},"blocks":[{"id":"loss","type":"value","history":"losses","digits":3},{"id":"done","type":"progress","value":"step","total":"steps"},{"id":"jobs","type":"table","rows":"jobs"},{"id":"t","type":"timer"}]}"#)
        let st = SpotterState(text: "Live", tone: .live)
        let item = s.barItem(state: st, readings: got(#"{"losses":[0.5,0.25,"x"],"step":30,"steps":120,"jobs":[1,2],"errors":"3"}"#), eval: eval) { _ in .number("24:00") }
        #expect(item.icon == "chart" && item.badge == 3 && !item.dot)
        #expect(item.parts == [.number("0.250"), .sliver(0.25), .number("2"), .number("24:00")])

        // nothing in the bar but an icon "none": the name, so the item is never empty
        let bare = sp(#"{"name":"Bare","bar":{"icon":"none"},"blocks":[]}"#).barItem(state: SpotterState(text: "", tone: nil), readings: nil, eval: eval)
        #expect(bare.icon == nil && bare.parts == [.label("Bare")])
        let odd = sp(#"{"name":"Odd","icon":"nope","bar":{"blocks":["v"]},"blocks":[{"id":"v","type":"value","value":"n"}]}"#)
            .barItem(state: SpotterState(text: "Offline", tone: .bad), readings: nil, eval: eval)
        #expect(odd.icon == "dot" && odd.parts == [.number("—")] && odd.dot)
    }

    @Test func judging() {
        #expect(Value.judge([1, 3, 2]) == .warn && Value.judge([3, 1, 2]) == .good && Value.judge([1, 2, 3]) == .best)
        #expect(Value.judge([3, 2, 1], higher: false) == .best && Value.judge([2, 2]) == .best && Value.judge([3, 2, 2]) == nil && Value.judge([5]) == nil)
    }

    @Test func figures() {
        #expect(Value.figure(.number(754), fmt: "mmss") == "12:34")
        #expect(Value.figure(.number(182400), fmt: "k") == "182.4k" && Value.figure(.number(2_500_000), fmt: "k") == "2.50M")
        #expect(Value.figure(.number(1.5)) == "1.50" && Value.figure(.number(7)) == "7" && Value.figure(nil) == "—")
        #expect(Value.truthy(.number(0)) == false && Value.truthy(.string("x")) && !Value.truthy(.null))
    }
}

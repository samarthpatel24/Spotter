import Foundation
import Testing
@testable import SpotterCore

@MainActor @Suite struct LocalBlockTests {
    let b = Spotter.Block(raw: try! JSON.parse(#"{"id":"t","type":"timer","focus":"2s","break":"1s"}"#))

    func fresh() -> LocalBlocks {
        let d = UserDefaults(suiteName: "spotter-tests-\(UUID().uuidString)")!
        let l = LocalBlocks(defaults: d)
        l.block = { [b] _ in b }
        return l
    }

    @Test func timerRollsOverAndCountsLaps() {
        let l = fresh(), k = "s/t"
        #expect(l.timer(k, b).rem == 2 && !l.timer(k, b).run)
        l.toggle(k, b)
        #expect(l.running("s") && l.barPart("s", b) == .number("0:02"))
        l.tick(Date().addingTimeInterval(2.1))  // the focus lap ends: a lap counts, the break starts and keeps running
        let t = l.timer(k, b)
        #expect(t.laps == 1 && !t.focus && t.run)
        l.toggle(k, b)  // pause keeps what is left
        #expect(!l.timer(k, b).run && l.timer(k, b).rem <= 1)
        l.reset(k, b)
        #expect(l.timer(k, b).rem == 1 && !l.running("s"))
    }

    @Test func counterAndChecklist() {
        let l = fresh()
        let c = Spotter.Block(raw: try! JSON.parse(#"{"id":"c","type":"counter","goal":8}"#))
        let list = Spotter.Block(raw: try! JSON.parse(#"{"id":"l","type":"checklist","items":["a","b","c"]}"#))
        l.add("s/c", 1); l.add("s/c", 1)
        #expect(l.barPart("s", c) == .number("2/8"))
        l.add("s/c", -1); l.add("s/c", -1); l.add("s/c", -1)   // a mis-tap taken back, never below zero
        #expect(l.count("s/c") == 0)
        l.add("s/c", 1); l.add("s/c", 1)
        l.check("s/l", 1); l.check("s/l", 2); l.check("s/l", 1)
        #expect(l.barPart("s", list) == .number("1/3") && l.checks("s/l")["2"] != nil)
    }
}

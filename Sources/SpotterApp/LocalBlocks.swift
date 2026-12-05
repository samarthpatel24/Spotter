import SwiftUI
import SpotterCore

// MARK: - views

struct TimerBlock: View {
    let b: Spotter.Block, spotter: String, local: LocalBlocks, look: Look
    var body: some View {
        let k = LocalBlocks.key(spotter, b)
        let t = local.timer(k, b), len = LocalBlocks.length(b, focus: t.focus)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.focus ? b.title : "Break").font(.system(size: 12.5, weight: .medium))
                    Text("\(t.laps) of \(b["goal"]?.number.map { Value.figure(.number($0)) } ?? "—") laps today").font(.system(size: 11.5)).foregroundStyle(look.fg3)
                }
                Spacer()
                Figure(text: Value.figure(.number(t.rem), fmt: "mmss"), size: 34, color: t.run ? look.run : look.fg, look: look)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(look.surface)
                    Capsule().fill(t.run ? look.run : look.accent).frame(width: g.size.width * min(1, max(0, 1 - t.rem / len)))
                }
            }
            .frame(height: 6)
            HStack(spacing: 6) {
                Pill(t.run ? "Pause" : "Start", look: look, primary: true) { local.toggle(k, b) }
                Pill("Skip", look: look) { local.skip(k, b) }
                Pill("Reset", look: look) { local.reset(k, b) }
            }
        }
    }
}

struct CounterBlock: View {
    let b: Spotter.Block, spotter: String, local: LocalBlocks, look: Look
    var body: some View {
        let k = LocalBlocks.key(spotter, b), v = local.count(k), goal = b["goal"]?.number, step = b["step"]?.number ?? 1
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(b.title).font(.system(size: 12.5, weight: .medium))
                let sub = [goal.map { "goal \(Value.figure(.number($0)))" }, b["unit"]?.string].compactMap { $0 }.joined(separator: " ")
                if !sub.isEmpty { Text(sub).font(.system(size: 11.5)).foregroundStyle(look.fg3) }
            }
            Spacer()
            Figure(text: goal.map { "\(Value.figure(.number(v)))/\(Value.figure(.number($0)))" } ?? Value.figure(.number(v)), size: 24,
                   color: goal.map { v >= $0 } == true ? look.good : look.fg, look: look)
            Pill("−", look: look) { local.add(k, -step) }
                .disabled(v <= 0).opacity(v <= 0 ? 0.4 : 1)
                .accessibilityLabel("Take \(Value.figure(.number(step))) off \(b.title)")
            Pill("+\(Value.figure(.number(step)))", look: look) { local.add(k, step) }
                .accessibilityLabel("Add \(Value.figure(.number(step))) to \(b.title)")
        }
    }
}

struct ChecklistBlock: View {
    let b: Spotter.Block, spotter: String, local: LocalBlocks, look: Look
    var body: some View {
        let k = LocalBlocks.key(spotter, b), items = b["items"]?.array?.map { Value.text($0) } ?? [], done = local.checks(k)
        Section(title: b.title, aside: "\(done.count) of \(items.count)", look: look) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(items.indices, id: \.self) { i in
                    let at = done[String(i)]
                    Button { withAnimation(.snappy(duration: 0.2)) { local.check(k, i) } } label: {
                        HStack(spacing: 9) {
                            Image(systemName: at != nil ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 15)).foregroundStyle(at != nil ? look.good : look.fg3)
                                .contentTransition(.symbolEffect(.replace))
                            Text(items[i]).font(.system(size: 12.5)).strikethrough(at != nil, color: look.fg3).foregroundStyle(at != nil ? look.fg3 : look.fg)
                            Spacer()
                            if let at { Text(at).font(.system(size: 11)).foregroundStyle(look.fg3) }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

import Charts
import SwiftUI
import SpotterCore

/// One block of a popover, drawn the way the web engine draws it (web/demo.html, BR): value, progress, chart, table, log.
/// The other types arrive in later N4 batches and show their title until then.
struct BlockView: View {
    let block: Spotter.Block, spotter: String, data: JSON?, engine: Engine, look: Look

    var body: some View {
        switch block.type {
        case "value": ValueBlock(b: block, data: data, eval: engine.eval, look: look)
        case "progress": ProgressBlock(b: block, data: data, eval: engine.eval, look: look)
        case "chart": ChartBlock(b: block, data: data, eval: engine.eval, look: look)
        case "table": TableBlock(b: block, spotter: spotter, data: data, engine: engine, look: look)
        case "log": LogBlock(b: block, data: data, eval: engine.eval, look: look)
        case "sessions": SessionsBlock(b: block, spotter: spotter, data: data, engine: engine, look: look)
        case "timer": TimerBlock(b: block, spotter: spotter, local: engine.local, look: look)
        case "counter": CounterBlock(b: block, spotter: spotter, local: engine.local, look: look)
        case "checklist": ChecklistBlock(b: block, spotter: spotter, local: engine.local, look: look)
        case "links": LinksBlock(b: block, look: look)
        case "page": PageBlock(b: block, look: look)
        case "clip": ClipBlock(b: block, look: look, shot: engine.clip(spotter + "/" + block.id))
        default: Section(title: block.title, look: look) { EmptyView() }
        }
    }
}

/// A block's title with an optional note on the right ("12 rows", "last 6"), then its content.
struct Section<Content: View>: View {
    let title: String, aside: String, look: Look, content: Content
    init(title: String, aside: String = "", look: Look, @ViewBuilder content: () -> Content) {
        self.title = title; self.aside = aside; self.look = look; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(look.caps ? title.uppercased() : title).font(.system(size: 11.5, weight: .semibold)).tracking(look.caps ? 0.6 : 0).foregroundStyle(look.fg3)
                Spacer()
                if !aside.isEmpty { Text(aside).font(.system(size: 11)).foregroundStyle(look.fg3).monospacedDigit().lineLimit(1).truncationMode(.middle) }
            }
            content
        }
    }
}

struct Nothing: View {
    let text: String, look: Look
    var body: some View { Text(text).font(.system(size: 12)).foregroundStyle(look.fg3).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4) }
}

func numbers(_ j: JSON?) -> [Double] { j?.array?.compactMap { Value.number($0) }.filter(\.isFinite) ?? [] }

/// A figure that rolls its digits when it changes.
struct Figure: View {
    let text: String, size: CGFloat, color: Color, look: Look
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold, design: look.figures)).monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(.numericText())
            .animation(.smooth(duration: 0.35), value: text)
    }
}

// MARK: - value

struct ValueBlock: View {
    let b: Spotter.Block, data: JSON?, eval: Evaluator, look: Look
    var body: some View {
        let h = b["history"] != nil ? numbers(eval.value(b["history"], data: data)) : nil, hi = b["better"]?.string != "lower"
        let now: JSON? = b["value"] != nil ? eval.value(b["value"], data: data) : h?.last.map(JSON.number)
        let n = Value.number(now), base = Value.number(eval.value(b["baseline"], data: data))
        var tone = h.flatMap { Value.judge($0, higher: hi) }
        if let n, let a = b["warn_above"]?.number, n > a { tone = .warn }
        if let n, let w = b["warn_below"]?.number, n < w { tone = .warn }
        let fmt = b["fmt"]?.string, digits = b["digits"]?.number.map(Int.init)
        let best = h.flatMap { $0.isEmpty ? nil : hi ? $0.max() : $0.min() }
        return HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(look.caps ? b.title.uppercased() : b.title).font(.system(size: 12.5, weight: .medium))
                HStack(spacing: 4) {
                    if let best { Text("best \(Value.figure(.number(best), fmt: fmt, digits: digits))") }
                    if best != nil, n != nil, base != nil { Text("·") }
                    if let n, let base {
                        let d = n - base
                        Text("\(d >= 0 ? "+" : "−")\(Value.figure(.number(abs(d)), fmt: fmt, digits: digits))").foregroundStyle((d >= 0) == hi ? look.good : look.warn)
                        Text("vs base")
                    }
                }
                .font(.system(size: 11.5)).foregroundStyle(look.fg3)
            }
            Spacer(minLength: 8)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Figure(text: Value.figure(now, fmt: fmt, digits: digits), size: 28, color: now == nil ? look.fg3 : tone.map(look.tone) ?? look.fg, look: look)
                if let u = b["unit"]?.string { Text(u).font(.system(size: 13, weight: .medium)).foregroundStyle(look.fg3) }
            }
        }
    }
}

// MARK: - progress

struct ProgressBlock: View {
    let b: Spotter.Block, data: JSON?, eval: Evaluator, look: Look
    var body: some View {
        let v = Value.number(eval.value(b["value"], data: data)), t = Value.number(eval.value(b["total"], data: data)) ?? 0
        let eta = Value.number(eval.value(b["eta_min"], data: data)), ticks = numbers(eval.value(b["ticks"], data: data)).filter { $0 > 0 && $0 < t }
        Section(title: b.title, aside: v.map { "\(Value.figure(.number($0))) / \(Int(t))" } ?? "", look: look) {
            if let v, t > 0 {
                let pc = min(1, max(0, v / t))
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(look.surface)
                            Capsule().fill(look.accent).frame(width: g.size.width * pc).animation(.smooth(duration: 0.5), value: pc)
                            ForEach(ticks, id: \.self) { x in Rectangle().fill(look.fg3.opacity(0.6)).frame(width: 1).offset(x: g.size.width * x / t) }
                        }
                    }
                    .frame(height: 6)
                    HStack(spacing: 12) {
                        Text(String(format: "%.1f%%", pc * 100)).fontWeight(.semibold).foregroundStyle(look.fg)
                        if let eta {
                            Text("ETA \(Text(Date().addingTimeInterval(eta * 60), format: .dateTime.hour().minute()).fontWeight(.semibold).foregroundColor(look.fg))")
                            Text("\(Text("\(Int(eta.rounded()))").fontWeight(.semibold).foregroundColor(look.fg)) min left")
                        }
                    }
                    .font(.system(size: 11.5)).foregroundStyle(look.fg3).monospacedDigit()
                }
            } else { Nothing(text: "No value yet", look: look) }
        }
    }
}

// MARK: - chart

struct ChartBlock: View {
    let b: Spotter.Block, data: JSON?, eval: Evaluator, look: Look
    struct Point: Identifiable { let id: Int, x: Double, y: Double }
    var body: some View {
        let ys = eval.value(b["y"], data: data)?.array?.map { Value.number($0) } ?? []
        let xs = b["x"] != nil ? eval.value(b["x"], data: data)?.array?.map { Value.number($0) } ?? [] : ys.indices.map { Double($0) }
        let pts = ys.indices.compactMap { i -> Point? in
            guard i < xs.count, let x = xs[i], let y = ys[i], x.isFinite, y.isFinite else { return nil }
            return Point(id: i, x: x, y: y)
        }
        let marks = pts.count > 1 ? numbers(eval.value(b["markers"], data: data)).filter { $0 > pts[0].x && $0 <= pts.last!.x } : []
        let fmt = b["fmt"]?.string, digits = b["digits"]?.number.map(Int.init) ?? 2
        Section(title: b.title, aside: pts.count > 1 ? "\(pts.count) points" : "", look: look) {
            if pts.count > 1 {
                let lo = pts.map(\.y).min()!, hi = pts.map(\.y).max()!, pad = max((hi - lo) * 0.12, 1e-9)
                Chart {
                    ForEach(pts) { p in
                        AreaMark(x: .value("x", p.x), yStart: .value("y", lo - pad), yEnd: .value("y", p.y))
                            .foregroundStyle(LinearGradient(colors: [look.accent.opacity(0.22), look.accent.opacity(0)], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("x", p.x), y: .value("y", p.y))
                            .foregroundStyle(look.accent).lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                    }
                    ForEach(marks, id: \.self) { m in RuleMark(x: .value("marker", m)).foregroundStyle(look.fg3.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3])) }
                    if let last = pts.last { PointMark(x: .value("x", last.x), y: .value("y", last.y)).foregroundStyle(look.accent).symbolSize(28) }
                }
                .chartXScale(domain: pts[0].x...pts.last!.x)
                .chartYScale(domain: (lo - pad)...(hi + pad))
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: [lo, hi]) { v in
                        AxisValueLabel { Text(Value.figure(v.as(Double.self).map(JSON.number), fmt: fmt, digits: digits)).font(.system(size: 10)).foregroundStyle(look.fg3) }
                    }
                }
                .frame(height: 84)
            } else { Nothing(text: "Needs two or more points", look: look) }
        }
    }
}

// MARK: - table

struct TableBlock: View {
    let b: Spotter.Block, spotter: String, data: JSON?, engine: Engine, look: Look
    var body: some View {
        let eval = engine.eval, rows = eval.value(b["rows"], data: data)?.array ?? [], cols = b["columns"]?.array ?? []
        let failed = (b["actions"]?.array ?? []).contains { $0["run"] != nil || $0["stop"] != nil } ? engine.actionError[spotter] : nil
        Section(title: b.title, aside: rows.count > 6 ? "\(rows.count) rows" : "", look: look) {
            if rows.isEmpty { Nothing(text: "No rows", look: look) } else {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 0) {
                    GridRow {
                        ForEach(cols.indices, id: \.self) { i in
                            Text(cols[i]["label"]?.string ?? "").font(.system(size: 11)).foregroundStyle(look.fg3)
                                .gridColumnAlignment(cols[i]["align"]?.string == "right" ? .trailing : .leading)
                        }
                    }
                    .padding(.bottom, 4)
                    ForEach(rows.indices, id: \.self) { ri in
                        let r = rows[ri]
                        Divider().overlay(look.line)
                        GridRow {
                            ForEach(cols.indices, id: \.self) { ci in Cell(col: cols[ci], row: r, data: data, eval: eval, look: look) }
                        }
                        .padding(.vertical, 6)
                        let acts = (b["actions"]?.array ?? []).filter { a in a["when"] == nil || Value.truthy(eval.value(a["when"], data: data, row: r)) }
                        if !acts.isEmpty {
                            // Allow and Deny name the request as the hook recorded it, whatever the row's columns say
                            let real = r["rid"]?.string.flatMap { Agents.waiting(rid: $0) }
                            HStack(spacing: 6) {
                                if let real {
                                    Text([real["ask"]?.string, real["cmd"]?.string].compactMap { $0 }.joined(separator: ": "))
                                        .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(look.fg2).lineLimit(2).truncationMode(.middle)
                                }
                                Spacer()
                                ForEach(acts.indices, id: \.self) { ai in
                                    let a = acts[ai], call = a["call"]?.string ?? "", rid = r["rid"]?.string
                                    if let rid, real != nil, call == "allow" || call == "deny" {
                                        Pill(call == "allow" ? "Allow" : "Deny", look: look, primary: a["primary"]?.bool == true) { engine.answer(rid: rid, allow: call == "allow", spotter: nil) }
                                    } else if let argv = Spotter.argv(a["run"]) {
                                        Pill(a["label"]?.string ?? "Run", look: look, primary: a["primary"]?.bool == true) { engine.act(argv, spotter: spotter) }
                                    } else if let u = webURL(eval.value(a["open"], data: data, row: r)?.string) {
                                        Pill(a["label"]?.string ?? "Open", look: look, primary: a["primary"]?.bool == true) { NSWorkspace.shared.open(u) }
                                    } else if let pid = eval.value(a["stop"], data: data, row: r)?.number, let port = r["port"]?.number {
                                        Pill(a["label"]?.string ?? "Stop", look: look, primary: a["primary"]?.bool == true) { engine.stop(pid: Int(pid), port: Int(port), row: r, spotter: spotter) }
                                    }
                                }
                            }
                            .gridCellColumns(max(1, cols.count))
                            .padding(.bottom, 6)
                        }
                    }
                }
            }
            if let failed { Text(failed).font(.system(size: 11)).foregroundStyle(look.bad).fixedSize(horizontal: false, vertical: true) }
        }
    }

    struct Cell: View {
        let col: JSON, row: JSON, data: JSON?, eval: Evaluator, look: Look
        var body: some View {
            let v = eval.value(col["value"], data: data, row: row), fmt = col["fmt"]?.string, digits = col["digits"]?.number.map(Int.init)
            let tone = col["cls"] != nil ? Value.tone[Value.text(eval.value(col["cls"], data: data, row: row))] : nil
            let text = Value.figure(v, fmt: fmt == "badge" ? nil : fmt, digits: digits)
            Group {
                if fmt == "badge" {
                    let t = Value.tone[Value.text(v)]
                    Text(Value.text(v).replacingOccurrences(of: "_", with: " "))
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(look.tone(t))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(look.tone(t).opacity(0.14), in: Capsule())
                } else if col["fig"]?.bool == true {
                    Figure(text: text, size: 17, color: tone.map(look.tone) ?? look.fg, look: look)
                } else {
                    VStack(alignment: col["align"]?.string == "right" ? .trailing : .leading, spacing: 1) {
                        Text(text).foregroundStyle(tone.map(look.tone) ?? look.fg).monospacedDigit()
                        if col["sub"] != nil { Text(Value.text(eval.value(col["sub"], data: data, row: row))).font(.system(size: 11)).foregroundStyle(look.fg3) }
                    }
                    .font(.system(size: 12.5))
                }
            }
            .lineLimit(1)
        }
    }
}

// MARK: - log

struct LogBlock: View {
    let b: Spotter.Block, data: JSON?, eval: Evaluator, look: Look
    var body: some View {
        let items = eval.value(b["value"], data: data)?.array, last = b["last"]?.number.map(Int.init) ?? 6
        Section(title: b.title, aside: items.map { "last \(min($0.count, last))" } ?? "", look: look) {
            if let items {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(items.suffix(last).reversed().enumerated()), id: \.offset) { _, x in
                        let text = x.string ?? Value.text(x["text"]), tone = toneOf(x, text)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            if let t = x["t"] { Text(Value.text(t)).foregroundStyle(look.fg3).monospacedDigit() }
                            Text(text).foregroundStyle(tone.map(look.tone) ?? look.fg).lineLimit(2)
                        }
                        .font(.system(size: 12))
                    }
                }
            } else { Nothing(text: "No lines yet", look: look) }
        }
    }

    /// The line's own `cls`, else the first of `colors` whose pattern matches (case-insensitive).
    func toneOf(_ x: JSON, _ text: String) -> Tone? {
        if let c = x["cls"]?.string { return Value.tone[c] }
        for (re, c) in b["colors"]?.object ?? [] where text.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil { return c.string.flatMap { Value.tone[$0] } }
        return nil
    }
}

// MARK: - sessions

/// Coding agent sessions in three groups: Needs you (Deny and Allow where the agent's hook is waiting), Working, Recent.
/// Reads `spotter hook` session files (`asked`, `started`, `ended` as times) and the older plugin rows (`waiting_s`…).
struct SessionsBlock: View {
    let b: Spotter.Block, spotter: String, data: JSON?, engine: Engine, look: Look
    var body: some View {
        let rows = (b["rows"] != nil ? engine.eval.value(b["rows"], data: data) : data?.array != nil ? data : engine.eval.value(.string("sessions"), data: data))?.array
        let need = rows?.filter { $0["status"]?.string == "needs_you" } ?? [], work = rows?.filter { $0["status"]?.string == "working" } ?? []
        let rest = (rows ?? []).filter { !["needs_you", "working"].contains($0["status"]?.string ?? "") }
            .sorted { ($0["last"]?.number ?? 0) > ($1["last"]?.number ?? 0) }.prefix(4)
        TimelineView(.periodic(from: .now, by: 1)) { t in
            VStack(alignment: .leading, spacing: 14) {
                if rows == nil { Nothing(text: "No sessions yet", look: look) }
                else if rows!.isEmpty { Nothing(text: "No sessions right now. Start your coding agent and it shows up here.", look: look) }
                if !need.isEmpty {
                    Section(title: "Needs you", aside: "\(need.count)", look: look) {
                        ForEach(need.indices, id: \.self) { i in Need(row: need[i], now: t.date, spotter: spotter, engine: engine, look: look) }
                    }
                }
                if !work.isEmpty {
                    Section(title: "Working", aside: "\(work.count)", look: look) {
                        ForEach(work.indices, id: \.self) { i in Line(r: work[i], now: t.date, look: look) }
                    }
                }
                if !rest.isEmpty {
                    Section(title: "Recent", look: look) {
                        ForEach(Array(rest.enumerated()), id: \.offset) { _, r in Line(r: r, now: t.date, look: look) }
                    }
                }
            }
        }
    }

    /// Seconds since a time field, or a ready count of seconds.
    static func since(_ r: JSON, _ at: String, _ secs: String, _ now: Date) -> Double? {
        if let s = r[secs]?.number { return s }
        return r[at]?.number.map { now.timeIntervalSince1970 - $0 }
    }

    static func span(_ s: Double?) -> String {
        guard let s, s.isFinite else { return "" }
        return s < 60 ? "\(max(0, Int(s))) s" : s < 3600 ? "\(Int(s / 60)) min" : "\(Int(s / 3600)) h"
    }


    static func who(_ r: JSON) -> String {
        [r["project"]?.string, r["agent"]?.string.map { Agents.names[$0] ?? $0 }].compactMap { $0 }.joined(separator: " · ")
    }

    struct Need: View {
        let row: JSON, now: Date, spotter: String, engine: Engine, look: Look
        var body: some View {
            // with a request id, everything shown comes from the hook's own record (see Agents.waiting)
            let rid = row["rid"]?.string, real = rid.flatMap { Agents.waiting(rid: $0) }, r = real ?? row
            let waiting = SessionsBlock.since(r, "asked", "waiting_s", now)
            let open = real != nil && (r["answer_by"]?.number.map { $0 > now.timeIntervalSince1970 } ?? true)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(SessionsBlock.who(r)).font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    Text("waiting \(SessionsBlock.span(waiting))").font(.system(size: 11)).foregroundStyle(look.warn).monospacedDigit()
                }
                if let ask = r["ask"]?.string { Text(ask).font(.system(size: 12)).foregroundStyle(look.fg2) }
                if let cmd = r["cmd"]?.string, !cmd.isEmpty {
                    Text(cmd).font(.system(size: 11.5, design: .monospaced)).lineLimit(3).truncationMode(.middle)
                        .padding(.horizontal, 8).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
                        .background(look.surface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                HStack(spacing: 6) {
                    Spacer()
                    if let rid, open {
                        Pill("Deny", look: look) { engine.answer(rid: rid, allow: false, spotter: spotter) }
                        Pill("Allow", look: look, primary: true) { engine.answer(rid: rid, allow: true, spotter: spotter) }
                    } else {
                        Text("Answer in the terminal").font(.system(size: 11.5)).foregroundStyle(look.fg3)
                    }
                }
            }
            .padding(10)
            .background(look.warn.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    struct Line: View {
        let r: JSON, now: Date, look: Look
        var body: some View {
            let st = r["status"]?.string ?? "", working = st == "working"
            let time = working ? SessionsBlock.since(r, "started", "elapsed_s", now) : SessionsBlock.since(r, "ended", "ended_s", now) ?? SessionsBlock.since(r, "last", "", now)
            let files = r["files"]?.array?.count ?? 0
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(look.tone(Value.tone[st])).frame(width: 6, height: 6).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                VStack(alignment: .leading, spacing: 1) {
                    Text(SessionsBlock.who(r)).font(.system(size: 12.5, weight: .medium))
                    Text(r["action"]?.string ?? Value.human(st)).font(.system(size: 11.5)).foregroundStyle(look.fg3).lineLimit(1)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(working ? SessionsBlock.span(time) : time.map { SessionsBlock.span($0) + " ago" } ?? "").font(.system(size: 11)).foregroundStyle(look.fg3).monospacedDigit()
                    if files > 0 { Text("\(files) file\(files == 1 ? "" : "s")").font(.system(size: 11)).foregroundStyle(look.fg3) }
                }
            }
        }
    }
}

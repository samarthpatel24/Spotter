import AppKit
import SwiftUI
import SpotterCore

/// One step into a spotter file: a key or a list position.
enum Step: Hashable { case key(String), at(Int) }

extension JSON {
    func get(_ p: [Step]) -> JSON? {
        p.reduce(Optional(self)) { j, s in
            switch s { case let .key(k): j?[k]; case let .at(i): j?[i] }
        }
    }

    /// Sets (or with nil removes) the value at a path, making objects on the way.
    mutating func put(_ v: JSON?, at p: ArraySlice<Step>) {
        guard let first = p.first else { self = v ?? .null; return }
        switch first {
        case let .key(k):
            if object == nil { self = .object([]) }
            if p.count == 1 { set(k, v); return }
            var child = self[k] ?? .object([])
            child.put(v, at: p.dropFirst())
            set(k, child)
        case let .at(i):
            guard case var .array(a) = self, a.indices.contains(i) else { return }
            if p.count == 1 { if let v { a[i] = v } else { a.remove(at: i) } } else { a[i].put(v, at: p.dropFirst()) }
            self = .array(a)
        }
    }
}

/// A spotter's form and file. The form saves each change that makes a valid file (a half-typed one waits, with its
/// problem shown); the file saves on ⌘S, and never over a newer version on disk.
@MainActor @Observable final class EditorModel {
    enum Tab: String, CaseIterable { case form = "Edit", file = "File" }
    let id: String, engine: Engine
    var tab = Tab.form
    var draft: JSON
    var problem: String?
    var text: String
    var textProblem: String?
    var textDirty = false
    /// The clip block being picked on its page, if any.
    var picking: PagePicker?
    var pickingAt = 0
    @ObservationIgnored private var saved: JSON
    @ObservationIgnored private var textBase: String

    var url: URL { engine.store.dir.appending(path: id + ".json") }

    init(id: String, engine: Engine) {
        self.id = id
        self.engine = engine
        let raw = engine.store.spotter(id)?.raw ?? .object([])
        draft = raw
        saved = raw
        let disk = (try? String(contentsOf: engine.store.dir.appending(path: id + ".json"), encoding: .utf8)) ?? raw.pretty()
        text = disk
        textBase = disk
    }

    /// The file changed on disk (an agent, another editor, the File tab): take it, unless the form is mid-edit.
    func external(_ raw: JSON) {
        guard raw != saved else { return }
        if draft == saved || problem == nil { draft = raw }
        saved = raw
        if !textDirty, let disk = try? String(contentsOf: url, encoding: .utf8) { text = disk; textBase = disk }
    }

    func change(_ f: (inout JSON) -> Void) {
        f(&draft)
        if let p = Spotter.check(draft) { problem = p; return }
        do {
            try engine.store.save(Spotter(id: id, raw: draft))
            saved = draft
            problem = nil
            if !textDirty, let disk = try? String(contentsOf: url, encoding: .utf8) { text = disk; textBase = disk }
        } catch { problem = error.message }
    }

    @ObservationIgnored private var soon: Task<Void, Never>?
    /// For a control that changes continuously (the colour well): the form follows at once, the file is saved once
    /// it settles, not on every step of a drag.
    func changeSoon(_ f: (inout JSON) -> Void) {
        f(&draft)
        soon?.cancel()
        soon = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.change { _ in }  // saves the draft as it is now
        }
    }

    func string(_ p: [Step], removeEmpty: Bool = false) -> Binding<String> {
        Binding(get: { [self] in draft.get(p).map { $0.string ?? Value.text($0) } ?? "" },
                set: { [self] v in change { $0.put(removeEmpty && v.isEmpty ? nil : .string(v), at: p[...]) } })
    }

    func number(_ p: [Step], default d: Double) -> Binding<Double> {
        Binding(get: { [self] in draft.get(p)?.number ?? d },
                set: { [self] v in change { $0.put(abs(v - d) < 0.001 ? nil : .number((v * 100).rounded() / 100), at: p[...]) } })
    }

    func editText(_ t: String) {
        text = t
        textDirty = t != textBase
        do { textProblem = Spotter.check(try JSON.parse(t)) } catch { textProblem = "Not valid JSON: \(error.message)" }
    }

    func saveText() {
        guard textProblem == nil, let j = try? JSON.parse(text) else { return }
        do {
            try engine.store.save(Spotter(id: id, raw: j), expecting: textBase)
            textBase = (try? String(contentsOf: url, encoding: .utf8)) ?? text
            text = textBase
            textDirty = false
            saved = j
            draft = j
            problem = nil
        } catch { textProblem = error.message }
    }

    func revertText() {
        text = (try? String(contentsOf: url, encoding: .utf8)) ?? text
        textBase = text
        textDirty = false
        textProblem = nil
    }
}

struct EditorView: View {
    @Bindable var model: EditorModel
    let removed: () -> Void

    var body: some View {
        let engine = model.engine
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Picker("", selection: $model.tab) { ForEach(EditorModel.Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                    Spacer()
                    Menu {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.url]) }
                        Button("Open in Editor") { NSWorkspace.shared.open(model.url) }
                        Divider()
                        Button("Remove…", role: .destructive) { remove() }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel("More")
                    .menuStyle(.borderlessButton).fixedSize()
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 6)
                switch model.tab {
                case .form: SpotterForm(model: model)
                case .file: FileEditor(model: model)
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity)
            Divider()
            ScrollView {
                PopoverView(engine: engine, id: model.id) { _ in }
                    .padding(20)
            }
            .frame(width: 368)
            .background(.quaternary.opacity(0.35))
        }
        .navigationTitle(engine.store.spotter(model.id)?.name ?? model.id)
        .onChange(of: engine.store.spotter(model.id)?.raw) { _, raw in if let raw { model.external(raw) } }
    }

    func remove() {
        let a = NSAlert()
        a.messageText = "Remove “\(model.engine.store.spotter(model.id)?.name ?? model.id)”?"
        a.informativeText = "It leaves the menu bar. Its file moves to .trash in the spotters folder, so you can bring it back."
        a.addButton(withTitle: "Remove")
        a.addButton(withTitle: "Cancel")
        a.buttons[0].hasDestructiveAction = true
        guard a.runModal() == .alertFirstButtonReturn else { return }
        do { try model.engine.store.remove(model.id); removed() } catch { NSAlert(error: NSError(domain: "Spotter", code: 1, userInfo: [NSLocalizedDescriptionKey: error.message])).runModal() }
    }
}

// MARK: - the form

struct SpotterForm: View {
    @Bindable var model: EditorModel
    static let everies = ["2s", "5s", "10s", "30s", "1m", "5m", "15m", "1h"]
    static let conditions = ["above", "below", "is", "changes", "offline", "needs_you"]
    static let addable = ["value", "progress", "chart", "table", "log", "timer", "counter", "checklist", "links", "page", "clip"]
    static func label(_ t: String) -> String { t == "clip" ? "Snip" : Value.human(t) }
    /// What a new block starts with when it can't be valid empty.
    static let starts: [String: [(String, JSON)]] = ["page": [("url", .string("https://example.com"))], "clip": [("page", .string("https://example.com")), ("selector", .string("body"))]]

    var body: some View {
        let d = model.draft, blocks = d["blocks"]?.array ?? [], alerts = d["alerts"]?.array ?? []
        Form {
            if let p = model.problem {
                Label(p, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .help("Not saved until this is fixed. The bar keeps the last good version.")
            }
            // first: an agent often writes the rest, and the look is what you choose yourself
            SwiftUI.Section("Look") {
                LookGallery(model: model)
                AccentRow(model: model)
                Picker("Figures", selection: model.string([.key("look"), .key("figures")], removeEmpty: true)) {
                    Text("Default").tag(""); Text("Flap").tag("flap"); Text("Plain").tag("plain")
                }
            }
            SwiftUI.Section("Spotter") {
                Toggle("In the menu bar", isOn: Binding(get: { d["off"]?.bool != true }, set: { on in model.change { $0.put(on ? nil : .bool(true), at: [.key("off")][...]) } }))
                    .help("Off keeps the file, but takes it out of the bar and stops its sources and alerts until you turn it back on")
                TextField("Name", text: model.string([.key("name")]))
                Picker("Icon", selection: model.string([.key("icon")])) {
                    ForEach(Spotter.iconNames.sorted(), id: \.self) { n in Label(n, systemImage: symbol(n)).tag(n) }
                }
                TextField("Open button link", text: model.string([.key("link")], removeEmpty: true), prompt: Text("https://…"))
                TextField("Shortcut", text: model.string([.key("hotkey")], removeEmpty: true), prompt: Text("option+shift+a"))
            }
            SwiftUI.Section("Data") {
                let sources = d["sources"]?.object ?? []
                if sources.isEmpty { Text("Kept on this Mac: no source.").foregroundStyle(.secondary) }
                ForEach(sources.map(\.0), id: \.self) { k in
                    let s = d["sources"]?[k]
                    if let c = s?["command"] {
                        LabeledContent(k) { Text(c.string ?? c.array?.compactMap(\.string).joined(separator: " ") ?? "").font(.system(.body, design: .monospaced)).lineLimit(1) }
                        Text("A command: change it in File. Spotter asks before it runs a new one.").font(.caption).foregroundStyle(.secondary)
                    } else {
                        TextField(k, text: model.string([.key("sources"), .key(k), .key("url")]))
                    }
                    let every = s?["every"]?.string ?? ""
                    Picker("Check every", selection: model.string([.key("sources"), .key(k), .key("every")], removeEmpty: true)) {
                        Text("Default").tag("")
                        ForEach(Self.everies + (Self.everies.contains(every) || every.isEmpty ? [] : [every]), id: \.self) { Text($0).tag($0) }
                    }
                    if let h = s?["headers"]?.object, !h.isEmpty { LabeledContent("Headers", value: h.map(\.0).joined(separator: ", ") + " (in File)") }
                }
            }
            SwiftUI.Section("Blocks") {
                ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                    let bid = b["id"]?.string ?? "", type = b["type"]?.string ?? ""
                    HStack {
                        TextField(type, text: model.string([.key("blocks"), .at(i), .key("title")]), prompt: Text(bid))
                        if Spotter.barTypes.contains(type) {
                            Toggle("In bar", isOn: Binding(get: { (d["bar"]?["blocks"]?.array ?? []).contains(.string(bid)) }, set: { on in
                                model.change { j in
                                    var ids = (j["bar"]?["blocks"]?.array ?? []).filter { $0 != .string(bid) }
                                    if on { ids.append(.string(bid)) }
                                    j.put(ids.isEmpty ? nil : .array(ids), at: [.key("bar"), .key("blocks")][...])
                                }
                            })).toggleStyle(.checkbox)
                        }
                        Button { model.change { j in
                            j.put(.array((j["bar"]?["blocks"]?.array ?? []).filter { $0 != .string(bid) }), at: [.key("bar"), .key("blocks")][...])
                            j.put(nil, at: [.key("blocks"), .at(i)][...])
                        } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).help("Remove this block").accessibilityLabel("Remove this block")
                    }
                    if type == "page" { TextField("Page address", text: model.string([.key("blocks"), .at(i), .key("url")]), prompt: Text("https://…")) }
                    if type == "clip" { ClipRows(model: model, i: i, b: b) }
                }
                Menu("Add Block") {
                    ForEach(Self.addable, id: \.self) { t in
                        Button(Self.label(t)) { model.change { j in
                            let taken = Set((j["blocks"]?.array ?? []).compactMap { $0["id"]?.string })
                            var n = 1, bid = t
                            while taken.contains(bid) { n += 1; bid = "\(t)-\(n)" }
                            var list = j["blocks"]?.array ?? []
                            list.append(.object([("id", .string(bid)), ("type", .string(t)), ("title", .string(Self.label(t)))] + (Self.starts[t] ?? [])))
                            j.set("blocks", .array(list))
                        } }
                    }
                }
                Text("What each block reads (its value, rows or columns) is set in File.").font(.caption).foregroundStyle(.secondary)
            }
            SwiftUI.Section("Alerts") {
                ForEach(Array(alerts.enumerated()), id: \.offset) { i, r in AlertRow(model: model, i: i, rule: r) }
                Button("Add Alert") { model.change { j in j.set("alerts", .array((j["alerts"]?.array ?? []) + [.object([("offline", .bool(true)), ("for", .string("1m"))])])) } }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: Binding(get: { model.picking != nil }, set: { if !$0 { model.picking = nil } })) {
            if let p = model.picking {
                PagePickerView(picker: p, use: { sel in
                    let i = model.pickingAt
                    model.change { $0.put(.string(sel), at: [.key("blocks"), .at(i), .key("selector")][...]) }
                    model.picking = nil
                }, cancel: { model.picking = nil })
            }
        }
    }
}

/// A snip: its page, the part (picked by clicking it on the page), and how it looks.
struct ClipRows: View {
    let model: EditorModel, i: Int, b: JSON
    var body: some View {
        let at: [Step] = [.key("blocks"), .at(i)], style = at + [.key("style")]
        TextField("Page address", text: model.string(at + [.key("page")]), prompt: Text("https://…"))
        HStack {
            TextField("Part of the page", text: model.string(at + [.key("selector")]), prompt: Text("#status"))
            Button("Pick on Page…") {
                guard let u = webURL(b["page"]?.string) else { return }
                model.pickingAt = i
                model.picking = PagePicker(page: u, width: b["width"]?.number ?? 1280, selector: b["selector"]?.string ?? "")
            }
            .disabled(webURL(b["page"]?.string) == nil)
        }
        Picker("Background", selection: model.string(style + [.key("background")], removeEmpty: true)) {
            Text("Page").tag(""); Text("None").tag("none"); Text("Dark").tag("dark")
        }.pickerStyle(.segmented)
        Picker("Colours", selection: model.string(style + [.key("colors")], removeEmpty: true)) {
            Text("Original").tag(""); Text("Mono").tag("mono"); Text("Accent").tag("accent"); Text("Invert").tag("invert")
        }.pickerStyle(.segmented)
        Slider(value: model.number(style + [.key("corners")], default: 8), in: 0...24, step: 1) { Text("Corners") }
        Slider(value: model.number(style + [.key("zoom")], default: 1), in: 0.5...2, step: 0.05) { Text("Zoom") }
        Slider(value: model.number(style + [.key("padding")], default: 0), in: 0...24, step: 1) { Text("Padding") }
    }
}

struct AlertRow: View {
    let model: EditorModel, i: Int, rule: JSON

    var cond: String { SpotterForm.conditions.first { rule[$0] != nil } ?? "above" }

    var body: some View {
        let p: [Step] = [.key("alerts"), .at(i)]
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker("When", selection: Binding(get: { cond }, set: { new in
                    model.change { j in
                        var r = j.get(p) ?? .object([])
                        for c in SpotterForm.conditions { r.set(c, nil) }
                        r.set(new, new == "above" || new == "below" ? .number(0) : new == "is" ? .string("") : .bool(true))
                        if new == "offline" || new == "needs_you" { r.set("when", nil) } else if r["when"] == nil { r.set("when", .string("")) }
                        j.put(r, at: p[...])
                    }
                })) {
                    Text("A value goes above").tag("above"); Text("A value goes below").tag("below"); Text("A value becomes").tag("is")
                    Text("A value changes").tag("changes"); Text("It goes offline").tag("offline"); Text("It needs you").tag("needs_you")
                }
                Spacer()
                Button { model.change { $0.put(nil, at: p[...]) } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).help("Remove this alert").accessibilityLabel("Remove this alert")
            }
            HStack {
                if cond != "offline", cond != "needs_you" {
                    TextField("Value", text: model.string(p + [.key("when")]), prompt: Text("latency_ms")).frame(minWidth: 120)
                }
                if ["above", "below", "is"].contains(cond) {
                    TextField(cond, text: Binding(get: { rule[cond].map { $0.string ?? Value.text($0) } ?? "" }, set: { v in
                        model.change { $0.put(cond == "is" ? (Double(v).map(JSON.number) ?? .string(v)) : .number(Double(v) ?? 0), at: (p + [.key(cond)])[...]) }
                    })).frame(width: 80)
                }
                TextField("for", text: model.string(p + [.key("for")], removeEmpty: true), prompt: Text("for 2m")).frame(width: 70)
                TextField("say", text: model.string(p + [.key("say")], removeEmpty: true), prompt: Text("say…"))
                Toggle("Banner", isOn: Binding(get: { rule["show"]?.string == "banner" }, set: { on in model.change { $0.put(on ? .string("banner") : nil, at: (p + [.key("show")])[...]) } }))
                    .toggleStyle(.checkbox)
            }
            .labelsHidden()
        }
    }
}

// MARK: - the file

struct FileEditor: View {
    @Bindable var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: Binding(get: { model.text }, set: { model.editText($0) }))
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
            HStack {
                if let p = model.textProblem { Label(p, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).lineLimit(2) }
                else if model.textDirty { Label("Checked: ok. Not saved yet.", systemImage: "checkmark.circle").foregroundStyle(.secondary) }
                else { Label("Saved. The bar shows this file.", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary) }
                Spacer()
                Button("Revert", action: model.revertText).disabled(!model.textDirty)
                Button("Save", action: model.saveText).keyboardShortcut("s").disabled(!model.textDirty || model.textProblem != nil)
            }
            .font(.callout)
        }
        .padding(.horizontal, 20).padding(.bottom, 16)
    }
}

/// Every look, drawn as this spotter's own popover (its first blocks), to compare side by side. A click keeps one.
struct LookGallery: View {
    let model: EditorModel
    var body: some View {
        let cur = model.draft["look"]?["theme"]?.string ?? "system"
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 102), spacing: 10)], spacing: 12) {
            ForEach(Spotter.looks, id: \.self) { k in
                Button {
                    model.change { $0.put(k == "system" ? nil : .string(k), at: [Step.key("look"), .key("theme")][...]) }
                } label: {
                    VStack(spacing: 6) {
                        PopoverView(engine: model.engine, id: model.id, scrolls: false, theme: k, firstBlocks: 2) { _ in }
                            .scaleEffect(0.32, anchor: .topLeading)
                            .frame(width: 102, height: 78, alignment: .topLeading)
                            .clipped()
                            .allowsHitTesting(false)
                            .padding(6)
                            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(k == cur ? Color.accentColor : .clear, lineWidth: 2.5))
                        Text(Look.names[k] ?? k).font(.caption).fontWeight(k == cur ? .semibold : .regular)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Look.names[k] ?? k)
                .accessibilityAddTraits(k == cur ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// The look's own accent, the Mac's eight, or any colour from the colour well.
struct AccentRow: View {
    let model: EditorModel
    var body: some View {
        let theme = model.draft["look"]?["theme"]?.string, own = Look.named(theme).accent
        let cur = model.draft["look"]?["accent"]?.string?.lowercased()
        LabeledContent("Accent") {
            HStack(spacing: 7) {
                dot(own, on: cur == nil, help: "\(Look.names[theme ?? "system"] ?? "The look")’s own") { set(nil) }
                Divider().frame(height: 14)
                ForEach(Look.macAccents, id: \.0) { name, hex in
                    dot(Color(css: hex) ?? .gray, on: cur == hex, help: name) { set(hex) }
                }
                ColorPicker("Any colour", selection: Binding(get: { cur.flatMap { Color(css: $0) } ?? own }, set: { c in
                    model.changeSoon { $0.put(.string(c.css), at: [Step.key("look"), .key("accent")][...]) }
                }), supportsOpacity: false)
                    .labelsHidden()
                    .help("Any colour")
            }
        }
    }

    private func set(_ hex: String?) { model.change { $0.put(hex.map(JSON.string), at: [Step.key("look"), .key("accent")][...]) } }

    private func dot(_ c: Color, on: Bool, help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(c)
                .overlay(Circle().strokeBorder(.primary.opacity(0.2), lineWidth: 0.5))
                .frame(width: 18, height: 18)
                .padding(2.5)
                .overlay(Circle().strokeBorder(on ? Color.primary : .clear, lineWidth: 1.5))
                .contentShape(Circle().inset(by: -3))  // a larger target, still clear of its neighbours
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

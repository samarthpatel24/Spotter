import AppKit
import SwiftUI
import SpotterCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// New spotter, two ways: paste a URL (or a file, or a command) and pick from the fields it returns; or describe what to
/// watch and let the on-device model draft it. Either way Spotter checks the file and shows it live before you add it.
@MainActor @Observable final class NewSpotterModel {
    enum Mode: String, CaseIterable { case paste = "From a URL", describe = "Describe It" }
    let engine: Engine
    var mode = Mode.paste
    var input = ""
    var said = ""
    var name = ""
    var icon = "chart"
    var busy = false
    var problem: String?
    var note: String?
    var sample: JSON?
    var fields: [Draft.Field] = []
    /// Described: the model's draft, checked. Pasted: made from the ticked fields.
    var described: JSON?
    /// The address is a web page, not JSON: the spotter snips one part of it.
    var page = false
    var selector = ""
    var picking: PagePicker?
    @ObservationIgnored private let outline = PageOutline()

    init(engine: Engine) {
        self.engine = engine
    }

    var source: JSON? {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if Spotter.isWeb(s) { return .object([("url", .string(s)), ("every", .string("30s"))]) }
        if s.hasPrefix("file://") { return .object([("url", .string(s)), ("every", .string("30s"))]) }
        if s.hasPrefix("/") || s.hasPrefix("~/") { return .object([("url", .string("file://" + s)), ("every", .string("30s"))]) }
        return .object([("command", .string(s)), ("every", .string("1m"))])
    }

    var draft: JSON? {
        if mode == .describe { return described }
        guard let source else { return nil }
        if page, let url = source["url"]?.string {
            return selector.isEmpty ? nil : Draft.snip(name: name.isEmpty ? "New spotter" : name, icon: icon, url: url, selector: selector)
        }
        var j = Draft.spotter(name: name.isEmpty ? "New spotter" : name, icon: icon, source: source, picked: fields.filter(\.likely), sample: sample)
        if sample == nil, source["command"] == nil { return nil }
        if source["command"] != nil { j.set("blocks", .array([])) }
        return j
    }

    /// Reads the source once, for its fields. A command isn't run here: it needs your OK, which it asks for once added.
    func check() async {
        problem = nil; note = nil; sample = nil; fields = []; page = false; selector = ""
        guard let source else { return }
        if name.isEmpty { name = suggestedName() }
        if source["command"] != nil { note = "Spotter runs a command only after you allow it in its popover. Add it, allow it, then pick what to show in Edit."; return }
        busy = true
        defer { busy = false }
        do {
            let url = source["url"]?.string ?? ""
            if let path = Local.path(url) { sample = try await Task.detached { try Local.read(Local.expand(path), lines: nil).data }.value }
            else if let u = URL(string: url) { sample = try await SourceRunner.http(URLRequest(url: u)) }
            fields = Draft.fields(sample ?? .null)
            if fields.isEmpty { note = "It answered, but with nothing Spotter can show on its own. You can still add it and set blocks in File." }
        } catch let e as JSON.ParseError {
            if Spotter.isWeb(source["url"]?.string) {
                page = true
                if mode == .paste { note = "It's a web page, so Spotter shows a part of it as a picture. Pick the part on the page." }
            } else { problem = "It isn't JSON: \(e.message)" }
        } catch { problem = (error as? SpotterStore.Failure)?.message ?? error.localizedDescription }
    }

    func suggestedName() -> String {
        if let h = URL(string: input)?.host() { return Value.human(h.replacingOccurrences(of: "www.", with: "").replacingOccurrences(of: "api.", with: "").components(separatedBy: ".").first ?? h) }
        return Value.human(URL(fileURLWithPath: input).deletingPathExtension().lastPathComponent)
    }

    // MARK: describing it

    var modelState: (ok: Bool, why: String) {
        #if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available: return (true, "")
        case .unavailable(.deviceNotEligible): return (false, "This Mac can't run Apple Intelligence.")
        case .unavailable(.appleIntelligenceNotEnabled): return (false, "Turn on Apple Intelligence in System Settings to describe spotters.")
        case .unavailable(.modelNotReady): return (false, "Apple Intelligence is still getting ready on this Mac. Try again later.")
        default: return (false, "Apple Intelligence isn't available right now.")
        }
        #else
        return (false, "This build of Spotter can't use Apple Intelligence.")
        #endif
    }

    func describe() async {
        problem = nil; described = nil
        guard modelState.ok else { problem = modelState.why; return }
        if source?["url"] != nil, sample == nil { await check() }
        if problem != nil { return }
        busy = true
        defer { busy = false }
        #if canImport(FoundationModels)
        do {
            let url = source?["url"]?.string ?? ""
            let instructions: String, ask: String, parse: (String) -> Result<JSON, SpotterStore.Failure>
            if page, let u = webURL(url) {
                let parts = await outline.read(u)
                guard !parts.isEmpty else {
                    problem = "Spotter couldn't see the parts of this page: it draws itself with scripts, so a picture of it comes out blank."
                    return
                }
                (instructions, ask) = (Draft.pageInstructions, Draft.pagePrompt(said, url: url, parts: parts))
                parse = { Draft.fromPageReply($0, url: url, parts: parts) }
            } else {
                (instructions, ask) = (Draft.instructions, Draft.prompt(said, url: url, fields: fields))
                parse = { Draft.fromReply($0, url: url) }
            }
            let s = LanguageModelSession(instructions: instructions)
            var r = parse(try await s.respond(to: ask).content)
            if case let .failure(e) = r {  // one more try, told what was wrong
                r = parse(try await s.respond(to: "That has a problem: \(e.message). Reply with the corrected JSON object only.").content)
            }
            switch r {
            case let .success(j):
                described = j; name = j["name"]?.string ?? name
                selector = j["blocks"]?[0]?["selector"]?.string ?? ""
            case let .failure(e): problem = "The draft didn't come out right (\(e.message)). Try saying it another way, or use From a URL."
            }
        } catch { problem = error.localizedDescription }
        #endif
    }

    // MARK: adding

    func add(_ j: JSON) -> String? {
        var j = j
        if mode == .paste, !name.isEmpty { j.set("name", .string(name)) }
        let id = engine.store.freeID(for: j["name"]?.string ?? "spotter")
        do { try engine.store.save(Spotter(id: id, raw: j)) } catch { problem = error.message; return nil }
        input = ""; said = ""; name = ""; sample = nil; fields = []; described = nil; note = nil; problem = nil; page = false; selector = ""
        return id
    }
}

struct NewSpotterView: View {
    @Bindable var model: NewSpotterModel
    let added: (String) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Form {
                Picker("", selection: $model.mode) { ForEach(NewSpotterModel.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()
                switch model.mode {
                case .paste: paste
                case .describe: describe
                }
                if let p = model.problem { Label(p, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                if let n = model.note { Text(n).foregroundStyle(.secondary) }
                SwiftUI.Section("Or start from") {
                    ForEach(Templates.all, id: \.id) { t in
                        LabeledContent {
                            Button("Add") { if let j = try? JSON.parse(t.text), let id = model.add(j) { added(id) } }
                        } label: { Text(t.name); Text(t.about) }
                    }
                }
            }
            .formStyle(.grouped)
            .frame(minWidth: 420, maxWidth: .infinity)
            Divider()
            VStack(spacing: 14) {
                if let j = model.draft {
                    DraftPreview(spotter: Spotter(id: "draft", raw: j), data: model.sample, engine: model.engine)
                    Button { if let id = model.add(j) { added(id) } } label: { Text("Add to Menu Bar").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(model.busy)
                } else {
                    ContentUnavailableView(model.busy ? "Reading…" : "The live view shows here", systemImage: model.busy ? "hourglass" : "menubar.rectangle",
                                           description: Text(model.mode == .describe ? "Say what to watch and press Draft It." : model.page ? "Pick the part of the page to show." : "Paste an address and press Check."))
                }
            }
            .padding(20)
            .frame(width: 368)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(.quaternary.opacity(0.35))
        }
        .navigationTitle("New Spotter")
        .sheet(isPresented: Binding(get: { model.picking != nil }, set: { if !$0 { model.picking = nil } })) {
            if let p = model.picking {
                PagePickerView(picker: p, use: { sel in
                    model.selector = sel
                    model.described?.put(.string(sel), at: [.key("blocks"), .at(0), .key("selector")][...])
                    model.picking = nil
                }, cancel: { model.picking = nil })
            }
        }
    }

    /// The part of a web page the snip shows, and the button to pick it.
    @ViewBuilder var part: some View {
        if model.page, let u = webURL(model.source?["url"]?.string) {
            HStack {
                Text("Part of the page")
                Spacer()
                Text(model.selector.isEmpty ? "None yet" : model.selector).font(.system(.body, design: .monospaced)).lineLimit(1).truncationMode(.head)
                    .foregroundStyle(model.selector.isEmpty ? .secondary : .primary)
                Button("Pick on Page…") { model.picking = PagePicker(page: u, width: 1280, selector: model.selector) }
            }
        }
    }

    @ViewBuilder var paste: some View {
        SwiftUI.Section {
            HStack {
                TextField("Address", text: $model.input, prompt: Text("https://api.example.com/health, a file, or a command")).labelsHidden()
                    .onSubmit { Task { await model.check() } }
                Button("Check") { Task { await model.check() } }.disabled(model.input.isEmpty || model.busy)
            }
            if model.source != nil {
                part
                TextField("Name", text: $model.name)
                Picker("Icon", selection: $model.icon) { ForEach(Spotter.iconNames.sorted(), id: \.self) { n in Label(n, systemImage: symbol(n)).tag(n) } }
            }
        } footer: { Text("A URL that returns JSON, a web page to snip a part of, a JSON file, or a command that prints JSON.").font(.caption).foregroundStyle(.secondary) }
        if !model.fields.isEmpty {
            SwiftUI.Section("Show") {
                ForEach($model.fields) { $f in
                    Toggle(isOn: $f.likely) {
                        HStack { Text(f.path.isEmpty ? "The list" : f.path).font(.system(.body, design: .monospaced)); Spacer(); Text(f.sample).foregroundStyle(.secondary).lineLimit(1) }
                    }
                }
            }
        }
    }

    @ViewBuilder var describe: some View {
        let state = model.modelState
        SwiftUI.Section {
            TextField("What to watch", text: $model.said, prompt: Text("Tell me when my API is slower than 800 ms for a couple of minutes"), axis: .vertical)
                .lineLimit(2...5).labelsHidden()
            TextField("Address", text: $model.input, prompt: Text("https://api.example.com/health"))
            HStack {
                Spacer()
                Button(model.busy ? "Drafting…" : "Draft It") { Task { await model.describe() } }
                    .disabled(model.said.isEmpty || model.busy || !state.ok)
            }
        } footer: {
            Text(state.ok ? "Drafted on this Mac by Apple Intelligence. Nothing is sent anywhere." : state.why + " From a URL works without it.")
                .font(.caption).foregroundStyle(.secondary)
        }
        if let j = model.described {
            SwiftUI.Section("Draft") {
                LabeledContent("Shows", value: (j["blocks"]?.array ?? []).compactMap { $0["title"]?.string ?? $0["id"]?.string }.joined(separator: ", "))
                LabeledContent("Alerts", value: "\((j["alerts"]?.array ?? []).count)")
                part
                Label("Checked: a valid spotter", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
    }
}

/// A spotter that isn't saved yet, drawn the way its popover will be.
struct DraftPreview: View {
    let spotter: Spotter, data: JSON?, engine: Engine
    var body: some View {
        let look = Look.of(spotter)
        VStack(alignment: .leading, spacing: 12) {
            Header(spotter: spotter, shown: nil, look: look)
            ForEach(Array(spotter.blocks.enumerated()), id: \.offset) { i, b in
                if i > 0 { look.line.frame(height: 0.5) }
                BlockView(block: b, spotter: "draft", data: data, engine: engine, look: look)
            }
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
        .foregroundStyle(look.fg)
        .modifier(Ground(look: look))
    }
}

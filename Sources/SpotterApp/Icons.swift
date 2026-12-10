import AppKit
import SpotterCore
import SwiftUI

/// The SF Symbol for each icon name spotter files use (`Spotter.iconNames`).
let sfSymbols: [String: String] = [
    "chart": "chart.xyaxis.line", "agent": "apple.terminal", "branch": "arrow.triangle.branch", "timer": "timer", "globe": "globe",
    "chat": "bubble.left", "check": "checkmark", "search": "magnifyingglass", "send": "paperplane", "gear": "gearshape",
    "list": "list.bullet", "key": "key", "bell": "bell", "x": "xmark", "warn": "exclamationmark.triangle", "off": "power",
    "pause": "pause", "play": "play", "plus": "plus", "minus": "minus", "refresh": "arrow.clockwise", "file": "doc",
    "ok": "checkmark.circle", "info": "info.circle", "lock": "lock", "link": "link", "grid": "square.grid.2x2", "palette": "paintpalette",
    "crop": "crop", "page": "doc.richtext", "drag": "line.3.horizontal", "pen": "pencil", "eye": "eye", "user": "person",
    "folder": "folder", "bolt": "bolt", "code": "chevron.left.forwardslash.chevron.right", "counter": "number", "log": "text.alignleft",
    "table": "tablecells", "progress": "circle.dotted.circle", "value": "gauge.with.dots.needle.33percent", "back": "chevron.left",
    "next": "chevron.right", "pin": "pin", "dot": "circle.fill", "blank": "square.dashed", "mail": "envelope", "mic": "mic",
    "photo": "photo", "qr": "qrcode", "phone": "phone", "muted": "bell.slash", "users": "person.2", "more": "ellipsis", "trash": "trash",
]

/// A spotter icon name as its SF Symbol name; unknown names fall back to a dot.
func symbol(_ name: String?) -> String { name.flatMap { sfSymbols[$0] } ?? "circle.fill" }

/// The Spotter mark for the menu bar: an S on a track, ending in a dot. A template image, so it follows the bar's colour.
let logoImage: NSImage = {
    let svg = #"<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24"><path d="M17.5 6.2C15.6 4 8 3.6 8 8.2c0 4.6 9 3.4 9 8 0 4.5-7.2 4.4-9.6 2.2" fill="none" stroke="black" stroke-width="2.1" stroke-linecap="round"/><circle cx="17.5" cy="6.2" r="2"/></svg>"#
    let img = NSImage(data: Data(svg.utf8)) ?? NSImage(systemSymbolName: "s.circle", accessibilityDescription: "Spotter")!
    img.isTemplate = true
    img.size = NSSize(width: 18, height: 18)
    return img
}()

/// The icon picker: the current icon and its name; click for every icon grouped by meaning, with a search over all.
/// It stays open while you try icons (the bar follows); Esc or a click outside closes it.
struct IconPicker: View {
    @Binding var name: String
    // State as plain properties: the @State macro needs Xcode's macro plugins, and this builds with the Command Line Tools
    private let isOpen = State(initialValue: false), search = State(initialValue: ""), hovered = State<String?>(initialValue: nil)
    private var open: Bool { get { isOpen.wrappedValue } nonmutating set { isOpen.wrappedValue = newValue } }
    private var query: String { get { search.wrappedValue } nonmutating set { search.wrappedValue = newValue } }
    private var hover: String? { get { hovered.wrappedValue } nonmutating set { hovered.wrappedValue = newValue } }
    @FocusState private var searching: Bool

    static let cell: CGFloat = 34, columns = 10

    var body: some View {
        Button { open.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol(name)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 20, height: 20).background(Color.accentColor, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text(name.isEmpty ? "None" : name)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("Icon: \(name)")
        .popover(isPresented: isOpen.projectedValue, arrowEdge: .bottom) { panel }
    }

    private var panel: some View {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let groups = q.isEmpty ? Spotter.iconGroups : [(name: "", icons: Spotter.iconNames.sorted().filter { $0.contains(q) })]
        return VStack(alignment: .leading, spacing: 6) {
            TextField("Search icons", text: search.projectedValue).textFieldStyle(.roundedBorder).focused($searching)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(groups, id: \.name) { g in
                        if !g.name.isEmpty { Text(g.name).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 6).padding(.leading, 4) }
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cell), spacing: 2), count: Self.columns), alignment: .leading, spacing: 2) {
                            ForEach(g.icons, id: \.self, content: cell)
                        }
                    }
                    if groups.allSatisfy(\.icons.isEmpty) { Text("No icon matches “\(q)”.").font(.callout).foregroundStyle(.secondary).padding(8) }
                }
            }
            .frame(height: 330)
            Divider()
            HStack {
                Text(hover ?? "\(Spotter.iconNames.count) icons")
                Spacer()
                Text(name).fontWeight(.semibold).foregroundStyle(.primary)
            }
            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
        }
        .padding(10)
        .frame(width: CGFloat(Self.columns) * (Self.cell + 2) + 18)
        .onAppear { query = ""; searching = true }
    }

    private func cell(_ n: String) -> some View {
        Button { name = n } label: {
            Image(systemName: symbol(n)).font(.system(size: 14))
                .frame(width: Self.cell, height: Self.cell)
                .foregroundStyle(n == name ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(n == name ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.primary.opacity(hover == n ? 0.09 : 0)),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 ? n : (hover == n ? nil : hover) }
        .help(n)
        .accessibilityLabel(n)
        .accessibilityAddTraits(n == name ? .isSelected : [])
    }
}

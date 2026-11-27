import AppKit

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

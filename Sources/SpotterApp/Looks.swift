import SwiftUI
import SpotterCore

/// A popover look. `system` (no ground) is Liquid Glass and follows light and dark; the other eight paint the whole
/// popover with their own ground, type and colours. Values first set in the browser prototype's CSS, so the site's pictures match.
struct Look {
    var ground: Color?
    var surface: Color, line: Color
    var fg: Color, fg2: Color, fg3: Color
    var accent: Color, accentFg: Color
    var best: Color, good: Color, warn: Color, bad: Color, run: Color
    var dark = true
    /// The figure font's design: serif (Paper, Racing green, Dune) or mono (Pit wall, Night, Papaya).
    var figures: Font.Design = .default
    /// Titles in capitals with tracking (Pit wall, Papaya).
    var caps = false
    var titleWeight: Font.Weight = .semibold

    static let system = Look(ground: nil, surface: .primary.opacity(0.06), line: .primary.opacity(0.1), fg: .primary, fg2: .primary.opacity(0.8),
                             fg3: .secondary, accent: .accentColor, accentFg: .white, best: .purple, good: .green, warn: .orange, bad: .red, run: .blue)

    static func named(_ name: String?) -> Look {
        switch name {
        case "pitwall": Look(ground: .hex(0x0a0b0e), surface: .hex(0x1b1e25), line: .hex(0x232731), fg: .hex(0xf3f4f6), fg2: .hex(0xb4bac4), fg3: .hex(0x8a909c), accent: .hex(0xe10600), accentFg: .white, best: .hex(0xc084fc), good: .hex(0x4ade80), warn: .hex(0xfacc15), bad: .hex(0xff5a54), run: .hex(0xff5a54), figures: .monospaced, caps: true, titleWeight: .black)
        case "paper": Look(ground: .hex(0xfbfaf6), surface: .hex(0xe9e4d8), line: .hex(0xe4dfd3), fg: .hex(0x1d1b16), fg2: .hex(0x4a463c), fg3: .hex(0x6a655a), accent: .hex(0x2f5fd0), accentFg: .white, best: .hex(0x7c3aed), good: .hex(0x15803d), warn: .hex(0xa16207), bad: .hex(0xb91c1c), run: .hex(0x2f5fd0), dark: false, figures: .serif)
        case "night": Look(ground: .hex(0x070b1a), surface: .hex(0x152044), line: .hex(0x1c2647), fg: .hex(0xeef2ff), fg2: .hex(0xb3bddc), fg3: .hex(0x8792b8), accent: .hex(0x38bdf8), accentFg: .hex(0x04121c), best: .hex(0xd0a6ff), good: .hex(0x4ade80), warn: .hex(0xfacc15), bad: .hex(0xfb7185), run: .hex(0x38bdf8), figures: .monospaced)
        case "papaya": Look(ground: .hex(0x111214), surface: .hex(0x232428), line: .hex(0x2a2b30), fg: .hex(0xf6f4f1), fg2: .hex(0xc2bdb6), fg3: .hex(0x9a948c), accent: .hex(0xff8000), accentFg: .hex(0x111214), best: .hex(0xc79bff), good: .hex(0x3ddc84), warn: .hex(0xffd23f), bad: .hex(0xff5c5c), run: .hex(0xffa040), figures: .monospaced, caps: true, titleWeight: .black)
        case "green": Look(ground: .hex(0x06231a), surface: .hex(0x0d3326), line: .hex(0x164433), fg: .hex(0xf1f5f0), fg2: .hex(0xbfd2c5), fg3: .hex(0x93b3a1), accent: .hex(0xd4af37), accentFg: .hex(0x06231a), best: .hex(0xdcbcff), good: .hex(0x86efac), warn: .hex(0xfde047), bad: .hex(0xfca5a5), run: .hex(0xd4af37), figures: .serif)
        case "graphite": Look(ground: .hex(0x1c1c1e), surface: .hex(0x313134), line: .hex(0x2c2c2f), fg: .hex(0xf2f2f3), fg2: .hex(0xc7c7cc), fg3: .hex(0x9d9da3), accent: .hex(0xe8e8ea), accentFg: .hex(0x1c1c1e), best: .hex(0xc9a7ff), good: .hex(0x7ee2a8), warn: .hex(0xf5d06b), bad: .hex(0xff8a80), run: .hex(0xd4d4d8))
        case "dune": Look(ground: .hex(0xf4ede2), surface: .hex(0xe2d6c2), line: .hex(0xe2d6c3), fg: .hex(0x2b2118), fg2: .hex(0x54463a), fg3: .hex(0x6b5c4f), accent: .hex(0xc2410c), accentFg: .white, best: .hex(0x7e22ce), good: .hex(0x3d7a1f), warn: .hex(0x935500), bad: .hex(0xb42318), run: .hex(0xb13c0b), dark: false, figures: .serif)
        case "signal": Look(ground: .black, surface: .hex(0x242424), line: .hex(0x2b2b2b), fg: .white, fg2: .hex(0xe6e6e6), fg3: .hex(0xb5b5b5), accent: .hex(0xffd60a), accentFg: .black, best: .hex(0xd8b4fe), good: .hex(0x5ef08c), warn: .hex(0xffd60a), bad: .hex(0xff7b72), run: .hex(0xffd60a), titleWeight: .heavy)
        default: .system
        }
    }

    /// The spotter's look (or `theme` instead of its own), with its own accent if it names one.
    static func of(_ s: Spotter?, theme: String? = nil) -> Look {
        var l = named(theme ?? s?.raw["look"]?["theme"]?.string)
        if let a = s?.raw["look"]?["accent"]?.string, let c = Color(css: a) {
            l.accent = c
            l.accentFg = c.light ? .black : .white   // stays readable on a light accent like yellow
        }
        return l
    }

    static let names = ["system": "System", "pitwall": "Pit wall", "paper": "Paper", "night": "Night", "papaya": "Papaya",
                        "green": "Racing green", "graphite": "Graphite", "dune": "Dune", "signal": "Signal"]
    /// The Mac's own accent colours, in System Settings order.
    static let macAccents = [("Blue", "#0a84ff"), ("Purple", "#bf5af2"), ("Pink", "#ff375f"), ("Red", "#ff453a"),
                             ("Orange", "#ff9f0a"), ("Yellow", "#ffd60a"), ("Green", "#30d158"), ("Graphite", "#8e8e93")]

    func tone(_ t: Tone?) -> Color {
        switch t {
        case .best?: best
        case .good?, .live?: good
        case .warn?: warn
        case .bad?: bad
        case .run?: run
        default: fg3
        }
    }
}

extension Color {
    static func hex(_ v: UInt32) -> Color { Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
    /// "#0a84ff" or "#38f".
    init?(css s: String) {
        var h = s.trimmingCharacters(in: .whitespaces)
        guard h.hasPrefix("#") else { return nil }
        h.removeFirst()
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        self = .hex(v)
    }

    private var rgb: (Double, Double, Double) {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
    }
    /// "#rrggbb", as a spotter file writes it.
    var css: String { let (r, g, b) = rgb; return String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded())) }
    /// Light enough that dark text reads on it.
    var light: Bool { let (r, g, b) = rgb; return 0.299 * r + 0.587 * g + 0.114 * b > 0.6 }
}

import Carbon.HIToolbox
import SpotterCore

/// Global shortcuts through Carbon's RegisterEventHotKey (no Accessibility permission needed): the switcher, ⌥1–⌥9 by
/// place in the bar (left to right, as it is now), and each spotter's own `hotkey`. A shortcut already taken by an earlier entry is skipped.
@MainActor final class Keys {
    /// "switcher" or a spotter id.
    var onKey: ((String) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var wanted: [(String, Hotkey)] = []
    /// By hotkey id, for the C callback.
    fileprivate static var targets: [UInt32: String] = [:]
    fileprivate static weak var shared: Keys?

    init() {
        Keys.shared = self
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            MainActor.assumeIsolated { if let t = Keys.targets[id] { Keys.shared?.onKey?(t) } }  // Carbon calls back on the main thread
            return noErr
        }, 1, &spec, nil, nil)
    }

    /// Registers what the settings and files ask for; does nothing when that hasn't changed.
    func update(settings: Settings, spotters: [Spotter]) {
        var next: [(String, Hotkey)] = [("switcher", settings.switcher)]
        for s in spotters { if let k = s.hotkey.flatMap(Hotkey.init) { next.append((s.id, k)) } }
        if settings.slots { for (i, s) in spotters.prefix(9).enumerated() { next.append((s.id, Hotkey("option+\(i + 1)")!)) } }
        guard !next.elementsEqual(wanted, by: { $0.0 == $1.0 && $0.1 == $1.1 }) else { return }
        wanted = next
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        Keys.targets = [:]
        var taken = Set<Hotkey>()
        for (n, (target, k)) in next.enumerated() {
            guard let code = Self.codes[k.key], taken.insert(k).inserted else { continue }
            var ref: EventHotKeyRef?
            let hid = EventHotKeyID(signature: OSType(0x5350_4F54), id: UInt32(n + 1))  // 'SPOT'
            if RegisterEventHotKey(UInt32(code), Self.carbon(k.mods), hid, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
                Keys.targets[UInt32(n + 1)] = target
            }
        }
    }

    static func carbon(_ mods: Set<Hotkey.Mod>) -> UInt32 {
        mods.reduce(0) { m, x in
            switch x {
            case .command: m | UInt32(cmdKey)
            case .option: m | UInt32(optionKey)
            case .control: m | UInt32(controlKey)
            case .shift: m | UInt32(shiftKey)
            }
        }
    }

    static let codes: [String: Int] = {
        var m: [String: Int] = ["space": kVK_Space, "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket,
                                ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash, "`": kVK_ANSI_Grave]
        let letters = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M,
                       kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z]
        for (i, c) in "abcdefghijklmnopqrstuvwxyz".enumerated() { m[String(c)] = letters[i] }
        let digits = [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        for (i, d) in digits.enumerated() { m[String(i)] = d }
        let fkeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
                     kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19]
        for (i, f) in fkeys.enumerated() { m["f\(i + 1)"] = f }
        return m
    }()
}

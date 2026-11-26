# The native app (in progress)

Spotter is moving from a Swift shell around a hidden web page (`app/` + `web/demo.html`) to a fully native SwiftUI app for macOS 26 and later. Both live in this repo until the native one does everything the current one does; then `app/` and `web/` go.

```
swift build          # builds with the Command Line Tools alone; Xcode is optional
swift test           # Swift Testing
```

## Layout

| Path | What |
| --- | --- |
| `Package.swift` | The package. Tools version 6.0 on purpose (see below) |
| `Sources/SpotterCore` | Everything that isn't UI: the JSON type, values and expressions, spotter files and checking, alerts. No AppKit or SwiftUI |
| `Tests/SpotterCoreTests` | Tests, with `Fixtures/` written by the current engine so both read files the same way |

## Rules

- **Users must be able to build with the Command Line Tools only** (that is how the Homebrew formula installs Spotter):
  - Use `@Local` (Spotter's own wrapper) instead of `@State`. SwiftUI's `@State` is a macro whose plugin ships only with Xcode. `@Environment`, `@Binding`, `@FocusState`, `@AppStorage`, `@Namespace`, `@Observable` and `@Bindable` all work without Xcode.
  - Keep `#Preview` code out of the app target (previews need Xcode too).
- **Tools version 6.0, platform `.macOS("26.0")`.** With 6.2 the Command Line Tools' build passes a broken plugin-server path, so Swift Testing's macros fail to load. 6.0 builds and tests cleanly and still targets macOS 26. The Swift 6.4 Command Line Tools also stopped passing Swift Testing's macro plugin (`plugins/testing`), so `Package.swift` adds `-plugin-path` for the test target only.
- **Files stay compatible.** The same JSON format and `settings.json`; keys keep their order and unknown fields survive a save (`JSON` is ordered for this reason). `=` expressions run in JavaScriptCore with no page, network or files.
- **Look and motion** follow [interface-rules.md](interface-rules.md).

## Phases

| Phase | What | Done when |
| --- | --- | --- |
| N1 Core | Files, folder watching, sources, values and expressions, state, alerts, settings, Claude events | Tested against real spotter files |
| N2 Shell | Menu bar items, glass popovers, quick switcher, hotkeys, notifications, right-click menus, open at login | Your spotters live in the bar |
| N3 Agents | `spotter mcp`: a stdio MCP server in the app, built on `SpotterStore` and `Spotter.check`. Tools: `list`, `get`, `check`, `save`, `remove`, `state` (live values) | Claude Code and Claude Desktop can read live values and make spotters that are checked before they save |
| N4 Blocks | All 13 block types (Swift Charts; web views only where a web page is the content) | Every template works |
| N5 Window | Welcome, New spotter, Settings, Edit, file editor | Everything the current app does |
| N6 Polish | Motion, symbol effects, accessibility, the bar call | Feels like Apple made it |
| N7 Cut-over | Remove `app/` and `web/`, Homebrew formula | One native app |

## Lessons taken from SwiftBar

[SwiftBar](https://github.com/swiftbar/SwiftBar) does many of the same menu bar jobs. What we copy:

- One `NSStatusItem` per spotter with `autosaveName` set to the spotter's id, so its place in the bar survives launches. Keep the same item when its file changes.
- Status item actions on mouse-up (`sendAction(on: [.leftMouseUp, .rightMouseUp])`); mouse-down swallows clicks.
- Per-source runs: cancel before starting, rearm only after a run ends, a generation counter so a stale run can't rearm.
- Folder watching with `DispatchSource` (`O_EVTONLY`) and a 0.5 s debounce, then diff so unchanged spotters keep their identity.
- Stop polling on sleep, restart on wake, and don't count sleep as staleness.
- Patch popover content in place instead of rebuilding it.

What we avoid: a timer per item (one shared scheduler instead), retrying only on wake (back off failing sources instead), and deleting `NSStatusItem` UserDefaults keys.

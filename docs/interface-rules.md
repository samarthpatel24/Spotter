# Interface rules (native app)

How the SwiftUI app should look and move. Adapted from [make-interfaces-feel-better](https://github.com/jakubkrehel/make-interfaces-feel-better) (MIT) for SwiftUI on macOS 26: the same principles, written in the platform's own tools. Prefer the system's version of a thing over a custom one; the system already gets most of these right.

## Surfaces

| Rule | In SwiftUI |
| --- | --- |
| **Real materials, not painted ones.** Popovers, the switcher and floating controls use Liquid Glass; the window uses the standard window background. | `.glassEffect(.regular, in: .rect(cornerRadius: r))`, group neighbours in a `GlassEffectContainer`, `.buttonStyle(.glass)` for buttons on glass. No hand-made blur or translucent fills. |
| **Concentric corners.** Outer radius = inner radius + padding. Never the same radius on nested shapes. | Set `.containerShape(.rect(cornerRadius: outer))` on the container and draw inner shapes with `ConcentricRectangle()`, which derives its radius. Only hard-code a radius at the outermost level. |
| **Shadows for elevation, lines for structure.** | Glass brings its own depth: add no shadow on top. Use `Divider()` and hairline strokes only where they separate content or show a state (selected, focused). |
| **Optical over geometric alignment.** | Nudge with `.offset`/`.padding` when an icon or triangle looks off-centre; check at 2× in a screenshot. Prefer `Label` and `.labelStyle`, which align icon and text for you. |
| **Hit areas.** Dense desktop UI: at least 28×28 pt for controls (the macOS minimum), never overlapping. | `.contentShape(.rect)` on the whole row or button, `.frame(minWidth: 28, minHeight: 28)` on icon-only buttons. Standard controls already do this. |

## Type and numbers

| Rule | In SwiftUI |
| --- | --- |
| **Numbers that change never shift the layout.** | `.monospacedDigit()` on every live figure, and `.contentTransition(.numericText(value:))` so digits roll instead of jumping. |
| **System text styles.** | `.font(.body)`, `.headline`, `.caption`… and `.fontWeight` for emphasis; no fixed point sizes except the bar item. SF renders crisp on macOS by default (the CSS font-smoothing rule needs nothing here). |
| **Balanced wrapping.** | Headings: `.lineLimit(2)` with `.multilineTextAlignment`; long text: `.lineLimit(nil)` and let SwiftUI wrap. Truncate with `.truncationMode(.tail)` and keep the full text in `.help(...)`. |

## Icons

| Rule | In SwiftUI |
| --- | --- |
| **One icon set, weight matched to the text beside it.** | SF Symbols inherit the text's weight and size from `.font`; never set a symbol's weight separately from its label. |
| **Outline by default, fill for the active state; one symbol recoloured per state.** | `.symbolVariant(isOn ? .fill : .none)` and `.foregroundStyle` for state. Never swap in a different asset. |
| **Swapping an icon animates (scale + opacity + blur, no bounce).** | `.contentTransition(.symbolEffect(.replace))`. For other view swaps: `.transition(.blurReplace)`. |

## Motion

| Rule | In SwiftUI |
| --- | --- |
| **Interruptible by default.** Every state change can reverse mid-flight. | Use springs, which retarget from the current velocity: `.spring(duration: 0.3, bounce: 0)` for UI state, `.smooth` for layout. Avoid fixed-timeline `keyframeAnimator`/`phaseAnimator` for anything the user can toggle; keep those for one-shot sequences (the bar call). |
| **No bounce on UI chrome.** | `bounce: 0` (or `.smooth`/`.snappy`). A little bounce only for the bar call, which is meant to catch the eye. |
| **Press feedback: scale 0.96, never below 0.95.** | A shared `ButtonStyle` that applies `.scaleEffect(configuration.isPressed ? 0.96 : 1)` with the spring above. Turn it off for dense lists. |
| **Stagger only rare entrances.** First run, the welcome and an empty state: split into title, text and actions, ~100 ms apart (opacity + small offset + blur). Never stagger rows, tabs or anything frequent. | `.transition(.opacity.combined(with: .offset(y: 6)))` with `.animation(.smooth.delay(Double(i) * 0.1))`. |
| **Exits are softer than entrances.** Small fixed offset, quick fade. | `.transition(.asymmetric(insertion: …, removal: .opacity))`. |
| **Nothing animates on first appearance** unless it's a deliberate entrance. | Set initial state before the view appears; use `withAnimation` only for changes, or `.transaction { $0.animation = nil }` for the first pass. |
| **Motion restraint.** No custom motion on hover, typing or frequent actions; motion is never the only signal. | Hover = instant colour change. Every animated state also changes colour, symbol or label. Respect Reduce Motion: `@Environment(\.accessibilityReduceMotion)` swaps movement for a fade. |
| **Animate only what's needed.** | Attach `.animation(_, value:)` to the specific value, never a blanket `.animation` on a container. |

## Checking a screen

Walk every state: hover, focus, pressed, loading, empty, error, light and dark, Reduce Motion and Increase Contrast. For motion, record the screen and step through it frame by frame, or temporarily scale the spring durations up in a debug build. What looks off slowed down is subtly wrong at full speed.

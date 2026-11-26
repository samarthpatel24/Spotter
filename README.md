# Spotter

Pin anything you keep an eye on to the macOS menu bar: a build, a server, a status page, a training run, your Claude Code sessions, a checklist. Spotter stays quiet until something needs you, then the item hops, tints and says a word.

Each menu bar item is a **spotter**: one small JSON file of blocks bound to your data, local or online. Change it in the app, in any editor, or ask Claude Code to. The bar updates within a second.

> **Status:** early (0.1). Runs on macOS 14 or later, built from source.

## What it does

- **Any data:** JSON from a local or online URL, crops of web pages (live for local ones), links, timers, counters and checklists.
- **The glance first:** each bar item shows a figure, a progress sliver or a word, plus a dot when something is off.
- **Alerts you set per spotter:** above, below, changes, offline, needs you. They call in the menu bar; banners only when you ask.
- **Keyboard:** `⌥Space` finds any spotter, `⌥1`–`⌥9` open them by bar order, and any spotter can have its own shortcut.
- **Eight app themes and nine looks**, from native macOS to terminal green. The menu bar itself is never restyled.
- **Claude Code:** see every session, and Allow or Deny permission requests from the menu bar.

## Install

Spotter is built from source. You need Apple's free Command Line Tools (`xcode-select --install`); no paid Apple account.

```
git clone https://github.com/samarthpatel24/Spotter.git
cd Spotter
app/build.sh && open app/build/Spotter.app
```

An app built on your own Mac opens without the "unverified developer" warning.

## First steps

1. The Spotter window opens and welcomes you. Pick a few templates, or skip.
2. **New spotter** (the Spotter icon in the bar, or the window) sets one up before it reaches the bar: pick a start such as **Monitor**, give it a name, an icon and a URL, press **Check** to see the fields, pick what to show, then **Add to menu bar**.
3. Click a bar item to open it. **Edit** adds blocks, alerts, a look, a bar icon and a shortcut. **File** shows the JSON.
4. Right-click a bar item to open, edit or remove it. Removed files go to `.trash/`.

Settings (theme, check rate, shortcuts, quiet hours, accounts) are tabs in the Spotter window.

## Claude Code

Spotter reads Claude Code through its plugin. It never edits your Claude Code settings. In Claude Code, run:

```
/plugin install spotter --marketplace samarthpatel24/Spotter
```

On Claude Code older than 2.1.275: `/plugin marketplace add samarthpatel24/Spotter`, then `/plugin install spotter@spotter`. To remove it: `/plugin uninstall spotter@spotter`.

The plugin logs each session event to `~/.config/spotter/claude/events.jsonl`. For a permission request it waits up to 20 seconds for Allow or Deny from the menu bar, then lets Claude Code ask as usual.

## Your files

Spotters live in `~/.config/spotter/spotters/`, one JSON file each, with `settings.json` next to the folder. The format, block types and alert rules are in [docs/spotter-files.md](docs/spotter-files.md).

```json
{
  "name": "API health",
  "sources": { "api": { "url": "https://example.com/health.json", "every": "30s" } },
  "bar":     { "blocks": ["latency"], "icon": "bolt" },
  "alerts":  [{ "when": "latency_ms", "above": 800, "for": "2m", "say": "Slow: {value} ms" }],
  "blocks":  [{ "id": "latency", "type": "value", "title": "Latency", "value": "latency_ms", "better": "lower" }]
}
```

## Privacy

Spotter reads only the sources you add and keeps everything on your Mac. It sends nothing anywhere. WhatsApp runs as WhatsApp Web in its own window, only after you open it; Spotter reads unread counts and previews from it and never sends or marks anything read. See [SECURITY.md](SECURITY.md).

## Develop

See [CONTRIBUTING.md](CONTRIBUTING.md) for the browser prototype, the checks and how the app is put together. The design system is in [design/](design/DESIGN.md).

## License

[MIT](LICENSE)

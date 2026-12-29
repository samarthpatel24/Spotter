# Changelog

## Unreleased

- The pictures on the site and in the docs are drawn by the app itself, and the docs no longer describe fields and settings it doesn't use.
- Coding agents learn exactly how to write a spotter: `spotter guide` prints every field, source, value, block type, alert and icon with recipes and rules, for any agent with a shell; `spotter mcp` offers it as a `guide` tool; the Claude Code skill carries the same text.
- Spotter writes a few lines to the Mac's log when a source starts failing or comes back, a file won't load, an approval is asked for or given, or an alert fires: `log stream --predicate 'subsystem == "dev.spotter.Spotter"'`.
- Tables with `=` expressions over a big source stay quick: the data is handed to the expressions once per reading instead of once per cell (600 cells over a 670 KB reply went from 15 s to under 0.1 s).
- ⌥1 to ⌥9 follow where your items sit in the bar, so they still match after you ⌘-drag one; before, they kept the order of `settings.json`.
- An online page in a `page` block loads with its scripts off, as clips always did, and a link you click in it opens in your browser. Pages on this Mac stay live.
- Editing a script that a command names by a relative path (`python3 x.py`) now asks for your OK again, as an absolute path always did.
- A command source that starts something in the background (a server, a watcher) no longer stops updating: Spotter reads its output until the command itself exits.
- A new icon picker in New Spotter and each spotter's form: every icon in a grid, grouped by meaning (status, data, work, things, people and messages, controls), with a search. It replaces a menu of 56 names that ran off the screen.
- Turn a spotter off without deleting it: untick it in Spotter's menu, **Turn Off** in its right-click menu, the switch in the window, or `"off": true` in its file. Off, it leaves the bar and its sources and alerts stop; on again, it comes back in its place.
- Closing the Spotter window now frees it. Before, a closed window kept updating in the background, and Spotter stayed at 130–200 MB after it had been opened once; now it drops to about 95 MB when the window closes.
- Report a Problem… in Spotter's menu opens a GitHub issue with your Spotter and macOS versions filled in.
- How to uninstall, in the README and on the install page.
- A counter has a **−** button too, so a mis-tap can be taken back.
- A clip of a page on this Mac (localhost, 127.0.0.1) runs the page's scripts and is taken again every 5 seconds, as the docs said: dashboards drawn with JavaScript showed up empty.

## 0.1.0 (2026-12-04)

First version: the Mac app, the `spotter` command and the Claude Code plugin.

- Menu bar items for every spotter file, with popovers, the quick switcher (`⌥Space`), `⌥1`–`⌥9` (off at first) and per-spotter shortcuts.
- The Spotter window: New Spotter, set up before anything reaches the bar, and Settings (general, shortcuts, notifications, advanced).
- Blocks: value, progress, chart, table, log, sessions, clip, page, links, timer, counter, checklist. Drag to reorder.
- Alerts per spotter: above, below, is, changes, offline, needs you; quiet hours; banners on request.
- Nine per-spotter looks; a menu bar icon per spotter (or none).
- Clipping parts of local pages (live) and online pages (scripts off).
- Ports template: every dev server listening on this Mac right now, with the job or agent that started it and Open and Stop buttons (Stop asks first).
- A daily check for a new version on GitHub (Settings → General to turn it off); the menu says when one is out.
- Claude Code sessions with Allow and Deny, through the plugin.

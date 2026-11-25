# Product: Spotter

<!-- impeccable:product-schema 1 -->

## Platform

web

Demo surfaces are HTML mockups of a macOS menu bar item and its click popover. The shipping target is a native macOS menu bar app whose popover renders HTML; the HTML designs carry over as that popover.

## Stack

Static HTML/CSS/JS for the demo designs (user choice). Native shell (Swift `MenuBarExtra` + `WKWebView`) is the later shipping target, not yet built.

## Users

Anyone who keeps an eye on something while doing other work. Developers watch training jobs, builds, dev servers and Claude Code sessions. Everyone else watches status pages, websites, documents like a resume, and daily routines. They glance at the menu bar and click in only when something looks off, finishes or needs them. Public tool: users install it themselves and set up their own spotters.

## Product Purpose

Pin anything ongoing to the macOS menu bar as a **spotter**. A spotter can watch a process, a local or online JSON source, a local or online web page (or one clipped part of it), a set of links, or local state like a timer or checklist. Each spotter is a compact readout in the bar plus a click-open popover. Success: the user knows the state of each thing from one glance, gets notified when it crosses a threshold they set, and never has to keep a tab open to check.

## Positioning

SwiftBar/xbar give text menus from scripts; Stats/iStat Menus give rich visuals but only for system metrics. Spotter gives rich, themeable views of anything the user cares about, local or online. Each spotter is a plain file that an AI coding agent (e.g. Claude Code) can edit live and see applied within one refresh.

## Operating Context

- Lives in the macOS menu bar alongside system icons; the bar item must stay narrow and legible at menu bar height, light and dark menu bars.
- Popover opens on click, sized roughly 360–520 px wide; dismissed by clicking elsewhere.
- Polls endpoints on an interval (seconds); data may be missing, stale, or the endpoint offline.
- Configured via plain-text config plus HTML/CSS for the popover; edits hot-reload.
- First real use case: a reranker fine-tuning run exposing `http://127.0.0.1:8790/data` (fields: `alive`, `log_age_s`, `losses[[group, loss, groups_per_s, eta_min]]`, `evals[[group, top1, mrr]]` with `evals[0]` as baseline, `checkpoints[]`, `run{epochs, steps, lr, train_groups, valid_groups}`, `tail[]` log lines, `best_saved`).

## Capabilities and Constraints

- Generic: local or online JSON, local or online pages, links, local state. ML training is one use case, not the product's scope.
- Very lightweight and easy to run: a small native app, one install step, idle CPU near zero.
- Clean and aesthetic by default. Each spotter has its own look (theme, figure style, accent); there is no single house style.
- Global keyboard shortcuts open any spotter that has been added.
- User-configured notifications: thresholds and conditions per spotter (e.g. a metric goes above a set value, a source goes offline, a session needs you).
- Highly customizable: which fields show in the bar, which blocks show in the popover, refresh intervals.
- Name: **Spotter**, after the race spotter who watches what the driver cannot see and calls it in.
- Panel file format: JSON, one file per panel (sources, status, bar, blocks); see README.md.
- Undecided: notification behavior.

## Evidence on Hand

- Live training data at `http://127.0.0.1:8790/data` (reranker run). Demo designs may use it or a synthetic snapshot, labeled.
- Working prototype: `web/demo.html` served by `web/serve.py` (block runtime, config editor, element clipping).
- No users, testimonials, benchmarks, or pricing exist; none may be invented.

## Product Principles

1. The glance is the product: the bar item answers "is it OK?" before anything is clicked.
2. Anything, not system data: every block binds to something the user chose, local or online.
3. Plain files over settings screens: anything visible is editable as text, by a person or an agent.
4. Quiet until it matters: state changes (stall, crash, new best, done) earn emphasis; steady state stays calm.

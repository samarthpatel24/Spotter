---
version: 1
slug: "popover-html"
primary_target: "popover.html"
related_targets: ["demo.html"]
---

## Scope

Menu bar item + click popover for a menu bar instrument that watches any local JSON endpoint. Mode: Operate. First source: reranker training run at 127.0.0.1:8790/data. Demo is HTML (popover.html, demo.html with a mock macOS menu bar), fed live through a local proxy; the popover HTML carries over to the native shell.

## Direction contract

THESIS: Every poll is a lap. The popover is a live-timing tower for your own data: rows ranked, each figure judged against its own history by timing colour. Refuses the category default of grey tiles with one accent and a line chart.

OWN-WORLD: Timing-screen dark ground #0a0b0e, panels #13151a, hairlines #232731. Colour law: red #e10600 = the run itself (progress, identity); purple #a855f7 = best ever; green #22c55e = improved on last; yellow #eab308 = slower or stale. Titillium Web for labels in caps; JetBrains Mono for figures only.

STORY: Glance at the bar: progress sliver plus the headline figure in its timing colour. Click: know if it is alive, how far, when it ends, whether it is improving, and what race control said last.

FIRST VIEWPORT: Popover 440 wide. Header: source name, LIVE/STALE/OFFLINE word, lap counter. Progress track with eval ticks and ETA line. Timing tower (metric, now, best, delta vs base) as the dominant block. Trace chart. Race-control feed from the log tail. Source chips. Footer actions: open dashboard, config.

FORM: Pit Wall Timing, position 1 of 7 (pick card), with split-flap concourse donated as the signature move: every tower figure sits in fixed character cells that flip in a short cascade when the value changes. seed:b563d99039eee17e

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance

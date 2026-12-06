# Zestage

> **Zestage** is an ultra-lightweight, hardware-accelerated, cross-platform worship and live presentation studio built purely in **Flutter & Dart** for **Windows, Linux, and macOS** (with built-in Web/OBS and Tablet stage outputs).

## Markdown text output

In **Settings → Broadcast → Markdown text output**, choose an output file and enable export. Taking a Bible passage or song live updates the UTF-8 file. Decks leave the previous export in place. Clear, Blackout, and Logo empty the sections for an eligible on-air cue.

Point your OBS script, plugin, or Browser Source adapter at the selected file and reopen it on each poll. If Windows reports a sharing violation during replacement, keep the previous snapshot and try again on the next poll. Parse the three tags in order, preserve line breaks, and decode `&amp;`, `&lt;`, and `&gt;` once after extracting each section. Treat the resulting values as plain text.

```html
<header>John 3:16</header>
<body>For God so loved the world…</body>
<footer>KJV</footer>
```

---

## Documentation Index

All architectural research, specifications, and engineering guides for the project are organized below:

### 0. Legacy Baseline Research
* **[VIDEO_PSALM_ARCHITECTURE.md](./VIDEO_PSALM_ARCHITECTURE.md)** — Static reverse-engineering report of legacy Windows VideoPsalm (`v1.29.0.25050`), detailing its `.NET Framework 4.0` WinForms/WPF hybrid pipeline, `10000 × 10000` virtual canvas, `OutlinedText` geometry renderer, and `.vpc` songbook storage format.

### 1. Next-Gen Engineering Specifications (`docs/`)
1. **[01 — Product Vision & Requirements](./docs/01_PRODUCT_VISION_AND_REQUIREMENTS.md)**
   * Performance targets (`~25–30 MB` installer, `<150 MB` RAM, `<2ms` search, low-end 4GB PC guarantee) and the 5 core functional pillars.
2. **[02 — System Architecture & Technology Stack](./docs/02_SYSTEM_ARCHITECTURE_AND_STACK.md)**
   * Pure Flutter + Dart package matrix, Multi-Window / Multi-Isolate Hub-and-Receiver architecture, repository directory structure, and "Potato PC" optimization rules.
3. **[03 — Slide Rendering & Live Scripture Annotation Spec](./docs/03_SLIDE_RENDERING_AND_LIVE_ANNOTATION_SPEC.md)**
   * `10000 × 10000` normalized virtual coordinates, `OutlinedText` binary-search auto-fit engine, inline `[Chord]` layout, and the **Live Interactive Bible Verse Selection & Formatting** system (rounded marker highlights, text color overrides, bold/italic, and Pastor Spotlight dimming).
4. **[04 — Data Engine (SQLite FTS5) & Legacy `.vpc` Compatibility](./docs/04_DATA_ENGINE_AND_VPC_COMPATIBILITY.md)**
   * Relational + FTS5 full-text search schema, smart scripture reference parser (`jn 3 16`), legacy `.vpc` ZIP/JSON importer, and dynamic 12-tone chord transposition.
5. **[05 — Broadcast, Multi-Monitor, & Native NDI Specification](./docs/05_BROADCAST_MULTIMONITOR_AND_NDI_SPEC.md)**
   * Cross-platform borderless projector window placement, `BroadcastHub` WebSocket/IPC protocol for OBS Browser Sources and Stage Views, and double-buffered `dart:ffi` NDI RGBA+Alpha streaming.
6. **[06 — Implementation Roadmap & Milestones](./docs/06_IMPLEMENTATION_ROADMAP.md)**
   * Step-by-step deliverables from **Milestone 1** (Core Studio Shell & Live Verse Highlighter) through **Milestone 6** (Cross-Platform Release Packaging).
7. **[07 — Coding Conventions](./docs/CODING_CONVENTIONS.md)**
   

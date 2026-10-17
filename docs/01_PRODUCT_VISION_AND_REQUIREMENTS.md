# VidPsalm (Placeholder Codename) — Product Vision & Requirements

> [!NOTE]
> **Naming Notice:** `VidPsalm` / `vidpsalm` is a **temporary placeholder codename** used during initial development. All user-facing strings, window titles, NDI source names, and package identifiers must be routed through a single `AppBranding` configuration class so the project can be rebranded (e.g., to **Kēryx**) with a single change.

---

## 1. Executive Summary

**VidPsalm (Next-Gen)** is a ground-up, cross-platform reimagining of the legacy Windows-only VideoPsalm worship and presentation software, engineered purely in **Flutter & Dart** for **Windows, Linux, and macOS** (with companion support for Web/OBS and Mobile/Tablet stage views).

### Why We Are Rebuilding It
As documented in [VIDEO_PSALM_ARCHITECTURE.md](../VIDEO_PSALM_ARCHITECTURE.md), legacy VideoPsalm (`v1.29`) relies on a `.NET Framework 4.0` hybrid WinForms + WPF (`ElementHost`) architecture and ships with **~150 MB of DevExpress WinForms DLLs**. While feature-rich, it is locked to Windows, carries heavy UI framework dependencies, and lacks modern broadcast outputs (native NDI with alpha, OBS browser overlays, GPU fragment shaders, and real-time interactive scripture emphasis).

### Core Engineering Targets
| Metric | Legacy VideoPsalm (`v1.29`) | Next-Gen Target (Pure Flutter + Dart) |
| :--- | :--- | :--- |
| **Supported Platforms** | Windows only (`.NET 4.0`) | **Windows, Linux, macOS** (+ Web/Mobile views) |
| **Compressed Installer Size** | ~100+ MB (with 150 MB DevExpress DLLs) | **~25 – 30 MB** (Core + SQLite + NDI + LibMPV) |
| **Idle Memory Footprint** | 250 – 500+ MB (In-memory JSON trees) | **~90 – 150 MB** (Disk-backed SQLite FTS5) |
| **Cold Startup Time** | 3 – 8 seconds (Loads songbooks into RAM) | **< 1.0 second** |
| **Search Latency (100k+ verses/lyrics)** | 50 – 300 ms (Linear/in-memory scan) | **< 2.0 milliseconds** (SQLite FTS5 index) |
| **Minimum Hardware Target** | Mid-range Windows PC | **Low-end 4GB RAM Dual-Core PC w/ Integrated GPU** |

---

## 2. Core Functional Pillars

### Pillar 1: Live Interactive Scripture Emphasis (Signature Feature)
During a live sermon, pastors frequently emphasize specific clauses or words within a projected Bible verse. Operators must be able to:
1. **Drag-select any words or phrases** directly inside the Live Preview / Verse Controller.
2. **Apply instant, non-destructive formatting** via a floating quick-action bar or single-key shortcuts (`1`–`5`, `Esc`):
   * **Marker Highlight:** Animated rounded highlighter pen drawn behind the selected text (supporting multi-line wraps).
   * **Text Color Override:** Instant color change (e.g., Gold, Crimson, Cyan) for the selected span.
   * **Typographic Emphasis:** Bold, Italic, and/or animated Underline on selected words.
   * **Pastor Spotlight Mode ("Dim Others"):** Reduces the opacity of all *unselected* words in the verse to `35%–40%`, making the selected phrase visually pop on screen.
3. **Multi-Output Semantic Adaptation:** The same semantic annotation renders as a full marker highlight on the main projector while simultaneously rendering as clean bold-gold text on a transparent livestream lower-third.

### Pillar 2: High-Contrast Vector Typography & Musical Chords
Inheriting the best ideas from legacy `VideoPsalm.OutlinedText` while modernizing the layout engine:
* **Auto-Fitting Text Engine:** Binary-search font sizing (`TextPainter`) that guarantees any verse or stanza fits its bounding box without clipping.
* **Vector Outlines & Drop Shadows:** Crisp multi-pass stroke outlines + configurable drop shadows so white text remains 100% legible over bright backgrounds.
* **Inline Chord Parsing (`[G]Amazing [D]grace`):** Optional chord rendering positioned accurately above lyrics for stage monitors and musician views, complete with live key transposition (`-6` to `+6` semitones and Capo computation).
* **Superscript Verse Numerals:** Automatic formatting of Bible verse numbers (`¹ In the beginning...`).

### Pillar 3: Zero-Bloat Visual Backgrounds (Shaders + Hardware Video)
* **Built-in Procedural GLSL Fragment Shaders:** Ship 20–30+ GPU-accelerated animated worship backgrounds (auroras, soft bokeh, warm gradients, light rays, subtle particles) compiled directly into the app at **< 100 KB total size**.
* **Seamless Video Loops (`media_kit` / `libmpv`):** Hardware-decoded (`DXVA2` / `D3D11VA` / `VAAPI` / `VideoToolbox`) 1080p/4K video loops with zero black-frame stutter (`--loop-file=inf`).
* **Low-Spec "Eco Mode":** Optional toggle (or auto-detected on integrated GPUs) that decodes full 60fps video only on the Projector Window while rendering a static/low-FPS thumbnail proxy in the Operator Control Window, cutting GPU load by 50%.

### Pillar 4: Pro Broadcast & Multi-Screen Outputs
From a single click by the operator, the application drives multiple independent outputs simultaneously:
1. **Main Projector Window:** Borderless fullscreen window on Monitor 2 (full background + lyrics/scripture).
2. **Stage / Confidence Monitor:** High-contrast view on Monitor 3 (or any iPad/tablet browser on local Wi-Fi) showing current slide, next slide preview, inline musical chords, timer/clock, and instant alert messages from the booth.
3. **Native NDI Output (`dart:ffi`):** Broadcasts 1080p60 RGBA frames over the local network with **full Alpha channel transparency** for vMix, OBS, or hardware switchers.
4. **OBS Zero-CPU Browser Source:** Embedded localhost WebSocket/HTML5 overlay (`http://localhost:7777/overlay`) for 60fps transparent lower-thirds on single-PC streaming setups.

### Pillar 5: Instant Search & Legacy VideoPsalm Compatibility
* **SQLite FTS5 Search:** Instantaneous as-you-type search across all installed Bibles and Songbooks by reference (`Jn 3:16`, `psa 23 1`), partial phrase (`valley shadow`), or CCLI/song number.
* **First-Class `.vpc` & `.json` Support:** Native Dart parser for legacy VideoPsalm `.vpc` (ZIP-compressed JSON) songbooks and Bible archives so existing VideoPsalm users can migrate their entire library in seconds.
* **Standard Worship Formats:** Import/Export support for OpenLyrics XML, ChordPro, CCLI SongSelect, and OpenLP SQLite databases.

---

## 3. Non-Functional Requirements

1. **Zero UI Jank Rule:** The Operator Control UI must never drop below 60fps even while loading a songbook, running a full-text search, or transmitting NDI frames. All heavy I/O, ZIP decompression, and NDI memory transfers must execute in background Dart Isolates.
2. **Idle CPU = 0%:** When a static slide is displayed and no transition is active, the renderer must halt unnecessary repaints (`RepaintBoundary` caching), keeping idle CPU usage below `0.5%`.
3. **Panic / Live Safety Controls:** Dedicated global hotkeys and top-level buttons for:
   * **Black Screen (`B`):** Fades projector to black while keeping operator preview visible.
   * **Clear Text (`C` / `Esc`):** Hides text layer while keeping the background video/shader looping smoothly.
   * **Show Logo (`L`):** Transitions to the church/event logo slide.
   * **Freeze Screen (`F`):** Locks the projector output on the current frame while the operator prepares or edits the next item in the schedule.

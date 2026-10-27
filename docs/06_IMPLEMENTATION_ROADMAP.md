# Implementation Roadmap & Milestones

> [!IMPORTANT]
> Every milestone is designed to produce a runnable, testable increment on **Windows, Linux, and macOS** while adhering to our `<30 MB` installer and low-end PC performance targets.

---

## Milestone 1: Core Studio Shell, Virtual Slide Canvas & Live Verse Highlighter
**Goal:** Establish the Flutter Desktop project, centralized placeholder branding (`AppBranding`), the modern dark-mode Producer Studio UI, the `10000 × 10000` `VirtualSlideCanvas`, and the signature **Live Interactive Scripture Emphasis** workflow.

### Deliverables
- [x] Initialize Flutter Desktop project (`windows`, `linux`, `macos`) with clean modular architecture (`core`, `domain`, `data`, `rendering`, `broadcast`, `studio_ui`).
- [x] Implement `AppBranding` config clearly marking `VidPsalm` as a placeholder codename.
- [x] Build the `VirtualSlideCanvas` (`10000 × 10000` coordinate mapper) with isolated `RepaintBoundary` layers for Background and Text Overlay.
- [x] Implement `OutlinedTextPainter` with binary-search auto-fit font sizing, vector outline stroke, drop shadow, superscript verse numerals, and inline `[G]` chord rendering.
- [x] Implement the **Live Verse Selection & Formatting Engine**:
  - `VerseAnnotation` non-destructive span slicer.
  - Animated rounded `RRect` marker highlight (`TextPainter.getBoxesForSelection`).
  - Foreground text color override, Bold, Italic, Underline, and **Pastor Spotlight ("Dim Others")** mode.
  - Interactive Live Preview transcript with drag-to-select floating `QuickFormatToolbar` and keyboard shortcuts (`1`–`4`, `I`, `B`, `U`, `Esc`).
- [x] Implement Panic Controls (`Blackout [B]`, `Clear Text [C]`, `Freeze [F]`, `Logo [L]`).

---

## Milestone 2: SQLite FTS5 Instant Search & Legacy `.vpc` Importer
**Goal:** Connect the disk-backed SQLite3 + FTS5 database capable of `<2ms` search across Bibles and Songbooks, plus native import of legacy VideoPsalm `.vpc` / `.json` archives.

### Deliverables
- [x] Set up `sqlite3` FFI database (`app_database.dart`) with `bibles`, `bible_verses`, `fts_bible_verses`, `songbooks`, `songs`, `song_verses`, and `fts_songs` tables.
- [x] Seed a built-in Public Domain Bible (KJV) and sample worship songbook with chords.
- [x] Build the Smart Search Bar parser:
  - Shorthand scripture reference parser (`jn 3 16`, `ps 23:1-4`, `1 cor 13`).
  - Instant `<2ms` FTS5 prefix/phrase search with BM25 ranking.
- [x] Build the background Isolate `.vpc` / `.json` Importer (`vpc_importer.dart`) to normalize `VideoPsalmJSon` syntax and batch-insert legacy VideoPsalm songbooks and Bibles.
- [x] Build the Service Schedule / Playlist queue (drag-and-drop songs, scripture passages, and custom slides into a live service order).

---

## Milestone 3: Multi-Monitor Projection & Local Broadcast Hub (OBS + Stage View)
**Goal:** Enable true multi-monitor projection across Windows, Linux, and macOS alongside zero-CPU OBS Browser Source overlays and Wi-Fi Stage Confidence Monitors.

### Deliverables
- [x] Implement `DisplayManager` (`screen_retriever` + `window_manager`) to detect connected displays and launch the borderless fullscreen Projector Window on Monitor 2.
- [x] Implement `BroadcastHub` with IPC sync (`<1ms` local window sync) and embedded `shelf_web_socket` server on port `7777`.
- [x] Build the **Dual-Template Output System**:
  - Full-screen template on Projector Window (`ProjectorOutputView`).
  - Simultaneous transparent Lower-Third template at `http://localhost:7777/overlay` (for OBS Studio Browser Source).
  - Responsive Stage Confidence Monitor at `http://localhost:7777/stage` (showing current slide, next slide, live transposed chords, clock, and booth alerts).

---

## Milestone 4: Procedural GLSL Shaders & Hardware Video Engine (`media_kit`)
**Goal:** Deliver gorgeous 60fps animated worship backgrounds with zero file bloat and minimal GPU/CPU load on older PCs.

### Deliverables
- [x] Create and bundle built-in GLSL Fragment Shaders (`assets/shaders/*.frag`) for zero-MB procedural animated backgrounds (Aurora, Warm Bokeh, Light Rays, Deep Ocean, Subtle Particles).
- [x] Integrate `BackgroundLayer` compositor (`hwdec: 'auto-safe'` and `--loop-file=inf` video loop architecture, still images, shaders, and gradients).
- [x] Implement **"Low-Spec / Eco Mode"** toggle & fine-tuning architecture (throttling in-app preview repaints to ~20fps while keeping Projector output at locked 60fps/120fps).
- [x] Implement comprehensive **Settings Architecture** (`AppSettings`, `SettingsController`, `SettingsDialog`) with persistence, overscan control, broadcast endpoints, and typography preferences.

---

## Milestone 5: Native NDI Broadcast Output (`dart:ffi`)
**Goal:** Stream live 1080p60 RGBA video + Alpha transparency over the local network to vMix, OBS, and hardware broadcast switchers.

### Deliverables
- [x] Generate/implement `ndi_bindings.dart` (`dart:ffi`) for `Processing.NDI.Lib` (`x64`/`arm64` across Windows, macOS, Linux).
- [x] Implement `NdiSenderService` with dirty-frame capture (`RepaintBoundary.toImage`), `TransferableTypedData`, and double-buffered native memory pointers (`NDIlib_send_send_video_async_v2`).
- [x] Add NDI configuration panel in Studio UI (Source Name, Resolution, Frame Rate, Full-Screen vs. Transparent Lower-Third Key+Fill mode).

---

## Milestone 6: Cross-Platform Packaging, Trimming & Release Automation
**Goal:** Package ultra-lightweight installers (`~25–30 MB`) for Windows, Linux, and macOS.

### Deliverables
- [ ] Configure release build flags (`--split-debug-info`, tree-shaking icons, stripped native symbols).
- [ ] Set up packaging scripts for:
  - **Windows:** InnoSetup `.exe` / `.msix` installer + portable `.zip`.
  - **Linux:** `.AppImage`, `.deb`, and Flatpak (leveraging system `libmpv`).
  - **macOS:** Universal `.dmg` bundle (`arm64` + `x86_64`).
- [ ] Automated performance benchmark suite verifying `<2ms` FTS5 search and `<150 MB` idle RAM.

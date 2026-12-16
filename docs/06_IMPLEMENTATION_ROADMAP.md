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
- [x] Configure release build flags (`--split-debug-info`, tree-shaking icons, stripped native symbols).
- [x] Set up packaging scripts for:
  - **Windows:** InnoSetup `.exe` / `.msix` installer + portable `.zip`.
  - **Linux:** `.AppImage`, `.deb`, and Flatpak (leveraging system `libmpv`).
  - **macOS:** Universal `.dmg` bundle (`arm64` + `x86_64`).
- [x] Automated performance benchmark suite verifying `<2ms` FTS5 search and `<150 MB` idle RAM.

---

# Phase 2: Studio Customization, Authoring & Workflow Roadmap

## Milestone 7 - Output Typography & Customizable Output Layout Engine

### Deliverables
- [x] Real Output Font Rendering Engine
  - [x] Create branch `milestone/7-output-fonts-and-layout` off `dev` per repository workflow rules
  - [x] Bundle core broadcast fonts (`Cormorant Garamond`, `Inter`, `Space Grotesk`, `JetBrains Mono`) in `pubspec.yaml` and add system-installed font discovery for desktop (`Windows`, `macOS`, `Linux`)
  - [x] Wire `SlideFormattingController.fontFamily` and `AppSettings.defaultFontFamily` through `BroadcastHub` into `VirtualSlideCanvas` so font changes immediately reflect in Live View, Display Output, and NDI Output
  - [x] Extend `LiveBroadcastPacket` (`lib/broadcast/models/broadcast_packet.dart`) to serialize active typography (`fontFamily`, `fontSize`, `isBold`, `isItalic`, `textAlign`, `customTextColor`) over WebSockets to `/overlay` and `/stage`
  - [x] Update `OverlayWebTemplate` and `StageWebTemplate` to dynamically apply the active font family and typography styles in real time

- [x] Unified Broadcast Layout Designer (Live View, Display Output & NDI Output)
  - [x] Define immutable `OutputLayoutConfig` and `ElementBoxSpec` models in `lib/domain/models/` representing the 3 slide regions (`Title / Header`, `Body`, `Footer`) with configurable vertical order, alignment, visibility toggle, flex/height ratios, padding, and relative font scaling
  - [x] Refactor `VirtualSlideCanvas` (`lib/rendering/canvas/virtual_slide_canvas.dart`) to render `header` (Title), `body` (Body), and `footer` (Footer) according to the active `OutputLayoutConfig` instead of a hardcoded column order
  - [x] Build a dedicated **Broadcast Output Layout Designer** screen/modal in `lib/settings/ui/output_layout_designer_dialog.dart` with an interactive 16:9 live preview canvas where users can drag/reorder, align, hide/show, and style Title, Body, and Footer once for **Live View**, **Display Output**, and **NDI Output** simultaneously
  - [x] Persist the shared broadcast layout configuration in `AppSettings` and synchronize updates through `SettingsController` and `BroadcastHub`

- [x] Dedicated Overlay Layout Designer (OBS / Browser Source Lower-Third)
  - [x] Define an independent `OutputLayoutConfig.defaultOverlay` model tailored for transparent lower-third/overlay broadcasts (card position, width/margins, background opacity/blur, accent bar toggle, and Title/Body/Footer arrangement and visibility)
  - [x] Build a dedicated **Overlay Setup Screen / Modal** (`lib/settings/ui/overlay_layout_designer_dialog.dart`) with a real-time transparency checkerboard preview
  - [x] Include `OutputLayoutConfig` in `LiveBroadcastPacket` and update `OverlayWebTemplate` (`lib/broadcast/server/web_templates/overlay_template.dart`) so `/overlay` dynamically rearranges Title, Body, and Footer without requiring browser refreshes
  - [x] Add unit and widget tests verifying font switching and 3-element layout parity across `SanctuaryPreviewCanvas`, `ProjectorOutputView`, `NdiFrameCapturer`, and `/overlay` (`flutter analyze` + `flutter test`)

- [x] Output Layout Presets & Quick Switching
  - [x] Provide standard built-in presets: `standard`, `lyricsCentered`, `scriptureClassic`, `titleBottom`, `defaultOverlay`
  - [x] Provide a quick-switcher launcher in the workspace header (`WorkspaceHeader`) and settings dialog for instant access during live service

---

## Milestone 8 - Custom Background Shader Studio & Media Customization

### Deliverables
- [x] Custom Background Shader Builder & Generator (No-Code & Low-Code)
  - [x] Create branch `milestone/8-shader-studio` off `dev` per repository workflow rules
  - [x] Define `CustomShaderSpec` and parameter uniform schema (`resolution`, `time`, `speed`, `colorPalette`, `noiseScale`, `waveFrequency`, `particleCount`) supporting both procedural algorithm generators (Aurora, Bokeh, God Rays, Ocean Waves, Cosmic Particles) and custom GLSL fragment code input
  - [x] Build the `ProceduralShaderCompiler` & runtime sandboxed fallback pipeline in `lib/rendering/shaders/` to validate and compile user GLSL shader definitions safely with graceful fallback to standard gradients if compilation fails
  - [x] Build a dedicated **Custom Shader Builder Studio** (`lib/studio_ui/components/shaders/shader_builder_dialog.dart`) featuring a live 16:9 interactive real-time preview canvas, curated presets gallery, blank canvas starter, interactive color picker dialog (`ShaderColorPickerDialog`), animation speed/flow sliders, and low-code GLSL editor with snippet insertion
  - [x] Add SQLite persistence for custom user shaders (`custom_shaders` table in `AppDatabase`) allowing operators to save, name, duplicate, edit, and delete their shader creations
  - [x] Integrate custom shaders into the **Media Library Tab** (`lib/studio_ui/components/library/content_library_panel.dart`) with a **"+ New Shader"** action button, enabling 1-click live broadcast activation across Preview, NDI, and Display Output
  - [x] Add unit and widget tests covering custom shader creation, parameter mutation, database persistence, and rendering on `VirtualSlideCanvas` (`flutter analyze` + `flutter test`)

- [x] Shader Parameter Live Tuning & Preset Export/Import
  - [x] Implement live parameter tuning controls so operators can adjust speed, color stops, and particle intensity with instant live preview
  - [x] Support `.zshader` portable JSON export/import so custom shader presets can be easily shared between church tech team members and machines
  - [x] Verify 60fps locked render performance and Low-Spec Eco Mode fallback behavior across Preview, NDI, and secondary Display outputs

---

## Milestone 9 - Service Plan Management (Create, Edit, Save & Load)

### Deliverables
- [x] Service Plan Persistence & Database Schema
  - [x] Create branch `milestone/9-service-plan-management` off `dev` per repository workflow rules
  - [x] Extend `AppDatabase` (`lib/data/database/app_database.dart`) with `service_plans` and `service_plan_items` tables storing service metadata (title, date, notes, updated timestamp) and ordered serialized `PlaylistItem` entries (including custom slide overrides and `VerseAnnotation` lists)
  - [x] Add serialization (`toJson` / `fromJson`) to `ServicePlaylist`, `PlaylistItem`, `ProjectionSlide`, `BackgroundSpec`, and `VerseAnnotation`
  - [x] Implement portable `.zsp` (Zestage Service Plan JSON/ZIP archive) export and import so service plans can be saved to disk or shared across machines

- [x] Create, Edit & Load Service Plan Workflows
  - [x] Update `TopHeaderBar` (`lib/studio_ui/components/navigation/top_header_bar.dart`) and `RunOfShowPanel` (`lib/studio_ui/components/service_plan/run_of_show_panel.dart`) with actions for **New Service Plan**, **Open / Load Service Plan**, **Save / Save As**, **Rename Service**, and **Recent Service Plans**
  - [x] Build a **Service Plan Manager Dialog** (`lib/studio_ui/components/service_plan/service_plan_manager_dialog.dart`) to browse saved service plans in SQLite, duplicate an existing service plan as a template, or import/export `.zsp` files from disk
  - [x] Add drag-and-drop reordering (`ReorderableListView`), item duplication, inline title/subtitle editing, and section dividers inside `RunOfShowPanel`
  - [x] Wire `AppSettings.autoSaveService` to automatically persist changes to the active service plan and restore the last active service plan on studio launch
  - [x] Add unit and widget tests covering service plan creation, editing, reordering, SQLite persistence, and `.zsp` import/export (`flutter analyze` + `flutter test`)

- [x] Service Plan Missing-Asset Check & Self-Contained Bundling
  - [x] Bundle custom slide decks, annotations, and referenced background images/custom shaders directly inside portable `.zsp` archives
  - [x] Perform a pre-flight check when loading a `.zsp` plan on a new PC and prompt to one-click install any referenced Bible translation from the 114-version catalog if not yet pinned offline

---

## Milestone 10 - Built-In Slide & Sermon Notes Studio

### Deliverables
- [x] Structured Slide & Sermon Note Domain Models
  - [x] Create branch `milestone/10-slide-and-sermon-studio` off `dev` per repository workflow rules
  - [x] Research and compare open-source presentation/block-editor patterns in Flutter before implementation per repository rules
  - [x] Extend `ProjectionSlide` and `PlaylistItem` to support multi-slide **Sermon / Presentation Decks**, per-slide layout templates (`Title + Subtitle`, `Heading + Bullet List`, `Scripture Callout`, `Two-Column Comparison`, `Key Quote / Point`), and optional private **Speaker / Sermon Notes** (visible on Stage Monitor and Operator Console, hidden on Audience Output)
  - [x] Add a dedicated `presentations` / `sermon_decks` persistence table in `AppDatabase` so created slide decks can be saved in the Library for reuse across future services

- [x] Comprehensive Slide & Sermon Notes Builder UI
  - [x] Replace the basic `CustomSlideDialog` with a full **Slide & Sermon Notes Studio** (`lib/studio_ui/components/slide_studio/slide_studio_modal.dart`) featuring a left slide-thumbnail strip (add, duplicate, reorder, delete slides), a center 16:9 WYSIWYG slide canvas, and a right inspector panel
  - [x] Implement rich content layout & text formatting controls in the studio: template presets, bulleted/numbered lists, inline emphasis (bold, italic, underline, strikethrough, text color, marker highlight), per-element alignment, and auto-fit vs. manual font sizing
  - [x] Implement per-slide and deck-wide background customization (built-in and custom GLSL shaders, solid/gradient colors, or custom image backgrounds with dimming/blur tint)
  - [x] Add a **Sermon Notes / Smart Paste** editor tab that converts structured sermon outlines (headings, bullet points, and inline scripture references like `John 3:16`) into auto-paginated slides with one click, automatically fetching verse text from `BibleService`
  - [x] Add unit and widget tests for the Slide & Sermon Notes Studio, smart sermon outline pagination, and library/playlist integration (`flutter analyze` + `flutter test`)

- [x] Inline Scripture Auto-Expansion in Sermon Notes
  - [x] Detect scripture references typed inside the Sermon Notes / Slide Builder (e.g., `/verse Rom 8:28` or "Insert Scripture Slide" action)
  - [x] Automatically fetch verse text from the active translation in `BibleService` and insert a formatted Scripture slide into the sermon deck

- [x] Per-Slide Progressive Bullet Reveal / Step Build
  - [x] Support progressive bullet-point reveal on sermon slides so pressing `Next Slide` reveals one point at a time (with optional dimming of previous points) without duplicating slides manually

---

## Milestone 11 - Dynamic Keyboard Shortcuts & Action Binding System

### Deliverables
- [x] Centralized Shortcut Registry & Action Dispatcher
  - [x] Create branch `milestone/11-dynamic-keyboard-shortcuts` off `dev` per repository workflow rules
  - [x] Define a strongly-typed `StudioAction` enum and `ShortcutBinding` model in `lib/core/shortcuts/` covering all studio operations: Slide Navigation (`Next Slide`, `Previous Slide`, `Next Item`, `Previous Item`), Panic Controls (`Blackout`, `Clear Text`, `Freeze`, `Logo`), Formatting (`Bold`, `Italic`, `Underline`, `Highlight Colors 1–4`, `Pastor Spotlight`), Output Toggles (`Projector Live`, `NDI Stream`, `Lower-Third Mode`), and Workspace Actions (`Global Search`, `New Slide / Sermon Deck`, `Save Service Plan`, `Open Settings`)
  - [x] Implement `ShortcutController` (`ChangeNotifier`) managing active bindings, default presets, platform-aware modifier normalization (`Ctrl` on Windows/Linux, `Cmd` on macOS), and JSON persistence in `AppSettings`
  - [x] Ensure focus-safe shortcut dispatching in `StudioShell` so single-key shortcuts (like `B`, `C`, `F`, `L`, `Space`) automatically yield when an operator is typing inside a `TextField` or the Slide Studio editor

- [x] Interactive Keybinding Customization UI & Live Keycap Sync
  - [x] Add a dedicated **Keyboard Shortcuts** tab in `SettingsDialog` (`lib/settings/ui/settings_dialog.dart`) displaying categorized actions, a search/filter bar, a "Press keys to bind..." key-capture recorder, conflict detection warnings, and per-action / global **Reset to Default** buttons
  - [x] Connect `KeyboardShortcutTag` badges across `TopHeaderBar`, `SearchInputField`, `PlaybackControlBar`, and `SlideFormattingToolbar` to `ShortcutController` so customized shortcuts dynamically update their displayed keycap hints throughout the UI
  - [x] Add unit and widget tests for custom keybinding capture, conflict resolution, text-input focus guard, and action invocation (`flutter analyze` + `flutter test`)

---

# Suggested Features (Pending Review)

- [x] Stage Confidence Monitor Sermon Notes & Countdown Timer (Target: Milestone 10)
  - [x] Stream private Speaker / Sermon Notes for the active slide to `/stage` (`http://localhost:7777/stage`) so speakers can view notes alongside current/next slides
  - [x] Add a configurable Sermon / Segment Countdown Timer in the studio console that syncs live to the Stage Confidence Monitor


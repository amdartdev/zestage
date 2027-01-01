# Changelog

All notable changes to **Zestage** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html) with Flutter build numbers (`major.minor.patch+build`).

---

## [Unreleased]

---

## [1.2.0+18] - 2027-01-01

### Added
- **Live Scripture Listener & Real-Time Sermon Transcription (`packages/scripture_listener/`, `lib/core/scripture_listener/`)**:
  - **Zero-Drop Rust Audio Capture (`scripture_listener_native.dll`)**: Lock-free SPSC ring buffer, streaming 48 kHz → 16 kHz resampler, 80 Hz high-pass filter, soft clip-guard, 2.5s VAD segmenter with 500ms overlap, microphone selection, and Windows 10/11 Process Loopback (`VIRTUAL_AUDIO_DEVICE_PROCESS_LOOPBACK`) to capture browser/livestream audio even on Intel SST / Synaptics ISST hardware.
  - **Local & Hybrid Speech Recognition**: Default local **NVIDIA Parakeet-TDT-0.6B-v2 (INT8)** via `sherpa-onnx` running off the UI thread in a background Dart isolate (`0.24x–0.37x` CPU RTF), optional streaming Zipformer EN, on-demand **SpeechModelManager** (keeps core Windows installer ≤ 30 MB), and **Hybrid Deepgram Nova-3 + Automatic Local Failover**.
  - **Preacher-Natural Scripture Detection & Single-Slot Chapter Context**: Recognizes exact references, spoken numbers/ordinals, natural preaching bridge phrases (`"the book of John chapter 3 from verse 12"`), single-chapter books (`"Jude verse 24"`), reversed references, gapped interjections (`"Alright 2 Kings 3 pardon me verse 27"`), bare `<Book> <Chapter>` announcements (emitting an 85% match of verse 1 into a single-slot active chapter context), contextual follow-ups (`"verse 27"`, `"the next verse"`), and indirect Bible quote matching across all 31,102 verses.
  - **Operator Studio Integration**: Dockable **Live Scripture** panel toggled from the header bar with live audio meter, connected audio source picker, **TranscriptStitcher** seam healing, full open-session searchable transcript history with 1-click timestamped copy for sermon notes, confidence-gated **Auto-Project** (default OFF, 90% base threshold, opt-in follow-up auto-project, 3s cooldown, blackout guard), and full-chapter loading into the Cue Deck & Bible Library on Preview / Go Live.
- **CI & Release Native Build Automation**:
  - Updated `.github/workflows/release.yml` to compile `scripture_listener_native.dll` via `cargo build --release` before packaging Windows releases, and added `packages/scripture_listener` static analysis & unit tests to `.github/workflows/ci.yml` and `.github/workflows/release.yml`.

---

## [1.1.4+17] - 2026-12-28

### Fixed
- **Windows Auto-Update Handoff**:
  - Replaced the visible `cmd.exe` batch loop (`tasklist | find`) with a hidden PowerShell updater script (`apply_zestage_update.ps1` using `Get-Process` + `-WindowStyle Hidden`) so automatic updates apply and relaunch Zestage cleanly without leaving a black terminal window open.

---

## [1.1.3+16] - 2026-12-28

### Added
- **Context-Aware `Ctrl+S` / `Cmd+S` Save Shortcut (`ContextualSaveScope`)**:
  - `Ctrl+S` (and custom save shortcut bindings) now saves whichever module or modal editor is active—Presentation Decks in Slide Studio, Songs in Song Editor, Shader Presets in Shader Builder, or Broadcast/OBS Lower-Third Layouts—falling back to saving the active Service Plan when no editor is open.
- **Automated GitHub Actions CI, Release & Docs Triggers**:
  - Added automatic PR CI checks (`.github/workflows/ci.yml`), automatic Windows Release builds when a new `pubspec.yaml` version is merged into `master` (`.github/workflows/release.yml`), and automatic GitHub Pages docs deployment on every merge to `master` (`.github/workflows/deploy-docs.yml`).

---

## [1.1.2+15] - 2026-12-27

### Added
- **User-Consented Auto-Update Notifier & Automated Installer (`lib/core/updates/`)**:
  - Added silent background GitHub Releases update checks on startup (church-safe: skipped when offline or when Projector/NDI outputs are live, with an opt-out toggle in **Settings → License & About**).
  - Added `UpdateAvailableDialog` showing version diff, release notes, live download progress, and explicit user choices (**Download & Install**, **Remind Me Later**, **Skip Version**).
  - Automated download, **SHA-256 verification against `SHA256SUMS.txt`**, and detached Windows self-update handoff supporting both silent installer (`/SILENT /DIR=...`) and portable mode (`portable.dat` ZIP extraction) with automatic relaunch.
  - Added manual **Check for Updates** controls in **Settings → License & About** and Quick Jump (`Ctrl+K`).

---

## [1.1.1+14] - 2026-12-27

### Added
- **OBS Lower-Third WebGL Procedural Shaders**:
  - Added `/media/shader/<preset>` endpoint on `LocalBroadcastServer` serving all 9 bundled GLSL presets converted to WebGL 1, and wired `plateShader` metadata into `SLIDE_UPDATE` and `LAYOUT_UPDATE` packets so lower-third shader plates render live in OBS Browser Source (`/overlay`) with Freeze pause and CSS gradient fallback.
- **Perpetual License Checkout, Dev/Live Isolation & Evaluation-Period Purchase Flow**:
  - Added isolated Paystack NGN checkout & automatic offline Ed25519 fulfillment service (`services/license_checkout`) with Multi-Campus flat per-campus pricing, safe dev/test vs. production/live switching (`LicenseConfig`), and updated docs `/license` call-to-action.
  - Added non-intrusive **Buy License** entry points during the 40-day evaluation period in `StudioWorkspaceRail`, `StatusTelemetryBar`, and Quick Jump (`Ctrl+K`) (automatically hidden once licensed), adaptive `EvaluationReminderDialog` copy, and deep-linkable **Settings → License & About**.
  - Added offline-preserving license revocation (`revoked_licenses.dart` SHA-256 hashes, Paystack `refund.processed` webhook, `POST /v1/revoke`, and `sync-revocations.mjs`).

### Fixed
- **OBS `/overlay` & NDI Lower-Third Parity with Secondary Feed**:
  - Added automatic text-to-region downscaling (`fitElementToBox` / `fitAllRegions`) in `/overlay` so long verses and lyrics fit without clipping, matching Secondary Feed's `FittedBox(fit: BoxFit.scaleDown)`.
  - Fixed **Freeze** hiding `/overlay` (now holds the frozen slide cleanly), replaced the hardcoded `LIVE` badge and `'ZESTAGE'` fallback header with the lime accent bar, hid empty header/footer regions from plate bounds, disabled blur/shadow when `cardBackgroundOpacity` is `0`, and added progressive bullet reveal and template parity.
  - Enabled continuous NDI capture for animated lower-third shader plates in `NdiFrameCapturer`.
- **Amplified (AMP) & Square-Bracketed Bible Text**:
  - Scoped `ChordParser.stripChords` strictly to `SlideCategory.song` across Projector, Program Preview, Secondary Feed, OBS `/overlay`, OBS Markdown/Pango, Stage Confidence Monitor, Cue Cards, and Live Word Emphasis so `[...]` text in Bible versions like AMP is always preserved.

---

## [1.1.0+13] - 2026-12-21

### Added
- **Modular Cue Editor (`packages/cue_editor`)**:
  - Extracted a zero-coupled, reusable cue editor package with `CueDocument`, `CueBlock`, `CueTextSpan`, attributed text editing, inline emphasis toolbar, color picker, and eyedropper.
  - Integrated live Cue Deck editing for Songs and Presentation Decks with automatic sync back to the local Library database and Service Plan items.
  - Added reusable `StudioOperationAlertDialog` confirmation guard before unlocking read-only Bible cue blocks for cue-only edits.
  - Added inline "Add Stanza" controls for Songs and layout-picker "Add Slide · Choose Layout" cards for Presentation Decks directly inside Cue Deck.
- **Lower-Third Plate Customization & New Shader Presets**:
  - Added customizable lower-third plate backgrounds supporting solid colors, managed images, and procedural GLSL shaders across Preview, NDI, and OBS Browser Source (`/overlay`).
  - Added new built-in procedural shader presets (`stained_glass`, `sanctuary_sunburst`, `worship_silk`, `candlelit_haze`).
- **Configurable Broadcast Feed Host**:
  - Added configurable broadcast host selection with automatic LAN IP detection for sharing `/stage`, `/overlay`, and `/overlay.md` endpoints across local network devices.

### Changed
- **Presentation Deck Output Fidelity**:
  - Presentation deck slides now preserve their own per-slide `BackgroundSpec` and native Slide Studio layout (`OutputLayoutConfig.standard` + `SlideTemplate`) across all main outputs (Program Preview, Projector Output, and Fullscreen NDI) instead of inheriting the global library background or Song/Bible output layout.
  - Global background changes (`BroadcastHub.setBackground`) no longer clobber an active live deck slide, and Freeze snapshots retain the deck slide's background and layout.
  - Continuous NDI animated-background capture now inspects `projectedSlide.background.type` so animated deck slides stream smoothly even when the global library backdrop is static.
  - Newly added deck slides in Cue Deck inherit the deck's `defaultBackground`, and decks saved in Slide Studio immediately sync live changes to `BroadcastHub`.

### Fixed
- **Slide Studio Thumbnail Hover Stutter & App Hang**:
  - Fixed an infinite hover-resize oscillation loop in `SlideStudioModal` caused by swapping the ~40–48px `PopupMenuButton` with 17px hover icons inside the parent state.
  - Extracted `_SlideThumbnailCard` with local hover state, a fixed `24px` header row, constant `1.5px` border width, static `holdBackground: true` thumbnail previews inside `RepaintBoundary` widgets, and scoped drag handles (`ReorderableDragStartListener` on the index badge + `ReorderableDelayedDragStartListener` on the card).
- **Slide Studio Header Overflow**:
  - Fixed a `RenderFlex` right-overflow on the `Open Deck` dropdown in embedded Slide Studio when saved deck titles exceed the dropdown width.
- **Cue Deck Deck-Slide Cards**:
  - Fixed duplicate bullet text rendering on `Heading + Bullet List` deck slides in Cue Deck (no longer renders raw `slide.body` above `slide.bullets`).
  - Fixed missing template badges on deck slides created in Slide Studio (`SlideCategory.custom` slides inside a presentation deck now consistently display their `SlideTemplate` badge).

---

## [1.0.0+12] - 2026-12-18

### Added
- **Offline Evaluation Licensing**:
  - Implemented offline Ed25519 WinRAR-style evaluation licensing, evaluation reminder prompts, and added project `LICENSE`.
- **Accessibility & OBS Markdown Release Archive**:
  - Finalized accessibility coverage across studio controls and bundled the OBS Markdown reader script in the release archive.
- **Documentation & Community Tooling**:
  - Rewrote `README.md` storefront and launched the Jaspr end-user documentation site with GitHub Pages deployment (`deploy-docs.yml`).
  - Added `CONTRIBUTING.md`, pull request template, and structured GitHub issue forms.
- **Automated Release Pipeline**:
  - Added GitHub Actions Windows release workflow (`release.yml`) and vendored `bible_json_db` for reproducible offline builds.

### Changed
- **Flutter 3.50 Upgrade**:
  - Migrated `package:flutter/material.dart` imports to `material_ui` and upgraded `screen_retriever` for Flutter 3.50 compatibility.

---

## [1.0.0-rc.2+11] - 2026-12-14

### Fixed
- **Test Stabilization & Responsive Layouts**:
  - Stabilized the RC.1 unit and widget test suite and resolved responsive layout edge cases across narrow and wide studio window sizes.

---

## [1.0.0-rc.1+10] - 2026-12-14

### Added
- **Windows Global Background Hotkeys**:
  - Added configurable Windows system-wide background keyboard shortcuts (`WindowsGlobalHotkeys`) so operators can trigger live cues and panic modes even when Zestage does not have OS window focus.

---

## [1.0.0-rc.1+9] - 2026-12-14

### Added
- **Slide & Sermon Notes Studio (Milestone 10 Polish)**:
  - Polished 3-column WYSIWYG Slide Studio with layout templates (`Title + Subtitle`, `Heading + Bullet List`, `Scripture Callout`, `Two-Column Comparison`, `Key Quote / Point`, `Blank Canvas`), progressive bullet reveal stepper, per-slide backgrounds and dim scrim, Undo/Redo history, `.zdeck` import/export, and Sermon Smart Paste live preview.
- **Dynamic Keyboard Shortcuts & Hardware Macros (Milestone 11 Polish)**:
  - Polished customizable shortcut bindings, conflict resolution UI, live `F1`/`?` keyboard shortcuts cheat sheet, and panic-shortcut focus retention.
  - Restored Windows scan-code support for Deckboard and hardware macro pads.
- **Universal Songs Module & Offline-First Songbook Catalog**:
  - Added universal song/collection importers, open `.zsongs` archive format, responsive Song Editor dialog, and collection CRUD management.
  - Added offline-first Songbook Catalog with custom feeds, bulk import, and OpenSongBook integration.
- **Stage Confidence Monitor Upgrade**:
  - Added live private speaker notes editing synced exclusively over `/ws/stage`.
  - Added synchronized stage clock and countdown/stopwatch/count-to-time timer with overtime handling and booth alerts.
- **Output Layout Templates & Auto-Switching**:
  - Added saved output layout templates, a micro-animated floating templates drawer, category-aware preview loading, song stanza title mapping, configurable song footer format, and automatic Broadcast/Overlay layout switching for Song vs. Bible slides.
- **OBS & Live Markdown Output Feeds**:
  - Added opt-in live Markdown HTTP endpoint (`/overlay.md`) alongside file-based output.
  - Added Pango markup export for live text decorations and emphasis annotations.
  - Added support for third-party OBS text sources in the OBS Markdown reader script.

### Changed
- **Studio UI Component Architecture**:
  - Extracted reusable studio primitives (`BroadcastHeaderBar`, `StudioCard`, `StudioDropdown`, `StudioTextInputDialog`, `SongChordControlsBar`), unified toasts via `StudioToastOverlay.show`, adopted `sizer` responsive sizing, pruned legacy files, and introduced a shared studio test harness.

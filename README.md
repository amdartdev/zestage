# Zestage

**Lightweight, cross-platform worship and live presentation studio — built in Flutter & Dart for Windows, Linux, and macOS.**

Zestage is designed for church media booths, worship teams, and live speakers running on anything from a modern production rig to an older 4 GB sanctuary laptop. It combines instant offline Bible and songbook search, live interactive scripture highlighting, a built-in Slide & Sermon Notes Studio, multi-monitor projection, OBS/NDI broadcast outputs, and a Stage Confidence Monitor in a sub-15 MB Windows package.

---

## Highlights

- **Instant Offline Bible & Songbook Search** — Shorthand scripture lookup (`jn 3 16`, `1 cor 13:4-7`), 114+ Bible catalog translations across 40 locales, and sub-2 ms full-text lyric search powered by SQLite FTS5.
- **Live Interactive Scripture Emphasis** — Select any word or phrase on a live Bible slide to apply rounded marker highlights, color emphasis, bold/italic, or Pastor Spotlight dimming in real time.
- **Universal Songbook Importer & Catalog** — Import ChordPro (`.cho`/`.pro`), OpenLyrics (`.xml`), SongSelect/Text (`.txt`/`.usr`), OpenLP (`.sqlite`), `.zip`, `.zsongs`, and legacy `.vpc` archives, or install starter hymnals and custom church feeds from **Songs → Catalog**.
- **Built-In Slide & Sermon Notes Studio** — Paste sermon outlines with Smart Paste, auto-expand inline `/verse` references, step through progressive bullet reveals, and share portable `.zdeck` bundles.
- **Broadcast-Ready Outputs** — Multi-monitor borderless projector output, OBS Browser Source (`/overlay`), tagged Markdown file/HTTP feed (`zestage_markdown.lua`), native NDI RGBA+Alpha streaming, and GPU fragment shader backgrounds.
- **Stage Confidence Monitor** — Browser/tablet stage display (`/stage?mode=pulpit|musician|timer`) with private speaker notes, countdown/stopwatch/count-to-time timers, and booth alerts.
- **Customizable & Global Shortcuts** — Rebindable studio shortcuts plus optional Windows background hotkeys for Stream Deck and Deckboard workflows.

---

## Quick Start (Windows)

1. Download the latest **`ZestageSetup-*-x64.exe`** installer (or **`Zestage-*-windows-portable.zip`** for USB / portable use) from [GitHub Releases](https://github.com/amdartdev/zestage/releases).
2. Launch **Zestage Studio** and connect your secondary projector or OBS output.
3. Open **Library → Bibles** to install your preferred Bible translations and **Songs → Catalog** for public-domain starter hymnals.
4. Click any verse, song stanza, or slide to preview, then take it **Live**.

---

## End-User Documentation (Jaspr Docs Site)

Read the full operator manual online at **[amdartdev.github.io/zestage](https://amdartdev.github.io/zestage/)**, or preview it locally from [`website/`](./website) (built with [Jaspr](https://jaspr.site) + `jaspr_content` in pure Dart):

```bash
cd website
dart pub get
dart pub global run jaspr_cli:jaspr serve   # local preview
dart pub global run jaspr_cli:jaspr build   # static HTML/CSS output for GitHub Pages
```

### Operator Guides Covered
- **Getting Started:** Installation, portable mode, projector setup, and 5-minute Sunday quickstart
- **Bibles & Live Emphasis:** Shorthand search, multi-verse batching, live highlights, and Pastor Spotlight
- **Songs & Songbooks:** Importing songbooks, chord transposition, Songbook Catalog, and custom feeds
- **Service Plans & Slide Studio:** Run-of-show management, `.zsp`/`.zdeck` bundles, Smart Paste, and progressive reveals
- **Broadcast, OBS, NDI & Stage Monitor:** Multi-monitor layouts, OBS Browser Source & Lua Markdown reader, NDI, and `/stage` confidence views
- **Shortcuts & Deckboard:** Studio keybindings and Windows background global hotkeys

---

## Building From Source

### Prerequisites
- Flutter SDK (Dart 3.13+)
- Windows 10/11 with Visual Studio Build Tools (for Windows desktop builds)

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

To build the Windows release installer and portable ZIP:

```powershell
.\packaging\windows\build_windows_release.ps1
```

---

## Engineering & Integration Documentation (`docs/`)

- [01 — Product Vision & Requirements](./docs/01_PRODUCT_VISION_AND_REQUIREMENTS.md)
- [02 — System Architecture & Technology Stack](./docs/02_SYSTEM_ARCHITECTURE_AND_STACK.md)
- [03 — Slide Rendering & Live Scripture Annotation Spec](./docs/03_SLIDE_RENDERING_AND_LIVE_ANNOTATION_SPEC.md)
- [04 — Data Engine (SQLite FTS5) & Legacy `.vpc` Compatibility](./docs/04_DATA_ENGINE_AND_VPC_COMPATIBILITY.md)
- [05 — Broadcast, Multi-Monitor, & Native NDI Specification](./docs/05_BROADCAST_MULTIMONITOR_AND_NDI_SPEC.md)
- [06 — Implementation Roadmap & Milestones](./docs/06_IMPLEMENTATION_ROADMAP.md)
- [Coding Conventions](./docs/CODING_CONVENTIONS.md)
- [Markdown Text Output Guide](./docs/MARKDOWN_TEXT_OUTPUT.md) & [OBS Markdown Reader](./docs/OBS_MARKDOWN_READER.md)
- [Songbook Catalog & Custom Feeds Spec](./docs/SONGBOOK_CATALOG_AND_FEEDS.md)

---

## License & Support

Zestage follows a church-friendly **perpetual evaluation (WinRAR-style)** model under the [Zestage License](./LICENSE):

- **40-day silent evaluation** with 100% of features unlocked and zero watermarks.
- After 40 days, a single dismissible reminder appears once on startup—never during live projection.
- [Purchase a one-time license](https://amdartdev.github.io/zestage/license/) and receive a signed key by email after payment is confirmed. Activate offline in **Settings → License & About** by pasting your `ZESTAGE-LIC1...` key or loading the attached `.zlic` file.


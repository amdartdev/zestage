# System Architecture & Technology Stack

> [!NOTE]
> **Placeholder Codename:** All package references below use `vidpsalm` as a placeholder identifier. See `lib/core/config/app_branding.dart` for centralized brand configuration.

---

## 1. Pure Flutter & Dart Technology Stack

Every subsystem in the application is implemented in pure **Dart 3.x** and **Flutter Desktop** targeting **Windows (`x64`/`arm64`)**, **Linux (`x64`/`arm64`)**, and **macOS (`universal`)**.

| Subsystem | Package / Technology | Purpose & Rationale |
| :--- | :--- | :--- |
| **UI & Rendering Engine** | Flutter (Impeller / Skia) + Custom GLSL `FragmentProgram` | Hardware-accelerated UI, custom `CustomPainter` vector text, and procedural GPU shader backgrounds. |
| **State Management** | `flutter_riverpod` (or `signals`) | Fine-grained reactive state updates so changing a single word highlight only rebuilds the active text layer. |
| **Database & Search** | `sqlite3` + `sqlite3_flutter_libs` (SQLite FTS5) | Direct C FFI binding to SQLite3 with Full-Text Search (`FTS5`). Zero ORM bloat, `<2ms` query speed, minimal RAM. |
| **Video Engine** | `media_kit` + `media_kit_video` + `media_kit_libs_video` | Native `libmpv` binding with hardware decoding (`DXVA2`/`D3D11VA`/`VAAPI`/`VideoToolbox`) and seamless `--loop-file=inf`. |
| **Multi-Window & Display** | `desktop_multi_window` + `window_manager` + `screen_retriever` | Enumerates physical monitors/projectors and spawns borderless fullscreen output windows on target displays. |
| **Local Broadcast Server** | `shelf` + `shelf_web_socket` + `shelf_static` | Embedded Dart HTTP/WebSocket server for OBS Browser Sources, Stage Views, and inter-window state sync. |
| **Pro Broadcast (NDI)** | `dart:ffi` + `ffi` (`Processing.NDI.Lib`) | Direct native C FFI binding to the NDI SDK for 60fps RGBA+Alpha network video streaming. |
| **Archive & Legacy Formats** | `archive` + `xml` | Decompresses legacy VideoPsalm `.vpc` (ZIP) files in background Isolates and parses OpenLyrics XML. |

---

## 2. Multi-Process / Multi-Isolate Architecture

Because Flutter Desktop's `desktop_multi_window` runs secondary OS windows in their own Flutter Engine instance, we design the application around a **Hub-and-Receiver Broadcast Architecture**.

```mermaid
flowchart TB
    subgraph MainWindow["Main Operator Window (Primary Flutter Engine)"]
        StudioUI["Producer Studio UI<br/>(Search, Schedule, Verse Highlighter)"]
        StateStore["PresentationController<br/>(Authoritative Live Slide State)"]
        LocalPreview["In-App Preview Canvas<br/>(Interactive Selection Enabled)"]
        BroadcastHub["BroadcastHub<br/>(IPC + WebSocket Server :7777)"]
        DbIsolate["Database & Importer Isolate<br/>(SQLite FTS5 + .vpc Parser)"]
        NdiIsolate["NDI Native Sender Isolate<br/>(dart:ffi Double-Buffered RGBA)"]
    end

    subgraph ProjectorWindow["Secondary Projector Window (Monitor 2 Engine)"]
        ProjReceiver["IPC / WebSocket Client"]
        ProjCanvas["SlideCanvas Widget<br/>(Fullscreen 60fps Hardware Render)"]
    end

    subgraph ExternalOutputs["Network & Stream Outputs"]
        ObsBrowser["OBS Browser Source<br/>(http://localhost:7777/overlay)"]
        StageTablet["Stage Monitor (Monitor 3 / iPad)<br/>(http://localhost:7777/stage)"]
        NdiReceiver["OBS / vMix / ATEM Switcher<br/>(NDI RGBA + Alpha Stream)"]
    end

    StudioUI <--> DbIsolate
    StudioUI --> StateStore
    StateStore --> LocalPreview
    StateStore --> BroadcastHub
    BroadcastHub -->|MethodChannel IPC / Local WS| ProjReceiver
    ProjReceiver --> ProjCanvas
    BroadcastHub -->|WebSocket JSON Delta| ObsBrowser
    BroadcastHub -->|WebSocket JSON Delta| StageTablet
    LocalPreview -.->|Dirty-Frame RGBA Pointer| NdiIsolate
    NdiIsolate -->|NDIlib_send_send_video_async_v2| NdiReceiver
```

### Why This Architecture Wins
1. **Zero Serialization Cost for Text/Annotation Changes:** When the operator selects a phrase in a Bible verse and clicks "Gold Marker Highlight", the `PresentationState` emits a compact `< 200 byte` JSON delta over `BroadcastHub`. The Projector Window, OBS Overlay, and Stage Monitor all update on the very next frame (< 4ms latency).
2. **Fault Isolation:** Even if an external tablet disconnects or a huge `.vpc` archive is being imported in `DbIsolate`, the Projector Window continues rendering at a locked 60fps.

---

## 3. Repository & Directory Structure

```text
vidpsalm/
├── assets/
│   ├── shaders/                  # Built-in GLSL fragment shaders (.frag)
│   │   ├── aurora_flow.frag
│   │   ├── warm_bokeh.frag
│   │   └── subtle_rays.frag
│   ├── web_overlays/             # Lightweight HTML/Canvas templates served for OBS/Stage
│   └── sample_data/              # Default public-domain Bible (KJV) & sample songs
├── docs/                         # Engineering & architecture documentation
├── lib/
│   ├── main.dart                 # Entry point (routes Main Window vs Secondary Projector Window)
│   ├── core/
│   │   ├── config/
│   │   │   └── app_branding.dart # Centralized placeholder name ("VidPsalm") -> future "Kēryx"
│   │   ├── theme/                # Sleek dark-mode producer studio theme & design tokens
│   │   └── utils/                # Performance timers, platform helpers
│   ├── domain/
│   │   ├── models/
│   │   │   ├── projection_slide.dart     # Normalized slide payload (Header, Body, Footer, Chords)
│   │   │   ├── verse_annotation.dart     # Live interactive span formatting model
│   │   │   ├── slide_style.dart          # Virtual 10000x10000 rects, typography, transitions
│   │   │   ├── song_models.dart          # SongBook, Song, SongVerse, ChordRun
│   │   │   └── bible_models.dart         # BibleTranslation, BibleBook, BibleVerse
│   ├── data/
│   │   ├── database/
│   │   │   ├── app_database.dart         # SQLite3 FFI initialization & migrations
│   │   │   ├── fts_search_repository.dart# <2ms FTS5 queries for songs & scripture
│   │   └── importers/
│   │       ├── vpc_importer.dart         # Legacy VideoPsalm (.vpc / .json) parser
│   │       └── openlyrics_importer.dart  # OpenLyrics XML & ChordPro parsers
│   ├── rendering/
│   │   ├── canvas/
│   │   │   ├── virtual_slide_canvas.dart # 10000x10000 normalized coordinate compositor
│   │   │   ├── background_layer.dart     # MediaKit video + GLSL Shader + Image renderer
│   │   │   └── outlined_text_painter.dart# Vector stroke, shadow, chords, & rounded highlights
│   │   └── shaders/
│   │       └── shader_registry.dart      # Compiles and caches FragmentPrograms
│   ├── broadcast/
│   │   ├── broadcast_hub.dart            # Central dispatcher (IPC + WebSocket server)
│   │   ├── display_manager.dart          # Multi-monitor detection & projector window lifecycle
│   │   └── ndi/
│   │       ├── ndi_bindings.dart         # dart:ffi bindings to Processing.NDI.Lib
│   │       └── ndi_sender_service.dart   # Double-buffered RGBA frame capture & async send
│   └── studio_ui/
│       ├── studio_shell.dart             # Main 3-pane dockable producer layout
│       ├── library_panel/                # Instant search bar, Bible navigator, Songbook browser
│       ├── schedule_panel/               # Service order / playlist queue
│       ├── slide_grid_panel/             # Stanza/verse cards for the active Song or Chapter
│       └── live_monitor_panel/
│           ├── interactive_verse_preview.dart # Select-and-format live Bible text controller
│           └── quick_format_toolbar.dart      # Floating highlight/color/spotlight popover
└── test/                         # Unit & widget tests (parsers, FTS5 search, text slicing)
```

---

## 4. Low-End PC Performance Rules ("The Potato PC Guarantee")

To guarantee smooth 60fps performance on older laptops (4GB RAM, dual-core CPU, integrated Intel HD graphics):

1. **Strict `RepaintBoundary` Isolation:**
   * The `BackgroundLayer` and the `TextOverlayLayer` inside `VirtualSlideCanvas` **must** live in separate `RepaintBoundary` widgets.
   * When a video or shader animates in the background, Flutter **never** re-layouts or re-rasterizes the `OutlinedTextPainter` GPU texture unless the text or live highlight annotation actually changes.
2. **Hardware Video Decoding by Default:**
   * Initialize `media_kit` players with `hwdec: 'auto-safe'` and `--loop-file=inf`.
3. **Eco Preview Mode:**
   * Provide a `LowSpecEcoMode` setting in `StudioSettings`:
     * When `false` (default on dedicated GPUs): Both Preview and Projector render live 60fps backgrounds.
     * When `true` (for older integrated GPUs): The Operator Preview renders a lightweight CSS/gradient or 1fps poster frame behind the interactive text layer, while the Projector Window renders the full 60fps video/shader.
4. **Zero-Allocation Search & Scrolling:**
   * Never load all songs or Bible chapters into Dart `List` objects in memory.
   * Use SQLite `LIMIT 50` windowing + `ListView.builder` so RAM usage remains flat whether the user has 1 Bible or 50 Bibles installed.

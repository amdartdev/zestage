# Test Readiness Report: Milestone 10 — Built-In Slide & Sermon Notes Studio

**Status**: READY FOR VERIFICATION  
**Target Branch**: `milestone/10-slide-and-sermon-studio`  
**Test Suite Directory**: `test/`  
**Author**: Test Writer (`test_writer_m10`)  
**Date**: 2026-11-04  

---

## 1. Feature Coverage Matrix (4-Tier Architecture)

| # | Feature | Requirements Source | Tier 1 (Happy Path) | Tier 2 (Boundary & Edges) | Tier 3 (Cross-Module Interactions) | Tier 4 (E2E Scenarios) | Test File |
|---|---------|---------------------|:-------------------:|:-------------------------:|:----------------------------------:|:----------------------:|-----------|
| **F1** | SlideTemplate & ProjectionSlide Extensions | R1 | ✓ (6 templates, defaults) | ✓ (missing fields fallback, empty lists) | ✓ (LiveBroadcastPacket sync) | ✓ (Full sermon deck) | `test/slide_studio_models_test.dart` |
| **F2** | PresentationDeck Domain Model | R1 | ✓ (create, copyWith) | ✓ (serialization roundtrips, ID generation) | ✓ (PlaylistItem conversion) | ✓ (E2E workflow) | `test/slide_studio_models_test.dart` |
| **F3** | .zdeck Portable Bundle Format | R1 | ✓ (export, import) | ✓ (corrupt zip, missing manifest, checksums) | ✓ (media extraction & disk path remapping) | ✓ (Portable presentation exchange) | `test/slide_studio_models_test.dart` |
| **F4** | SQLite Presentations Persistence | R1 | ✓ (upsert, list, get) | ✓ (cascade deletes, conflict updates, query filters) | ✓ (LibraryRepository integration) | ✓ (Save from modal to SQLite) | `test/slide_studio_models_test.dart` |
| **F5** | Sermon Notes & Outline Parser | R2 | ✓ (headings, bullets, dividers) | ✓ (auto-pagination >5 bullets, empty input) | ✓ (two-column, key-quote) | ✓ (Smart Paste paste-to-slides) | `test/sermon_notes_parser_test.dart` |
| **F6** | Inline Scripture Auto-Expansion | R3 | ✓ (/verse Rom 8:28, John 3:16) | ✓ (multi-verse ranges, unresolvable references) | ✓ (BibleService.queryReference lookup) | ✓ (Auto scripture expansion) | `test/sermon_notes_parser_test.dart` |
| **F7** | Progressive Bullet Reveal Stepper | R4 | ✓ (visibleStep stepping, totalSteps) | ✓ (dimming boundaries, isProgressiveRevealActive) | ✓ (LiveBroadcastPacket visibleStep sync) | ✓ (Live presentation step scrubber) | `test/slide_studio_modal_test.dart` |
| **F8** | Stage Confidence Monitor Streaming | R5 | ✓ (LiveBroadcastPacket slideUpdate) | ✓ (backward compatibility, legacy packet hydration) | ✓ (Audience canvas privacy verification) | ✓ (Stage monitor private notes) | `test/stage_timer_broadcast_test.dart` |
| **F9** | Segment Countdown Timer Sync | R5 | ✓ (StageTimerState defaults) | ✓ (Normal -> Warning -> Critical -> Overtime) | ✓ (BroadcastPacketType.timerUpdate serialization) | ✓ (Stage countdown sync) | `test/stage_timer_broadcast_test.dart` |
| **F10**| SlideStudioModal 3-Column Workstation | R2 | ✓ (thumbnail strip, canvas, inspector) | ✓ (add, duplicate, delete slides, reorder) | ✓ (template chips, textfields, speaker notes) | ✓ (Complete pastor sermon creation) | `test/slide_studio_modal_test.dart` |

---

## 2. Test Suites Summary

### 2.1 `test/slide_studio_models_test.dart` (Tier 1 & Tier 2)
- **SlideTemplate Enum**: Validates all 6 templates (`titleSubtitle`, `headingBullets`, `scriptureCallout`, `twoColumn`, `keyQuote`, `blankCanvas`), uniqueness of IDs, display names, icons, descriptions, and `fromId` fallback logic.
- **ProjectionSlide Extensions**: Validates new fields (`template`, `subHeader`, `secondaryBody`, `speakerNotes`, `bullets`, `visibleStep`, `totalSteps`, `isProgressiveReveal`), computed getters (`hasBullets`, `isProgressiveRevealActive`, `isFullyRevealed`), `copyWith`, and backward-compatible `fromJson`.
- **PlaylistItem Extensions**: Validates `presentationDeckId`, `PlaylistItem.fromPresentationDeck`, formatted subtitle with speaker and slide count, and JSON serialization.
- **PresentationDeck Model**: Validates creation, copyWith, `toPlaylistItem`, and JSON roundtrip serialization.
- **PresentationBundleService (.zdeck)**: Validates export to ZIP archive with `deck.json` manifest, media bundling with SHA-256 hashes, extraction, path remapping, copy mode (`asCopy`), and `FormatException` error handling.
- **AppDatabase Persistence**: Validates SQLite operations using `AppDatabase.inMemory()`: `upsertPresentation`, `listPresentations` (with query filtering), `getPresentationById`, `deletePresentation` (with cascade delete on slides), and `duplicatePresentation`.

### 2.2 `test/sermon_notes_parser_test.dart` (Tier 1 & Tier 2)
- **Outline Grammar**: Validates `# Title`, `## Headings`, `POINT 1:`, `I. Roman numerals`, dash/asterisk/bullet/numbered lists, and explicit `---` dividers.
- **Two-Column & Quote Syntaxes**: Validates `Left || Right` two-column comparison layouts and `> "Quote" - Author` key quote slides.
- **Auto-Pagination**: Validates slides with ≤5 bullets remain single slides, while >5 bullets auto-paginate into `Part 1`, `Part 2`, `Part 3` chunks.
- **Scripture Auto-Expansion**: Validates `/verse Rom 8:28` and `/verse John 3:16-17` expansion into `SlideTemplate.scriptureCallout` slides with verse text, references, and translation footers.
- **Inline Scripture & Speaker Notes**: Validates standalone citations (e.g., `John 3:16`), bracketed citations (`[John 3:16]`), inline bullet references, and extraction of `[Note: ...]`, `> Note: ...`, and `Speaker Note: ...`.
- **Robustness & Fallbacks**: Validates empty input handling, unresolvable scripture reference fallbacks, and outline parsing without explicit headings.

### 2.3 `test/stage_timer_broadcast_test.dart` (Tier 1, Tier 2 & Tier 3)
- **LiveBroadcastPacket M10 Fields**: Validates serialization and deserialization of `speakerNotes`, `template`, `visibleStep`, `totalSteps`, `bullets`, and `isProgressiveReveal`.
- **Backward Compatibility**: Validates legacy packet JSON without M10 fields deserializes with safe default values.
- **StageTimerState**: Validates duration, remaining time, running state, and dynamic thresholds:
  - Normal running (>300s)
  - Warning amber state (61s–300s)
  - Critical pulsing red state (1s–60s)
  - Overtime state (≤0s)
- **Timer Wire Protocol**: Validates `BroadcastPacketType.timerUpdate` (`TIMER_UPDATE`) packet serialization and roundtrip deserialization.
- **Audience Canvas Privacy**: Widget test on `VirtualSlideCanvas` verifying that audience output displays only `header`, `body`, and `footer` and strictly withholds `speakerNotes`.

### 2.4 `test/slide_studio_modal_test.dart` (Tier 3 & Tier 4)
- **3-Column Workstation Layout**: Verifies header, left thumbnail strip (`ReorderableListView`), center 16:9 WYSIWYG canvas, right inspector, and footer.
- **Thumbnail Strip Operations**: Verifies adding slides, duplicating slides, deleting slides, and slide selection switching inspector content.
- **Inspector Panel Mutations**: Verifies template selection via ChoiceChips, header/body editing, speaker notes editing, and progressive reveal toggle.
- **Smart Paste Tab**: Verifies pasting markdown sermon outlines, triggering automatic slide generation, auto-pagination, and auto scripture expansion.
- **Progressive Reveal Stepper**: Verifies scrubber chevrons increment and decrement `visibleStep` with dimming of previous bullets.
- **Tier 4 Application Scenario**: Full Sunday sermon workflow covering title entry, Smart Paste parsing, WYSIWYG editing, saving to SQLite library, and adding to the live service plan playlist.

---

## 3. Verification Method

To execute and verify the Milestone 10 test suite:

```powershell
# Run the 4 Milestone 10 test suites
& 'C:\frameworks\flutter\bin\cache\dart-sdk\bin\dart.exe' --packages='C:\frameworks\flutter\packages\flutter_tools\.dart_tool\package_config.json' 'C:\frameworks\flutter\bin\cache\flutter_tools.snapshot' test test/slide_studio_models_test.dart test/sermon_notes_parser_test.dart test/stage_timer_broadcast_test.dart test/slide_studio_modal_test.dart
```

**Quality Gate Criteria**:
- 100% tests passing across all 4 suites.
- 0 analyzer errors and 0 warnings.
- Branch remains isolated on `milestone/10-slide-and-sermon-studio`.

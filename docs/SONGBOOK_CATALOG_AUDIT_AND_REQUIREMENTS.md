# Songbook Catalog & Custom Feeds — Audit Report & Engineering Requirements

> **Branch**: `feature/songbook-catalog-and-feeds` (off `dev` `aa95102`)
> **Scope**: End-to-end audit of backend offline-first architecture, security, UI reusability, accessibility, documentation accuracy, and test coverage, plus the engineering specification for **Bulk / Full-Collection Songbook Import**.

---

## 1. Executive Summary

The initial Songbook Catalog & Custom Feeds implementation establishes the core manifest schema (`zestage.catalog.v1`), bundled starter hymnals (`assets/songs/`), SHA-256 verification, and 2-tab catalog dialog. However, our multi-angle audit surfaced:

- **3 Critical backend defects** (installed catalog songbooks saved as `"My Songs"`/`MY`; path traversal on unsanitized `entry.id`; cross-scheme `https://` → `file://`/`asset://` URL injection).
- **3 High backend gaps** (no disk cache/offline fallback for remote feeds; unbounded HTTP stream reads/redirects; destructive update/uninstall without user-edit protection or ID collision guards).
- **UI/Reusability & A11y gaps** (`SongbookCatalogDialog` reinvents 6+ existing Studio primitives, duplicates `BibleTranslationsDialog`, and has narrow-viewport overflow risks and missing `Semantics`).
- **Asset & Doc discrepancies** (`assets/songs/manifest.json` `sizeBytes` off by 22–52%; manifest schema table marks unvalidated/overridden fields as required; search hint mentions languages despite search ignoring `entry.language`).
- **New Product Requirement**: **Bulk / Full-Collection Import** — importing an entire feed, starter catalog, or multi-selected subset of songbooks in one action (with aggregate progress, cancellation, partial-failure summary, and multi-collection feed publishing).

---

## 2. Backend, Offline-First & Security Audit Findings

### Critical

1. **Installed catalog songbooks are saved as `"My Songs"` (`MY`) instead of their catalog title/abbreviation**
   - **Evidence**: `lib/data/services/songbook_catalog_service.dart:165-172` passes `targetSongbookId: entry.id, newSongbookTitle: entry.title` to `UniversalSongImporter.importFiles(...)`. In `lib/data/importers/universal_song_importer.dart:222-229`, `database.upsertSongBook(...)` is skipped whenever `targetSongbookId` is non-empty. `lib/data/database/app_database.dart:667-679` (`upsertSong`) then auto-creates the missing `songbooks` row with hardcoded `abbreviation: 'MY', title: 'My Songs'`.
   - **Requirement**: Upsert the `songbooks` row with full catalog metadata (`id`, `abbreviation`, `title`, `description`, `author`, `copyright`, `sourceFile`) inside an atomic batch transaction (`AppDatabase.upsertSongsBatch`).

2. **Path traversal & invalid filename injection via untrusted `entry.id`**
   - **Evidence**: `lib/data/services/songbook_catalog_service.dart:161-163` writes downloaded bytes to `File(p.join(tempDir.path, '${entry.id}$ext'))` where `entry.id` comes unsanitized from remote `manifest.json` (`lib/domain/models/songbook_catalog.dart:148`). Payloads like `../../evil` or Windows-illegal characters (`:`, `/`, `?`) enable writes outside `tempDir` or runtime crashes.
   - **Requirement**: Sanitize the temp filename with a shared `FileNameSanitizer` helper and assert `p.isWithin(tempDir.path, tempFile.path)` before writing.

3. **Cross-scheme URL injection (`https://` manifest → `file://` or `asset://` download)**
   - **Evidence**: `lib/data/services/songbook_catalog_service.dart:337-341` returns `downloadUrl` verbatim whenever `isValidFeedUrl(trimmed)` is true. A remote `https://` feed can point `downloadUrl` at local `file://` paths (or `file://` relative paths like `../../...` can escape the feed folder).
   - **Requirement**: Enforce scheme compatibility in `_resolveDownloadUrl`: remote `http(s)://` manifests may only resolve to `http(s)://` URLs (reject `file://`/`asset://`); normalize `asset://` paths with `p.posix.normalize`.

### High

4. **Not offline-first for remote custom feeds (no disk cache / offline fallback & sequential blocking)**
   - **Evidence**: Unlike `BibleService` (`lib/data/database/bible_service.dart:238-249, 263-276`), `SongbookCatalogService.loadCatalog` (`lib/data/services/songbook_catalog_service.dart:99-121`) fetches remote feeds live sequentially with zero disk caching. Offline/unreachable feeds disappear into `feedErrors`, and `N` unreachable feeds block up to `N * 45s`.
   - **Requirement**: Persist each feed's last valid manifest JSON under `<appSupportDir>/songbook_catalog_cache/<sanitized_feed_id>.json`, fetch feeds in parallel (`Future.wait`), and fall back to the cached manifest (flagging stale/cached state) when a remote fetch fails.

5. **HTTP transport hardening gaps**
   - **Evidence**: `lib/data/services/songbook_catalog_service.dart:300-331` only bounds response headers (`request.close().timeout(30s)`); `await for (final chunk in response)` (L319-325) has no stream timeout and no max byte cap (OOM risk), and default `HttpClient` follows HTTPS→HTTP downgrade redirects. `isValidFeedUrl` (L60-66) accepts bare `'https://'` with no authority and accepts `asset://` despite the custom-feed UI error message.
   - **Requirement**: Enforce total transfer timeout, max payload size caps (e.g. 2 MB for manifests, 50 MB for songbooks), block HTTPS→HTTP downgrade redirects, and validate `Uri.tryParse(url)?.hasAuthority == true` for HTTP(S) URLs.

6. **Update & uninstall overwrite/wipe user edits and allow ID collisions**
   - **Evidence**: `installEntry` (`songbook_catalog_service.dart:171`) uses `DuplicateSongPolicy.update`, which in `AppDatabase.upsertSong` (`app_database.dart:681-718`) matches by `LOWER(title)` and replaces all `song_verses`, silently wiping custom user edits (chords, lyrics, key) while leaving renamed/deleted songs orphaned. `uninstallEntry` (`songbook_catalog_service.dart:190` → `app_database.dart:788-791`) executes `DELETE FROM songbooks WHERE id = ?` (`ON DELETE CASCADE`), wiping user additions in that book. In `loadCatalog` (`songbook_catalog_service.dart:116`), a custom feed entry reusing a bundled or local `id` silently clobbers it in `entriesById`.
   - **Requirement**: Warn users before overwriting/uninstalling modified songbooks (or offer `DuplicateSongPolicy` choice), guard catalog IDs against colliding with non-catalog user songbooks, and commit each songbook inside a single SQLite transaction.

### Medium

7. **String `!=` version comparison triggers false "Update" on downgrades**
   - **Evidence**: `lib/studio_ui/components/library/songbook_catalog_dialog.dart:426-429` checks `installedVer != entry.version`.
   - **Requirement**: Implement semver numeric comparison (`major.minor.patch`, stripping optional leading `v`, falling back to `!=` only for non-semver tags) on `SongbookCatalogEntry`.

8. **SHA-256 verification optional & omitted from bundled starter manifest**
   - **Evidence**: `songbook_catalog_service.dart:151-158` skips verification when `sha256` is empty and does not validate 64-char hex format. `assets/songs/manifest.json:6-29` omits `sha256` and has stale `sizeBytes` (see §4).
   - **Requirement**: Populate exact `sizeBytes` and `sha256` in `assets/songs/manifest.json`, validate 64-char hex format when present, and warn on unverified `http://` downloads.

9. **`feedErrors` keyed by `source.name` instead of `source.id`**
   - **Evidence**: `lib/data/services/songbook_catalog_service.dart:119` — duplicate feed names overwrite each other's error.
   - **Requirement**: Key errors by `source.id` or store a structured `FeedLoadError(feedId, feedName, message)`.

### Low / Backend Reuse Opportunities

10. **Shared filename sanitization**: Consolidate `BibleService.sanitizeFileName` (`bible_service.dart:187-194`), `SongbookCatalogService.publishCollectionAsFeed` (`songbook_catalog_service.dart:210-214`), `UniversalSongImporter._slugId` (`universal_song_importer.dart:572-578`), and `MediaStorageService.importMediaFile` (`media_storage_service.dart:96-98`) into `lib/core/utils/file_name_sanitizer.dart`.
11. **Shared `CatalogHttpClient`**: Consolidate raw `HttpClient` GET/progress logic duplicated across `SongbookCatalogService._loadBytes`, `VidPsalmBibleDataSource` (`bible_service.dart:72-88`), and `BibleCatalogClient` (`bible_catalog_client.dart:45-56, 101-123`).
12. **Shared ZIP magic-byte detection**: Expose `UniversalSongImporter.isZipBytes(...)` (`universal_song_importer.dart:562-567`) and reuse it in `SongbookCatalogService._inferExtension` (`songbook_catalog_service.dart:357-363`).

---

## 3. UI, Reusability, Responsiveness & Accessibility Audit Findings

### 3.1 Reinvented Primitives & Convention Violations

| File & Lines | Current Code | Replace With |
| :--- | :--- | :--- |
| `songbook_catalog_dialog.dart:345-363` | Raw `TextField` search | `SearchInputField(shortcutHint: null)` (`search_input_field.dart`) |
| `songbook_catalog_dialog.dart:485-497, 576-592` | Custom `_badge()` | `StudioStatusBadge` (`studio_status_badge.dart`) |
| `songbook_catalog_dialog.dart:453-461, 675-696` | Raw bordered `Container`s | `StudioCard` (`studio_surfaces.dart:46`) |
| `songbook_catalog_dialog.dart:385-406` | Manual amber error `Container` | `StudioAlertBanner(tone: StudioAlertTone.warning)` (`studio_surfaces.dart:161`) |
| `songbook_catalog_dialog.dart:413-418, 675-686` | Raw empty-state `Text` | `StudioEmptyState` (`studio_surfaces.dart:243`) |
| `songbook_catalog_dialog.dart:604-617, 754-767` | Raw uppercase headers | `StudioSectionHeader` (`studio_surfaces.dart:96`) |
| `songbook_catalog_dialog.dart:309-819` | 4 large `_buildX()` methods | Dedicated `StatelessWidget` classes (`docs/CODING_CONVENTIONS.md` §3 L15) |
| `songbook_catalog_dialog.dart:739` | Hardcoded `Colors.redAccent` | `colors.emergencyRed` / `StudioButton(variant: StudioButtonVariant.ghost)` |
| `content_library_panel.dart:522-572, 678-737, 961` | Custom empty states + `ElevatedButton.icon` | `StudioEmptyState` + `StudioButton(variant: StudioButtonVariant.primary)` |
| `content_library_panel.dart:789-922` | `_SermonDeckCard` raw `Material`+`InkWell`+`Container` | `StudioCard(onTap: ...)` |
| `content_library_panel.dart:633, 640` | Hardcoded `Colors.redAccent` | `colors.emergencyRed` |
| `studio_shell.dart:343-471` | Hand-rolled `AlertDialog` + leaked controllers | `StudioTextInputDialog.show(...)` (`studio_surfaces.dart:582`) |
| `studio_shell.dart:1350-1468, 1957-1964` | Catalog dialog missing from Command Palette & `EmptyWorkspaceState` | Wire `_showSongbookCatalogDialog` into `_commands` and `EmptyWorkspaceState` |

### 3.2 Layout Overflow Risks, Keyboard/A11y & UX Polish

- **Overflow risks**:
  - `songbook_catalog_dialog.dart:279-297`: Top `Row([StudioSegmentedControl, Spacer, Refresh])` overflows at narrow dialog widths (`280px`) → replace with `Wrap(alignment: WrapAlignment.spaceBetween)`.
  - `songbook_catalog_dialog.dart:465-570`: Catalog card `Row` has no narrow breakpoint (`< 465px`) → overflows when `Update` + `Remove` both render.
  - `songbook_catalog_dialog.dart:262-275`: Footer count `Text` lacks `Expanded` + `TextOverflow.ellipsis`.
  - `songbook_catalog_dialog.dart:346, 625, 642, 775, 793`: Fixed `SizedBox(width: 280 / 360)` inside `Wrap` overflows `< 410px` viewports → use `ConstrainedBox` / `LayoutBuilder`.
  - `songbook_catalog_dialog.dart:776` & `content_library_panel.dart:385`: `StudioDropdown` omits `isExpanded: true`.
  - `content_library_panel.dart:249`: Hardcoded `width: 280` conflicts with `Expanded` in `studio_shell.dart:1843, 1850, 1870`.
- **Keyboard & A11y**:
  - Add `textInputAction` and `onSubmitted: (_) => _handleAddFeed()` on feed inputs (`songbook_catalog_dialog.dart:626-656`).
  - Add `semanticsLabel` to `CircularProgressIndicator` / `LinearProgressIndicator` (`L411, L526`), `Semantics(liveRegion: true)` on error banners/form errors (`L398, L668`), `Semantics(label: ...)` on feed `Switch` (`L723`), `Semantics(header: true)` on `StudioDialogFrame` title (`studio_primitives.dart:310`), and tooltips on toolbar/action buttons (`content_library_panel.dart:358-380`).
- **UX Polish**:
  - Add `Retry` action on feed error `StudioAlertBanner` (`L385-406`).
  - Gate custom feed deletion (`L734-747`) with `StudioConfirmDialog.show`.
  - Move `_publishSongbookId` reconciliation (`L597-600`) out of `build()`.

---

## 4. Documentation & Asset Fact-Check Discrepancies

| Location | Claimed / Current | Actual Code / File | Required Fix |
| :--- | :--- | :--- | :--- |
| `assets/songs/manifest.json:15` | `sizeBytes: 4200` (`classic_hymns_en.json`) | Actual file size is **`6404` bytes** (`songCount: 6` matches) | Update `sizeBytes` to `6404` and add `sha256` |
| `assets/songs/manifest.json:27` | `sizeBytes: 2800` (`christmas_carols_en.json`) | Actual file size is **`3419` bytes** (`songCount: 4` matches) | Update `sizeBytes` to `3419` and add `sha256` |
| `docs/SONGBOOK_CATALOG_AND_FEEDS.md:9` | "mirrors Zestage's offline-first Bible catalog" | Remote feeds are not disk-cached yet | Implement disk manifest cache (§2 #4) |
| `docs/SONGBOOK_CATALOG_AND_FEEDS.md:28, 39` | "bumps `version`" / "newer `version`" | Uses string `!=` (`songbook_catalog_dialog.dart:429`) | Implement semver comparison (§2 #7) |
| `songbook_catalog_dialog.dart:351` | Hint `'Search hymnals, languages, or feeds...'` | `entry.language` is not matched in `_buildBrowseTab` (L330-334) | Match `entry.language` in search or align hint text |
| `docs/SONGBOOK_CATALOG_AND_FEEDS.md:14, 44` & `dialog:179` | Custom feeds: `https://`, `http://`, `file://` | `isValidFeedUrl` (`service:60-66`) also accepts `asset://` and empty authority | Restrict custom feed UI validator to `https://`, `http://`, `file://` with valid authority |
| `docs/SONGBOOK_CATALOG_AND_FEEDS.md:54` | `<songbook_id>.zsongs` | Sanitized lowercase `[a-z0-9_]+` slug (`service:210-214`) | Clarify `<sanitized_songbook_id>.zsongs` |
| `docs/SONGBOOK_CATALOG_AND_FEEDS.md:88` | `format`: Required Yes, must be `zestage.catalog.v1` | Not validated in `SongbookCatalogManifest.fromJson` (`model:222`) | Validate `format` or document fallback behavior |
| `docs/SONGBOOK_CATALOG_AND_FEEDS.md:89` | `catalogName`: Required Yes, shown on cards | Always overridden by `feedNameOverride: source.name` (`service:109`) | Use `source.name` as fallback only when `catalogName` is absent, or update doc |
| `docs/SONGBOOK_CATALOG_AND_FEEDS.md:91-98` | `id`/`title`/`abbreviation` Required Yes; no defaults for `license`/`version` | All have silent defaults in `SongbookCatalogEntry.fromJson` (`model:145-156`) | Document defaults and enforce required fields if strict validation is desired |

---

## 5. New Requirement: Bulk / Full-Collection Songbook Import

Operators must be able to import an **entire songbook catalog / feed** or a **multi-selected subset of songbooks** in one action — rather than clicking Install one songbook at a time — and publish multiple local songbooks into a single feed bundle.

### 5.1 Backend API & Data Models

#### New Models (`lib/domain/models/songbook_catalog.dart` & `lib/data/services/songbook_catalog_service.dart`)
- **`CatalogBatchCancelToken`**: Cooperative cancellation handle (`bool get isCancelled`, `void cancel()`, listener hook that aborts in-flight `HttpClient` requests via `client.close(force: true)`).
- **`CatalogBatchProgress`** (`@immutable`):
  - `int totalEntries`, `int completedEntries`, `int failedEntries`, `int skippedEntries`
  - `String? currentEntryId`, `String? currentEntryTitle`, `double currentEntryProgress` (`0.0..1.0`)
  - `Map<String, double> perEntryProgress` (drives per-card progress bars during concurrent downloads)
  - `double get overallProgress` (completed/failed/skipped + sum of active `perEntryProgress`, divided by `totalEntries`; byte-weighted when all `sizeBytes > 0`).
- **`CatalogBatchInstallResult`** (`@immutable`):
  - `Map<String, UniversalSongImportResult> resultsByEntryId`
  - `Map<String, String> failuresByEntryId`
  - `List<String> skippedEntryIds`
  - `bool cancelled`, `int totalSongsImported`
  - Computed getters: `int get succeededCount`, `bool get hasFailures`, `bool get isCompleteSuccess`.
- **`PublishedMultiFeedResult`**:
  - `List<File> songbookFiles`, `File manifestFile`, `Map<String, String> sha256ByEntryId`, `int totalSizeBytes`.

#### Batch Orchestration APIs (`SongbookCatalogService`)
```dart
Future<CatalogBatchInstallResult> installEntries({
  required List<SongbookCatalogEntry> entries,
  required AppDatabase database,
  required BibleService bibleService,
  Map<String, String> installedVersions = const {},
  bool skipUpToDate = false,
  DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
  int maxDownloadConcurrency = 3,
  CatalogBatchCancelToken? cancelToken,
  void Function(CatalogBatchProgress progress)? onProgress,
});

Future<CatalogBatchInstallResult> installFeed({
  required SongbookFeedSource feed,
  required AppDatabase database,
  required BibleService bibleService,
  Map<String, String> installedVersions = const {},
  bool skipUpToDate = true,
  DuplicateSongPolicy duplicatePolicy = DuplicateSongPolicy.update,
  CatalogBatchCancelToken? cancelToken,
  void Function(CatalogBatchProgress progress)? onProgress,
});

Future<PublishedMultiFeedResult> publishCollectionsAsFeed({
  required List<SongBookCollection> collections,
  required Directory outputDir,
  required String baseDownloadUrl,
  bool mergeExistingManifest = false,
  String language = 'en',
  String license = 'Church / Custom License',
  String version = '1.0.0',
  String? catalogName,
});
```

#### Pipeline Semantics
1. **Pre-filter**: When `skipUpToDate == true`, entries whose installed version is `>= entry.version` (via semver comparison) are recorded in `skippedEntryIds`.
2. **Two-phase pipeline**:
   - **Phase 1 (Concurrent Download & Verify)**: Up to `maxDownloadConcurrency` (default `3`) downloads run in parallel with all §2 security checks (sanitized temp paths, scheme-safe URLs, byte cap, stream timeout, SHA-256 verification).
   - **Phase 2 (Serialized Atomic SQLite Commit)**: Each verified songbook is written sequentially via `AppDatabase.upsertSongsBatch(...)` in a **single `BEGIN IMMEDIATE ... COMMIT` transaction per book** (fixes the `"My Songs"` bug and prevents half-written books on error/cancel).
3. **Cooperative Cancellation**: Checked before each download and before each DB commit; already-committed books remain installed and are returned in `resultsByEntryId` with `cancelled: true`.
4. **Partial-Failure Isolation**: A failing download, checksum mismatch, or parse error is recorded in `failuresByEntryId` without aborting remaining entries.
5. **Single Settings/UI Notification**: `SettingsController.recordInstalledSongbookVersions(Map<String, String> versions)` persists all newly installed/updated versions in one `updateSettings(...)` call, followed by one `onLibraryChanged?.call()`.
6. **Multi-Collection Publishing**: `publishCollectionsAsFeed` exports multiple `SongBookCollection`s into collision-safe `<sanitized_id>.zsongs` archives and writes a single `zestage.catalog.v1` `manifest.json` (with optional `mergeExistingManifest: true`). Existing `publishCollectionAsFeed(...)` becomes a 1-element wrapper.

### 5.2 Shared UI Primitives & Bulk-Import UX (`lib/studio_ui/components/common/studio_catalog_widgets.dart`)

All catalog and bulk-import UI must be built from shared primitives reused by both `SongbookCatalogDialog` and `BibleTranslationsDialog` / `BibleVersionsManager`:

1. **`StudioCatalogFilterBar`**: Composes `SearchInputField(shortcutHint: null)` + optional language `StudioDropdown<String?>` (`isExpanded: true`) + optional feed-source `StudioDropdown<String?>` (`"All Feeds"` / `"Starter Catalog"` / custom feeds) + optional trailing `Refresh` `StudioButton` inside a responsive `Wrap`/`LayoutBuilder`.
2. **`StudioCatalogBatchBar`** (built on `StudioCapsule`):
   - **Left cluster**: Tri-state `Checkbox(tristate: true)` + label (`"Select All (N)"` or `"K of N selected"`) + `"Clear"` ghost `StudioButton` when `K > 0`.
   - **Right cluster** (responsive `Wrap`, disabled while `isBatchRunning`):
     - When `K > 0`: primary `"Install Selected (K)"` (or `"Install / Update (K)"` for mixed selection) + optional `"Remove Selected (R)"` (gated by `StudioConfirmDialog`).
     - When `K == 0`: primary `"Install All (U)"` (or `"Install Feed (U)"` when filtered to one feed) + secondary `"Update All (M)"` when `outdatedCount > 0`.
3. **`StudioCatalogItemCard`** (built on `StudioCard`):
   - Optional `bool? selected` + `ValueChanged<bool?>? onSelectedChanged` rendering a leading `Checkbox` with `Semantics(label: 'Select $title')`.
   - Card tone: `StudioCardTone.selected` when checked, `StudioCardTone.accent` when installed, `StudioCardTone.normal` otherwise; keeps `< 465px` `LayoutBuilder` Column/Row switch.
   - Batch status slot: `Queued` (`StudioBadgeStatus.neutral`), `Active` (`LinearProgressIndicator` + `%`), `Done` (`StudioBadgeStatus.ok`), `Failed` (`StudioBadgeStatus.live` + concise error in `footer`).
4. **`StudioBatchProgressBanner`** (pinned between `StudioCatalogBatchBar` and list):
   - **Running**: `StudioCard(tone: StudioCardTone.selected)` in `Semantics(liveRegion: true)` showing `"Installing 3 of 8 songbooks · 42%"`, active title, determinate `LinearProgressIndicator`, and `"Cancel"` button.
   - **Completed**: Full success → dismiss + `StudioToastOverlay.show('Installed K songbooks (S songs)')`; partial failure / cancelled → `StudioAlertBanner(tone: StudioAlertTone.warning, label: 'PARTIAL', ...)` with `"Retry Failed (Z)"` and `"Dismiss"` actions.
5. **Feed-Level & Multi-Collection Publish UX**:
   - Subscribed feed cards in **Custom Feeds & Publish** include a dense `"Install All"` `StudioButton` (or `"Up to date"` `StudioStatusBadge`).
   - Replace the single publish `StudioDropdown` with a multi-select local songbook checklist (`Checkbox` per book + `"Select All Local Songbooks"` toggle) backed by `publishCollectionsAsFeed`.
6. **Guards & A11y**:
   - `"Select All"` scopes to currently visible (filtered) entries.
   - `PopScope` / Close button prompts `StudioConfirmDialog("Cancel active batch install and close?")` while `isBatchRunning`.
   - Single batched `StudioConfirmDialog` before `"Update All (M)"` when local edits would be overwritten.

---

## 6. Prioritized Test Plan (P0–P2)

### P0 — Critical (Must-Have Before Merge)
1. **Installed songbook metadata & asset integrity** (`test/songbook_catalog_service_test.dart`): Assert `db.listSongBooks()` contains `pd_classic_hymns_en` and `pd_christmas_carols_en` with exact `title`/`abbreviation` (regression guard for `"My Songs"` bug), and verify `assets/songs/manifest.json` `songCount`, `sizeBytes`, and `sha256` match actual files.
2. **Security hardening** (`test/songbook_catalog_service_test.dart`): Path traversal `entry.id` (`../../evil`, `a:b?c`), cross-scheme URL rejection (`https://` manifest → `file://`/`asset://` `downloadUrl`), and `isValidFeedUrl` authority validation.
3. **Bulk import pipeline** (`test/songbook_catalog_service_test.dart`):
   - `installEntries` multi-book install with monotonic `overallProgress` (`0.0 -> 1.0`) and verified `songbooks` metadata.
   - Partial-failure isolation (1 valid + 1 SHA-256 mismatch → valid book committed, failed book in `failuresByEntryId`).
   - Mid-batch cancellation (`cancelled == true`, no half-written books).
   - `skipUpToDate: true` skips current semver versions and updates outdated ones.
   - `installFeed` round-trip against a multi-book `file://` feed generated by `publishCollectionsAsFeed` (including `mergeExistingManifest: true`).
4. **Update flow** (`test/songbook_catalog_service_test.dart` & `test/songbook_catalog_dialog_test.dart`): Re-install updated songs via `DuplicateSongPolicy.update` without duplicate rows; dialog shows **Update** button when `installedVer < entry.version` (and does NOT show on downgrade).
5. **`AppSettings` & `SettingsController` persistence** (`test/settings_test.dart`): JSON round-trip (`toJson`/`fromJson`, `toRawJson`/`fromRawJson`) for `customSongbookFeeds` & `installedSongbookCatalogVersions`, plus `SettingsController` CRUD including batch `recordInstalledSongbookVersions`.

### P1 — High
6. **Offline manifest caching & parallel load** (`test/songbook_catalog_service_test.dart`): Remote feed cached to disk on success and served with stale indicator when subsequently unreachable.
7. **Relative HTTP/HTTPS & `asset://` URL resolution + malformed manifests** (`test/songbook_catalog_service_test.dart`): Relative `https://host/dir/manifest.json` resolution, non-JSON body, JSON array root `[]`, missing `songbooks`, empty `downloadUrl`, unsupported scheme, extensionless ZIP (`PK\x03\x04`) vs JSON inference, disabled feed (`enabled: false`) skipped, and `uninstallEntry` preserving unrelated user songbooks.
8. **Dialog bulk-import, uninstall confirmation & feed management** (`test/songbook_catalog_dialog_test.dart`):
   - Multi-select checkboxes, `"Select All"`, `"Install Selected (K)"`, `"Install All"`, `"Update All"`, `StudioBatchProgressBanner` cancel & `"Retry Failed"`, and `PopScope` close confirmation during active batch.
   - Tap **Remove** → `StudioConfirmDialog` Cancel vs Confirm.
   - Feed form validation errors, `Switch` toggle, feed delete confirmation, amber error banner + `Retry`, and SHA-256 failure toast.

### P2 — Medium
9. **Search, language/feed filters & multi-collection publish UI** (`test/songbook_catalog_dialog_test.dart`): Search filtering (including language), empty state, filter dropdowns, narrow viewport (`360px` / `460px`) zero-overflow pump tests, and multi-select Publish UI.
10. **Model unit tests**: `SongbookFeedSource` equality/`hashCode`/`copyWith`/`fromJson`, `SongbookCatalogEntry.formattedSize` & semver comparison, `SongbookCatalogManifest.toJson`/`fromJson`.

---

## 7. Repository & `AGENTS.md` / `GEMINI.md` Compliance Checklist

- [x] **Branching (Rule 1)**: Work isolated on `feature/songbook-catalog-and-feeds` branched off `dev` (`aa95102`).
- [ ] **Working-tree hygiene (Rule 2)**: Exclude unrelated untracked artifacts (`Ui-redesign/`, `integrations/obs/zestage_markdown.zip`, `test/responsive_a11y_and_theme_matrix_test.dart`) before committing.
- [ ] **Verification Gate (Rule 2)**: Run `flutter analyze` (zero issues) and full `flutter test` (100% pass) prior to requesting merge approval.
- [ ] **Dev Merge Gate (Rule 3 & 4)**: Request explicit user approval before merging into `dev`; never merge feature branches directly into `main`.

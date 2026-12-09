# Songbook Catalog & Custom Feeds Guide

Zestage's **Songbook Catalog & Custom Feeds** system lets worship teams install, update, and share entire songbooks with one click — using a zero-backend, offline-first static manifest architecture that requires no proprietary servers or passworded archives.

---

## 1. Architecture Overview

The Songbook Catalog mirrors Zestage's offline-first Bible catalog (`assets/bible/manifest.json` + `BibleService`):

```mermaid
flowchart LR
    BUNDLED["Bundled Starter Manifest\nasset://assets/songs/manifest.json"] --> SVC["SongbookCatalogService"]
    COMMUNITY["OpenSongBook Community Feed\nhttps://amdartdev.github.io/opensongbook/manifest.json"] --> SVC
    REMOTE["Custom Church / Denomination Feeds\nhttps:// | http:// | file://"] --> SVC
    SVC --> MERGE["Merged Catalog Entries\n(Per-feed error isolation)"]
    MERGE --> DL["Streaming Download / Load"]
    DL --> HASH["SHA-256 Integrity Check\n(when sha256 is specified)"]
    HASH --> IMP["UniversalSongImporter\n(.zsongs / .json / .zip)"]
    IMP --> DB["SQLite3 + FTS5\n(songbooks, songs, song_verses)"]
```

### Key Guarantees
- **100% Offline-Ready & Cached Remote Feeds**:
  - Two compact Public-Domain starter collections (`Classic Public Domain Hymns` and `Classic Christmas Carols`) are bundled inside `assets/songs/` with verified `sha256` checksums and installable with zero internet access.
  - The built-in **OpenSongBook Community Catalog** (`https://amdartdev.github.io/opensongbook/manifest.json`) is enabled by default (`SongbookCatalogService.defaultCommunityCatalogUrl`) and supports both `zestage.catalog.v1` and `open-hymnal.catalog.v1` schemas (`collections[]`, `formats.{zip,json,chordpro,openlyrics}`, and `authors[]`).
  - Remote `https://`/`http://` manifests are fetched in parallel and cached to disk under `<appSupportDir>/songbook_catalog_cache/` so previously loaded community and church feeds automatically fall back to their cached catalog when offline.
- **Zero Backend Required**: Feeds are plain static files (`manifest.json` + `.zsongs` or `.json` songbook bundles) that can be hosted on GitHub, any static web host, Cloudflare R2, a church LAN HTTP server, or even a shared network folder (`file://`).
- **Non-Destructive & Atomic Lifecycle**:
  - Installing or updating a catalog songbook commits each book inside a single atomic SQLite transaction (`AppDatabase.upsertSongsBatch`) and only affects that specific `songbookId` (`DuplicateSongPolicy.update`).
  - Uninstalling a catalog songbook deletes only that collection (`AppDatabase.deleteSongBook`), never touching user-created songbooks.
  - Installed versions are tracked in `AppSettings.installedSongbookCatalogVersions` and compared using SemVer semantics (`SongbookCatalogEntry.isNewerThan`) so Zestage displays an **Update** button only when a feed publishes a strictly newer version.
- **Security & Fault Isolation**:
  - Remote `http(s)://` feeds cannot reference `file://` or `asset://` download URLs; HTTPS→HTTP downgrade redirects are blocked; payload sizes (2 MB manifests / 50 MB songbooks) and transfer timeouts (60s) are bounded; temp filenames are sanitized with `FileNameSanitizer`.
  - If one custom feed is offline or unreachable, Zestage falls back to its disk cache (when available) and displays a non-blocking warning banner with a **Retry** action while keeping all other feeds and bundled collections usable.

---

## 2. Operator Guide

### Installing & Updating Songbooks
1. Open the **Songs** tab in the Content Library and click **Catalog** (or press Quick Jump and select **Songbook Catalog & Feeds**).
2. Filter collections by **Search** (title, abbreviation, language, description, license, or feed name), **Language**, or **Feed** dropdowns.
3. Click **Install** to download, verify, and ingest the songbook atomically into SQLite + FTS5.
4. Installed songbooks show an **INSTALLED** badge. When a feed publishes a strictly newer SemVer `version`, an **Update** button appears automatically.
5. Click **Remove** at any time (with confirmation dialog) to uninstall a catalog songbook without affecting your custom songs.

### Bulk / Full-Collection Import
Operators can import an entire feed or a multi-selected subset of songbooks in a single action instead of installing one book at a time:
1. **Multi-Select & Batch Actions**: Use the checkbox on each catalog card (or **Select All (N)** in the batch bar above the list) and click **Install Selected (K)**, **Install All (U)**, **Update All (M)**, or **Remove Selected (R)**.
2. **Feed-Level 1-Click Install**: Filter the catalog to a specific feed and click **Install Feed (U)** — or click **Install All** directly on a feed card in the **Custom Feeds & Publish** tab.
3. **Aggregate Progress, Cancellation & Partial-Failure Recovery**: A pinned progress banner shows overall progress, per-card download status (`QUEUED`, `%`, `INSTALLED`, `FAILED`), a **Cancel** button (stopping remaining books without half-writing any songbook), and a **Retry Failed** action if individual bundles fail verification or download.
4. **Multi-Collection Feed Publishing**: Check one or more local songbooks (or **Select All**) under **Publish Local Songbook as Feed**, optionally check **Merge existing manifest**, and click **Export Feed Bundle...** to export all selected collections as `<sanitized_songbook_id>.zsongs` archives referenced by a single `manifest.json` (`zestage.catalog.v1`).

> For the full audit history, security hardening details, and test plan, see [SONGBOOK_CATALOG_AUDIT_AND_REQUIREMENTS.md](./SONGBOOK_CATALOG_AUDIT_AND_REQUIREMENTS.md).

### Subscribing to a Custom Church / Denomination Feed
1. Open **Songs → Catalog** and switch to the **Custom Feeds & Publish** tab.
2. Enter a friendly **Feed Name** (e.g., `Grace Church Official`) and the **Manifest URL** (e.g., `https://raw.githubusercontent.com/gracechurch/songbooks/main/manifest.json` or `file:///Z:/Media/Songs/manifest.json`).
3. Click **Add Feed**. The feed is persisted in `AppSettings.customSongbookFeeds` and immediately merged into the **Browse Catalog** tab.
4. Use the toggle switch on any feed to temporarily enable/disable it, or click the trash icon to remove it.

### Publishing Your Church's Songbook as a Feed (1-Click)
1. Open **Songs → Catalog → Custom Feeds & Publish**.
2. Under **Publish Local Songbook as Feed**, select one of your local Songbooks.
3. Optionally enter the **Base URL** where you will upload the files (e.g., `https://raw.githubusercontent.com/mychurch/songs/main`).
   - *Tip:* Leave **Base URL** blank to emit a **relative** `downloadUrl` (`my_songbook.zsongs`). Zestage automatically resolves relative `downloadUrl` paths against the `manifest.json` URL — making the exact same `manifest.json` work on GitHub, a church website, or a local `file://` share!
4. Click **Export Feed Bundle...** and choose a destination folder. Zestage writes:
   - `<sanitized_songbook_id>.zsongs` (unencrypted ZIP containing `songbook.json`) for each selected songbook
   - `manifest.json` (`zestage.catalog.v1`) with auto-computed `sha256`, `sizeBytes`, `songCount`, and `updatedAt` (optionally merged with an existing `manifest.json`).
5. Upload both files to your GitHub repo / web server / shared drive and share the `manifest.json` URL with your sanctuary PCs.

---

## 3. File Format Specifications

### 3.1 Catalog Manifest Schema (`zestage.catalog.v1`)
```json
{
  "format": "zestage.catalog.v1",
  "catalogName": "Grace Church Songbooks",
  "updatedAt": "2026-12-09T00:00:00Z",
  "songbooks": [
    {
      "id": "grace_sunday_worship",
      "title": "Grace Sunday Worship",
      "abbreviation": "GSW",
      "language": "en",
      "description": "Official Sunday worship rotation with stage chords.",
      "songCount": 42,
      "license": "Church CCLI",
      "version": "1.2.0",
      "sizeBytes": 38412,
      "sha256": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
      "downloadUrl": "grace_sunday_worship.zsongs"
    }
  ]
}
```

| Field | Required | Description |
| :--- | :---: | :--- |
| `format` | Recommended | Conventionally `"zestage.catalog.v1"` (defaults to `"zestage.catalog.v1"` if omitted). |
| `catalogName` | Recommended | Feed display name in the manifest (defaults to `"Songbook Catalog"`; catalog cards display the subscribed `SongbookFeedSource.name`). |
| `updatedAt` | No | ISO-8601 UTC timestamp of the latest feed publish. |
| `songbooks[].id` | Recommended | Unique stable identifier for the songbook (used as `songbooks.id` in SQLite; defaults to `sb_<abbreviation>`). |
| `songbooks[].title` | Recommended | Human-readable songbook title (defaults to `"Untitled Songbook"`). |
| `songbooks[].abbreviation` | Recommended | Short badge/code (e.g., `CPDH`, `GSW`; defaults to first word of `title`). |
| `songbooks[].language` | No | ISO-639-1 language code (`en`, `fr`, `es`, `de`, etc.). Defaults to `en`. |
| `songbooks[].description` | No | Short summary displayed in the catalog browser. |
| `songbooks[].songCount` | No | Number of songs in the bundle. |
| `songbooks[].license` | No | License badge text (e.g., `Public Domain`, `CC0`, `Church CCLI`). Defaults to `"Public Domain"`. |
| `songbooks[].version` | No | SemVer version string (`1.0.0`, `1.2.0`, etc.). Defaults to `"1.0.0"`. Strictly newer versions trigger the **Update** button. |
| `songbooks[].sizeBytes` | No | File size in bytes for display. |
| `songbooks[].sha256` | No | 64-character hex SHA-256 digest of the downloaded file. When present, Zestage validates the format and rejects tampered or corrupted downloads before importing. |
| `songbooks[].downloadUrl` | Yes | Absolute URL (`https://`, `http://`, `file://`, `asset://`) or path relative to `manifest.json`. Remote `http(s)://` feeds may only reference `http(s)://` targets. Points to a `.zsongs`, `.json`, or `.zip` songbook bundle. |

### 3.2 Songbook Bundle Schema (`zestage.songbook.v1`)
A `.zsongs` file is a standard unencrypted ZIP archive containing a single `songbook.json` file (plain `.json` files are also supported directly):

```json
{
  "format": "zestage.songbook.v1",
  "id": "grace_sunday_worship",
  "abbreviation": "GSW",
  "title": "Grace Sunday Worship",
  "author": "Grace Worship Team",
  "copyright": "Public Domain",
  "songs": [
    {
      "id": "song_1",
      "number": 1,
      "title": "Amazing Grace",
      "author": "John Newton",
      "copyright": "Public Domain",
      "ccliNumber": "22025",
      "musicalKey": "G",
      "verses": [
        {
          "id": "v1",
          "tag": "V1",
          "label": "Verse 1",
          "rawLyrics": "[G]Amazing grace, how [C]sweet the [G]sound\nThat saved a wretch like [D]me"
        }
      ]
    }
  ]
}
```

Inline musical chords use standard `[Chord]` brackets (e.g. `[G]`, `[D/F#]`, `[Am7]`). Zestage automatically strips chords for the congregation projector and renders/transposes them on the Stage Confidence Monitor.

---

## 4. Developer Reference

| File | Responsibility |
| :--- | :--- |
| [songbook_catalog.dart](../lib/domain/models/songbook_catalog.dart) | `SongbookFeedSource`, `SongbookCatalogEntry` (with SemVer `isNewerThan`/`compareVersions`), `SongbookCatalogManifest`, `FeedLoadError`, `CatalogLoadResult`, `CatalogBatchCancelToken`, `CatalogBatchProgress`, `CatalogBatchInstallResult`, `PublishedMultiFeedResult` |
| [songbook_catalog_service.dart](../lib/data/services/songbook_catalog_service.dart) | Parallel offline-first manifest loader with disk cache fallback, scheme-safe relative URL resolver, hardened HTTP/asset/file downloader, SHA-256 verifier, single & bulk install (`installEntry`, `installEntries`, `installFeed`), `uninstallEntry`, and `publishCollectionAsFeed` / `publishCollectionsAsFeed` |
| [file_name_sanitizer.dart](../lib/core/utils/file_name_sanitizer.dart) | Shared `FileNameSanitizer.sanitize(...)` helper for safe temp files and `.zsongs` slugs |
| [studio_catalog_widgets.dart](../lib/studio_ui/components/common/studio_catalog_widgets.dart) | Reusable `StudioCatalogFilterBar`, `StudioCatalogBatchBar`, `StudioCatalogItemCard`, and `StudioBatchProgressBanner` |
| [songbook_catalog_dialog.dart](../lib/studio_ui/components/library/songbook_catalog_dialog.dart) | Responsive 2-tab dialog (`Browse Catalog` & `Custom Feeds & Publish`) with multi-select bulk install, feed-level install, and multi-collection publish |
| [app_settings.dart](../lib/settings/models/app_settings.dart) | Persists `customSongbookFeeds` and `installedSongbookCatalogVersions` |
| [settings_controller.dart](../lib/settings/services/settings_controller.dart) | CRUD helpers for feeds and single/batch installed catalog versions (`recordInstalledSongbookVersions`) |
| [assets/songs/manifest.json](../assets/songs/manifest.json) | Bundled starter catalog manifest (`Classic Public Domain Hymns`, `Classic Christmas Carols`) with exact `sizeBytes` and `sha256` |

### Testing Without Network
`SongbookCatalogService` accepts an optional `CatalogByteLoader? loader` constructor parameter, allowing deterministic offline tests of remote URLs, progress callbacks, and SHA-256 mismatch rejection:

```dart
final service = SongbookCatalogService(
  loader: (url, {onProgress}) async {
    onProgress?.call(1.0);
    return Uint8List.fromList(utf8.encode(mockJson));
  },
);
```

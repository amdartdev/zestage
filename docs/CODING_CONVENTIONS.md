# Zestage Coding Conventions

## 1. Guiding Tenets
- Simplicity over cleverness (clean, readable, debuggable, testable).
- Premature optimization is the root of evil; measure before optimizing.
- The principle of least surprise.

## 2. Type Safety & Language Idioms
- Explicit typing everywhere; no `dynamic`.
- Strict adherence to the official Dart Style Guide.
- Immutability for models and value objects (`@immutable`, `const` constructors).

## 3. UI & Widget Architecture
- Separate screens from components: Screens handle high-level composition; leaf components live in dedicated files.
- Favor dedicated `Widget` classes over `_buildX()` helper methods (enables element-tree pruning and const caching).
- Strict adherence to the `StudioTheme` / `StudioColors` design system tokens.
- Flatten callbacks using controllers or command objects.
- Before building a new widget always determine if there are already reusable components in `lib/rendering/` that can be used instead.
- Avoid having functions inside screens, except for those strictly necessary for the screen's functionality.
- Keep functions short and focused on a single task.
- Avoid having deeply nested callbacks.

## 4. State Management & Asynchrony
- Keep `setState` local to leaf controls whenever possible.
- Shared broadcast state flows through `BroadcastHub` (`ChangeNotifier` / `ValueListenable`).
- Isolate real disk/file I/O in widget tests using `tester.runAsync`.

## 5. Error Handling & Resilience
- Never swallow exceptions silently.
- Distinguish between fatal runtime errors vs. user-recoverable broadcast states.

## 6. Zestage Design System & Reusable Component Mapping

To prevent monolithic files (such as `studio_shell.dart`) from accumulating business logic, layout definitions, and sub-widget trees, all UI code must be decomposed into modular, single-responsibility components under `lib/studio_ui/components/` and `lib/rendering/canvas/`.

Below is the definitive component catalog derived from the Zestage **Sanctuary Live Deck** design system (`projects/15455092715743413557` - Zestage App). Every component listed below must be implemented in its designated target file, adhere to the specified visual tokens, and respect state boundaries.

---

### Directory Architecture

```text
lib/
├── core/
│   └── theme/
│       └── studio_theme.dart          # StudioColors, StudioTheme tokens
├── rendering/
│   └── canvas/
│       └── outlined_text_painter.dart # SlideFormattedTextPainter vector engine
└── studio_ui/
    ├── components/
    │   ├── canvas/                    # 16:9 Presentation output & stage monitor
    │   ├── common/                    # Atomic primitives, buttons, tags, badges
    │   ├── library/                   # Left content database (songs, scriptures, media)
    │   ├── navigation/                # Left rail & global top header bar
    │   ├── playback/                  # Transport controls & Up-Next cue drawer
    │   ├── sequence/                  # Center slide cards & verse selection views
    │   ├── service_plan/              # Run of Show agenda & setlist cards
    │   └── toolbar/                   # Text formatting & annotation toolbars
    ├── live_monitor_panel/
    └── studio_shell.dart              # Top-level screen coordinator (composition only)
```

---

### 6.1 Atomic Primitives & Common Components (`lib/studio_ui/components/common/`)

#### 1. `StudioStatusBadge`
- **File:** `lib/studio_ui/components/common/studio_status_badge.dart`
- **Purpose:** Compact status badge with an optional pulsing dot. Used for `LIVE`, `ON AIR`, `PREVIEW`, `READY`, and `SELECTING`.
- **Visual Tokens:**
  - Active Live: `StudioColors.emergencyRed` background / border, white text.
  - On Air / Ready: `StudioColors.lime` (`#4BE277`) or `StudioColors.deepGreen` background with `StudioColors.lime` text.
  - Preview / Standby: `StudioColors.card` surface with `StudioColors.borderActive`.
  - Typography: 10px uppercase, `FontWeight.w700`, letter spacing `0.5px`.
- **Inputs & Props:**
  - `label: String` — Display text (e.g., `'ON AIR'`, `'PREVIEW'`).
  - `status: BadgeStatus` (enum: `live`, `preview`, `ready`, `selecting`, `idle`).
  - `pulsingDot: bool` — Whether to animate a glowing indicator circle.

#### 2. `StudioButton`
- **File:** `lib/studio_ui/components/common/studio_button.dart`
- **Purpose:** Standardized tactile studio button with 4 distinct variants (Primary, Secondary, Ghost, Danger).
- **Visual Tokens:**
  - `Primary`: `StudioColors.lime` background, `StudioColors.limeDark` text, subtle lime glow hover.
  - `Secondary`: `StudioColors.card` (`#161F2C`) surface, `StudioColors.border` (`#1E293B`), `StudioColors.textPrimary`.
  - `Ghost`: Transparent background, hover tint `StudioColors.cardHover`, icon/text in `StudioColors.textSecondary`.
  - `Danger`: `StudioColors.emergencyRed` (`#EF4444`) with white text (for Blackout/Emergency cut).
  - Border radius: `6.0px` to `8.0px`, height: `36.0px` (regular) or `28.0px` (dense).
- **Inputs & Props:**
  - `label: String?`, `icon: IconData?`
  - `variant: StudioButtonVariant` (`primary`, `secondary`, `ghost`, `danger`)
  - `onPressed: VoidCallback?`
  - `shortcutHint: String?` (optional keycap tag, e.g., `'⌘K'`).

#### 3. `SearchInputField`
- **File:** `lib/studio_ui/components/common/search_input_field.dart`
- **Purpose:** Uniform dark search bar for song titles, scripture queries (e.g., "John 3:16"), and media assets.
- **Visual Tokens:**
  - Background: `StudioColors.subPanel` (`#0E151E`) or `StudioColors.card` (`#161F2C`).
  - Border: `StudioColors.border` (`#1E293B`), active border: `StudioColors.lime`.
  - Prefix icon: `Icons.search` in `StudioColors.textMuted`.
  - Suffix widget: `KeyboardShortcutTag('⌘K')` and clear button `Icons.close` when query is non-empty.
- **Inputs & Props:**
  - `controller: TextEditingController`
  - `hintText: String` (e.g., `'Search songs, scripture (⌘K)...'`)
  - `onChanged: ValueChanged<String>`
  - `onClear: VoidCallback`

#### 4. `KeyboardShortcutTag`
- **File:** `lib/studio_ui/components/common/keyboard_shortcut_tag.dart`
- **Purpose:** Subtle monospace keycap badge indicating keyboard accelerators.
- **Visual Tokens:**
  - Background: `StudioColors.elevated` (`#223143`) or `rgba(255,255,255,0.06)`.
  - Border: `StudioColors.borderLight` (`#243042`), radius `4.0px`.
  - Font: `JetBrains Mono` / monospace, `fontSize: 10.0`, `StudioColors.textSecondary`.
- **Inputs & Props:**
  - `shortcut: String` (e.g., `'⌘K'`, `'Space'`, `'⌘←'`).

#### 5. `ColorSwatchPopover`
- **File:** `lib/studio_ui/components/common/color_swatch_popover.dart`
- **Purpose:** Quick-select popover displaying church-standard highlighter and text accent colors.
- **Visual Tokens:**
  - Swatches: Gold (`#F59E0B`), Lime (`#4BE277`), Cyan (`#38BDF8`), Coral (`#FB7185`), Emerald (`#059669`).
  - Border: Circular ring with active selection checkmark.
- **Inputs & Props:**
  - `selectedColor: Color?`
  - `onColorSelected: ValueChanged<Color?>`
  - `isHighlightMode: bool` (marker vs. text foreground).

---

### 6.2 Global Shell & Navigation (`lib/studio_ui/components/navigation/`)

#### 6. `LeftNavigationRail`
- **File:** `lib/studio_ui/components/navigation/left_navigation_rail.dart`
- **Purpose:** Primary 68px width vertical workstation rail for switching modes, branding, and app preferences.
- **Visual Tokens:**
  - Width: `68.0px`, Background: `StudioColors.rail` (`#080C11`), right border: `StudioColors.border`.
  - Active Item: Vertical electric lime bar pill on the left edge (`3.0px` width) with `StudioColors.lime` icon.
  - Inactive Item: `StudioColors.textSecondary` with smooth hover fill `StudioColors.railHover`.
- **Items:**
  - Brand Logo Header (Zestage Mark)
  - Navigation Sections: Service (`Icons.queue_play_next`), Library (`Icons.library_books`), Media (`Icons.perm_media`), Team (`Icons.group`)
  - Footer: App Settings (`Icons.settings`), User Profile Avatar Chip.
- **Inputs & Props:**
  - `selectedIndex: int`
  - `onDestinationSelected: ValueChanged<int>`

#### 7. `TopHeaderBar`
- **File:** `lib/studio_ui/components/navigation/top_header_bar.dart`
- **Purpose:** 56px global application title bar hosting session breadcrumbs, desktop menus, and live broadcast switcher.
- **Visual Tokens:**
  - Height: `56.0px`, Background: `StudioColors.panel` (`#111822`), bottom border: `StudioColors.border`.
  - Breadcrumb: Session title (e.g., `"Sunday Morning Service"`) with dropdown chevron.
  - Menu Bar Group: Text pills (`File`, `Edit`, `View`, `Present`, `Tools`, `Help`).
  - Action Controls: Share button (`Icons.share`), and Live Broadcast Button (`StudioButton` with red or lime tally).
- **Inputs & Props:**
  - `serviceTitle: String`
  - `isBroadcasting: bool`
  - `onToggleBroadcast: VoidCallback`
  - `onShare: VoidCallback`
  - `onMenuAction: ValueChanged<String>`

---

### 6.3 Content Library Panel (`lib/studio_ui/components/library/`)

#### 8. `ContentLibraryPanel`
- **File:** `lib/studio_ui/components/library/content_library_panel.dart`
- **Purpose:** 280px left dock managing searchable database items (Songs, Scripture passages, Media assets).
- **Visual Tokens:**
  - Width: `280.0px`, Background: `StudioColors.panel` (`#111822`), border: `StudioColors.border`.
- **Composition:**
  - Houses `ContentFilterTabBar` at the top.
  - Houses `SearchInputField` with active live filtering.
  - Scrollable `ListView.builder` of `LibraryItemTile`.
  - Houses `SyncStatusFooter` pinned to the bottom.
- **Inputs & Props:**
  - `repository: LibraryRepository`
  - `bibleService: BibleService?`
  - `onItemAddedToService: ValueChanged<PlaylistItem>`

#### 9. `ContentFilterTabBar`
- **File:** `lib/studio_ui/components/library/content_filter_tab_bar.dart`
- **Purpose:** Segmented tab selector switching between Scripture, Songs, and Media catalogs.
- **Visual Tokens:**
  - Active tab: `StudioColors.textPrimary` with bottom lime line indicator (`2.0px`).
  - Inactive tab: `StudioColors.textSecondary` with hover lighten.
  - Badges: Pill counter indicating total items per category.
- **Inputs & Props:**
  - `selectedTabIndex: int` (0 = Songs, 1 = Scripture, 2 = Media)
  - `onTabChanged: ValueChanged<int>`

#### 10. `LibraryItemTile`
- **File:** `lib/studio_ui/components/library/library_item_tile.dart`
- **Purpose:** Individual library item row representing a song, Bible chapter/verse, or media background.
- **Visual Tokens:**
  - Hover: Background tint `StudioColors.cardHover`.
  - Leading badge: Monospace item index, key badge (e.g., `"C"`, `"G"`), or Bible book abbreviation.
  - Title: `StudioColors.textPrimary`, `FontWeight.w600`.
  - Subtitle: `StudioColors.textSecondary` (e.g., `"Bethel Music • 4 verses"`, `"NKJV • 31 verses"`).
  - Trailing action: Quick-add `+` icon button (`StudioButtonVariant.ghost`).
- **Inputs & Props:**
  - `title: String`, `subtitle: String`, `badgeText: String?`
  - `onTap: VoidCallback`
  - `onAddPressed: VoidCallback`

#### 11. `SyncStatusFooter`
- **File:** `lib/studio_ui/components/library/sync_status_footer.dart`
- **Purpose:** Bottom dock status strip showing catalog count and cloud sync state.
- **Visual Tokens:**
  - Height: `32.0px`, Background: `StudioColors.subPanel` (`#0E151E`), top border `StudioColors.border`.
  - Typography: 11px `StudioColors.textMuted`.
  - Icons: `Icons.cloud_done` in `StudioColors.lime`.
- **Inputs & Props:**
  - `totalItemCount: int`
  - `isSynced: bool`
  - `lastSyncTime: DateTime?`

---

### 6.4 Run of Show / Service Plan Panel (`lib/studio_ui/components/service_plan/`)

#### 12. `RunOfShowPanel`
- **File:** `lib/studio_ui/components/service_plan/run_of_show_panel.dart`
- **Purpose:** 330px width schedule panel managing the setlist and order of worship.
- **Visual Tokens:**
  - Width: `330.0px`, Background: `StudioColors.subPanel` (`#0E151E`), border `StudioColors.border`.
- **Composition:**
  - Houses `ServiceMetaHeader` with cumulative runtime.
  - Reorderable list of `PlaylistItemCard`.
  - Houses `AddPlaylistItemButton` at the end of the setlist.
- **Inputs & Props:**
  - `playlist: ServicePlaylist`
  - `activeItemIndex: int`
  - `onItemSelected: ValueChanged<int>`
  - `onReorder: ReorderCallback`
  - `onAddItem: VoidCallback`

#### 13. `ServiceMetaHeader`
- **File:** `lib/studio_ui/components/service_plan/service_meta_header.dart`
- **Purpose:** Header bar for the Run of Show panel displaying total duration and readiness tally.
- **Visual Tokens:**
  - Meta statistics: Cumulative duration (e.g., `"46 min"`), item count (e.g., `"6 items"`).
  - Status badge: `StudioStatusBadge(label: 'Ready', status: BadgeStatus.ready)`.
- **Inputs & Props:**
  - `totalDurationMinutes: int`
  - `itemCount: int`

#### 14. `PlaylistItemCard`
- **File:** `lib/studio_ui/components/service_plan/playlist_item_card.dart`
- **Purpose:** Draggable card for an individual service item (Song, Scripture reading, Welcome, Sermon, Video).
- **Visual Tokens:**
  - Background: `StudioColors.card` (`#161F2C`).
  - Active/Selected state: 2px border in `StudioColors.lime` (`#4BE277`) with subtle outer glow.
  - Live On-Air state: Animated audio equalizer bars indicator in `StudioColors.lime`.
  - Drag handle: Left grip dots icon (`Icons.drag_indicator`).
  - Category icon pill: Song (`Icons.music_note`), Scripture (`Icons.menu_book`), Video (`Icons.movie`).
- **Inputs & Props:**
  - `item: PlaylistItem`
  - `index: int`
  - `isSelected: bool`
  - `isLiveOnAir: bool`
  - `onTap: VoidCallback`
  - `onDelete: VoidCallback`

#### 15. `AddPlaylistItemButton`
- **File:** `lib/studio_ui/components/service_plan/add_playlist_item_button.dart`
- **Purpose:** Dashed drop-zone button to append new songs, scripture, or media cues.
- **Visual Tokens:**
  - Border: Dashed hairline in `StudioColors.borderLight`.
  - Hover: Border changes to `StudioColors.lime`, text lights up.
- **Inputs & Props:**
  - `onPressed: VoidCallback`

---

### 6.5 Sequence & Verse Workspace (`lib/studio_ui/components/sequence/`)

#### 16. `SlideSequenceList`
- **File:** `lib/studio_ui/components/sequence/slide_sequence_list.dart`
- **Purpose:** Central workstation column rendering sequential cards for verses, choruses, bridges, and scriptures.
- **Visual Tokens:**
  - Background: `StudioColors.background` (`#0D131A`).
  - Padding: `16.0px` padding with `12.0px` spacing between cards.
- **Composition:**
  - Pinned header with section title and `SlideFormattingToolbar`.
  - Scrollable sequence of `VerseSlideCard` widgets.
- **Inputs & Props:**
  - `slides: List<ProjectionSlide>`
  - `activeSlideIndex: int`
  - `onSlideSelected: ValueChanged<int>`
  - `onSlideCueLive: ValueChanged<int>`

#### 17. `VerseSlideCard`
- **File:** `lib/studio_ui/components/sequence/verse_slide_card.dart`
- **Purpose:** Interactive slide card displaying lyric/scripture text with non-destructive in-place character selection.
- **Visual Tokens:**
  - Card Surface: `StudioColors.card` (`#161F2C`).
  - Card Header: Slide index (`"01"`), section pill (`"VERSE 1"`, `"CHORUS"`), and Cue action button.
  - Active Preview Border: `StudioColors.borderActive` or subtle green border.
  - Active Selection Border: `StudioColors.accentAmber` (`#F59E0B`) when text is being highlighted.
- **Selection Behavior (Strict Convention):**
  - **Text selection MUST occur in this card**, never in the output canvas.
  - Uses `SelectableText.rich` with a transparent or custom cursor.
  - Dispatches `onSelectionChanged(TextSelection selection, String slideId)` to the formatting coordinator.
  - Renders inline annotations (highlights, custom colors, bold/italic) using `sliceTextWithAnnotations`.
- **Inputs & Props:**
  - `slide: ProjectionSlide`
  - `slideIndex: int`
  - `isActiveInPreview: bool`
  - `isActiveLive: bool`
  - `hasSelection: bool`
  - `onTap: VoidCallback`
  - `onCueLive: VoidCallback`
  - `onSelectionChanged: Function(TextSelection selection, String slideId)`

#### 18. `SlideFormattingToolbar`
- **File:** `lib/studio_ui/components/toolbar/slide_formatting_toolbar.dart`
- **Purpose:** Floating or pinned formatting bar for non-destructive lyric styling and emphasis.
- **Visual Tokens:**
  - Background: `StudioColors.elevated` (`#223143`) with `StudioColors.border` border and shadow.
  - Height: `44.0px`, rounded corners (`8.0px`).
- **Controls & Actions:**
  - Font Family Dropdown (`Cormorant Garamond`, `Inter`, `Cinzel`, `Montserrat`).
  - Font Size Dropdown (`24`, `32`, `40`, `48`, `56`).
  - Style Toggle Buttons: Bold (**B**), Italic (*I*), Strikethrough (~S~), Underline (<u>U</u>).
  - Text Color Picker trigger with current color dot.
  - Marker Highlighter trigger (Gold, Lime, Cyan, Coral, Emerald).
  - Text Alignment Toggles (Left, Center, Right).
  - Selection Clear Button (disables when no range is selected).
- **Inputs & Props:**
  - `hasActiveSelection: bool`
  - `selectedSnippet: String`
  - `currentFontFamily: String`
  - `currentFontSize: double`
  - `isBold: bool`, `isItalic: bool`, `isStrikethrough: bool`
  - `textAlign: TextAlign`
  - `onFontFamilyChanged: ValueChanged<String>`
  - `onFontSizeChanged: ValueChanged<double>`
  - `onToggleBold: VoidCallback`
  - `onToggleItalic: VoidCallback`
  - `onToggleStrikethrough: VoidCallback`
  - `onApplyTextColor: ValueChanged<Color?>`
  - `onApplyHighlight: ValueChanged<Color?>`
  - `onClearSelection: VoidCallback`

---

### 6.6 Presentation Canvas & Stage Monitor (`lib/studio_ui/components/canvas/` & `lib/rendering/canvas/`)

#### 19. `SanctuaryPreviewCanvas`
- **File:** `lib/studio_ui/components/canvas/sanctuary_preview_canvas.dart`
- **Purpose:** High-fidelity 16:9 aspect ratio projection monitor rendering the exact visual feed for the audience or stage display.
- **Visual Tokens:**
  - Aspect Ratio: `16 / 9`, Border radius: `12.0px`.
  - Stage Gradient Background: Radial gradient using `StudioColors.stageGradientCenter` (`#0D3B24`), `StudioColors.stageGradientMid` (`#082417`), and `StudioColors.stageGradientOuter` (`#04120B`).
  - Top Badge: `"STAGE SCREEN PREVIEW"` pill in `StudioColors.deepGreen` with lime border.
  - Slide Counter: Bottom right indicator (e.g., `"1 / 4"`).
- **Behavior (Strict Convention):**
  - Text in the canvas is strictly **presentation only** (`Text.rich` or custom painter). **No text selection or typing is allowed in the canvas**.
  - Uses `SlideFormattedTextPainter` from `lib/rendering/canvas/outlined_text_painter.dart` to render sharp vector text with stroke outlines and marker highlight boxes.
- **Inputs & Props:**
  - `slide: ProjectionSlide`
  - `currentSlideIndex: int`
  - `totalSlideCount: int`
  - `onClearAnnotations: VoidCallback`

#### 20. `SlideFormattedTextPainter`
- **File:** `lib/rendering/canvas/outlined_text_painter.dart`
- **Purpose:** Core vector rendering engine for worship slides and scripture projection.
- **Capabilities:**
  - Binary search auto-fit font sizing inside any bounding box.
  - Multi-pass rendering: Vector stroke outline pass + interior fill pass.
  - Geometric rounded marker highlighter boxes via `TextPainter.getBoxesForSelection`.
  - Pastor Spotlight dimming on unselected spans.
  - Superscript Bible verse numerals and transposed inline `[G]` musical chords.
- **Inputs & Props:**
  - `rawText: String`
  - `verseNumber: int?`
  - `showChords: bool`
  - `chordTransposeSemitones: int`
  - `annotations: List<VerseAnnotation>`
  - `maxFontSize: double`, `minFontSize: double`
  - `outlineStrokeWidth: double`
  - `textAlign: TextAlign`

#### 21. `PlaybackControlBar`
- **File:** `lib/studio_ui/components/playback/playback_control_bar.dart`
- **Purpose:** Transport strip located directly under the preview canvas for real-time presentation control.
- **Visual Tokens:**
  - Height: `48.0px`, Background: `StudioColors.panel` (`#111822`), border: `StudioColors.border`.
- **Controls:**
  - Previous Slide Button (`Icons.skip_previous`, shortcut `⌘←`).
  - Next Slide Button (`Icons.skip_next`, shortcut `⌘→` or `Space`).
  - Blank / Blackout Toggle Button (`StudioButtonVariant.danger`, shortcut `B`).
  - Present Live Trigger Button (`StudioButtonVariant.primary`, `'Present'`).
- **Inputs & Props:**
  - `canGoPrevious: bool`
  - `canGoNext: bool`
  - `isBlanked: bool`
  - `onPrevious: VoidCallback`
  - `onNext: VoidCallback`
  - `onToggleBlank: VoidCallback`
  - `onPresentLive: VoidCallback`

#### 22. `UpNextCueDrawer`
- **File:** `lib/studio_ui/components/playback/up_next_cue_drawer.dart`
- **Purpose:** Compact cue preview strip showing the next slide or next service item coming down the pipeline.
- **Visual Tokens:**
  - Height: `56.0px`, Background: `StudioColors.subPanel` (`#0E151E`), border: `StudioColors.border`.
  - Thumbnail: Scaled 16:9 thumbnail preview of upcoming text.
  - Label: `"UP NEXT"` uppercase tag in `StudioColors.textMuted`.
  - Title: Next verse name or next item title.
  - Advance action: Fast-forward arrow button.
- **Inputs & Props:**
  - `nextSlide: ProjectionSlide?`
  - `nextItemTitle: String?`
  - `onAdvanceToNext: VoidCallback`

---

### 6.7 State Management & Event Flow Between Components

To maintain decoupling across components:
1. **Selection Flow:**
   `VerseSlideCard` catches user selection via `onSelectionChanged` $\rightarrow$ passes range & slide ID to state coordinator $\rightarrow$ updates `SlideFormattingToolbar` (enabling styling actions).
2. **Annotation Flow:**
   `SlideFormattingToolbar` invokes formatting callback $\rightarrow$ creates or updates `VerseAnnotation` in `BroadcastHub` / model $\rightarrow$ `VerseSlideCard` and `SanctuaryPreviewCanvas` re-render via `SlideFormattedTextPainter`.
3. **Transport Flow:**
   `PlaybackControlBar` triggers next/previous/cue $\rightarrow$ updates active indices $\rightarrow$ triggers page animations in `SlideSequenceList` and `SanctuaryPreviewCanvas`.
4. **Immutability:**
   All components must accept immutable model classes (`ProjectionSlide`, `PlaylistItem`, `VerseAnnotation`). Never mutate slide objects inside widget trees.

---

## 7. Mandatory Git Branching & Merge Approval Workflow

To ensure strict code isolation and release discipline across all human contributors and AI agents:
1. **Mandatory Branch Creation:**
   - Before commencing work on **ANY** feature, milestone, or refactoring task, a new dedicated branch MUST be created branching off `dev` (e.g. `feature/<name>` or `milestone/<number>-<name>`).
   - Work and commits must **NEVER** be committed directly to `dev` or `main`/`master`.
2. **Feature Isolation & Verification:**
   - All implementation, unit tests, widget tests, and code edits must take place on the feature branch.
   - The branch must pass `flutter analyze` with 0 issues and `flutter test` with 100% passing tests before being eligible for merge consideration.
3. **Dev Merge Approval Gate:**
   - When work on a feature branch is complete, merging back to `dev` is performed **ONLY upon explicit user approval**. Never auto-merge to `dev`.
4. **Main Branch Protection:**
   - The `main` (or `master`) branch can **ONLY** be updated via a Pull Request (PR) from the `dev` branch.
   - Never merge feature branches directly into `main`.

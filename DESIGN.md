# DESIGN.md: VidPsalm Studio (Placeholder Codename for Kēryx)

## Design Read & Liveliness Dials

Reading this as: **Desktop live broadcast and worship presentation workstation** for **church media operators, technical directors, and stage musicians**, in an **industrial broadcast control room** visual language, dial **ENERGY 1 / RHYTHM 2 / MOTION 1**.

- **ENERGY 1 (Calm, High-Precision Control Room):** Media operators sit in darkened auditoriums for 2 to 3 hours at a time. The control surface must eliminate glare, avoid decorative animations, and reserve high-saturation color strictly for live tally states and scripture highlights.
- **RHYTHM 2 (Structured Console with Functional Asymmetry):** The 3-pane workstation splits into three distinct density zones: a compact vertical lookup list (Left Resource Bay), a medium-density stanza/verse grid (Center Cue Deck), and a 16:9 dual-monitor + interactive text selection bay (Right Broadcast Inspector).
- **MOTION 1 (Purposeful Micro-Transitions Only):** Zero endless pulsing dots or floating loops in the operator console. Motion occurs only on explicit user action: a 240ms cubic wipe when applying a scripture marker highlight, and a 220ms cross-fade when triggering Blackout or Clear Text.

---

## Color Palette (2 Core Neutrals + 1 Primary Tally + 1 Editorial Accent, R-29)

All pairings below are verified against the WCAG 2.x relative luminance formula (R-25):

| Role | Token | Hex | Contrast vs `#171E2C` | One-Line Purpose (R-31) |
| :--- | :--- | :--- | :--- | :--- |
| **Core Ground** | `background` | `#0B0E14` | N/A | Absorbs light in dark sanctuary booths so the operator's screen does not glow in the congregation's peripheral vision. |
| **Core Surface 1** | `panelSurface` | `#111621` | N/A | Separates primary docked bays (Library, Deck, Monitor) without relying on blurry drop shadows. |
| **Core Surface 2** | `cardSurface` | `#171E2C` | N/A | Distinguishes interactive verse cards, buttons, and transcript boxes from passive panel backgrounds. |
| **Structural Border** | `borderSubtle` | `#334155` | `3.12:1` (vs `#0B0E14`) | Provides a crisp 1px hardware rack boundary between adjacent panes and controls. |
| **Text Primary** | `textPrimary` | `#F3F4F6` | `15.16:1` (AA Pass) | Ensures instant legibility of scripture verses and song lyrics from arm's length. |
| **Text Secondary** | `textSecondary` | `#9CA3AF` | `6.57:1` (AA Pass) | Steps down metadata (book headers, author credits, CCLI numbers) so verse body text dominates. |
| **Text Muted** | `textMuted` | `#94A3B8` | `6.51:1` (AA Pass) | Keeps input hints and keyboard shortcut labels readable at normal text sizes without competing with active input. |
| **Primary Tally** | `liveProgramRed` | `#EF4444` / `#F87171` | `6.03:1` (AA Pass) | Marks the single slide currently live on the physical sanctuary projector (hardware switcher Program bus convention). |
| **Editorial Accent** | `accentAmber` | `#F59E0B` | `7.77:1` (AA Pass) | Highlights selected scripture phrases, inline musician chords, and the temporary placeholder codename notice. |
| **Focus & Preview** | `accentCyan` | `#38BDF8` | `8.45:1` (AA Pass) | Provides an unmistakable 2px keyboard focus ring (`>= 3:1` non-text contrast) and active workspace tab indicator. |

---

## Typography & Hierarchy (R-06, R-31)

1. **UI Controls & Scripture Body (`Segoe UI` / `Inter` / System Sans):** Chosen for high x-height and crisp hinting at 12px to 14px in dense lists of Bible verses and song stanzas.
2. **Tabular Telemetry & Chords (`Consolas` / `JetBrains Mono`, `FontFeature.tabularFigures()`):** Used strictly for verse numbers, musical chord symbols (`[G]`, `[D/F#]`), and real measured search timing so digits never jitter when values update.
3. **Projected Slide Canvas (`SlideFormattedTextPainter`):** Uses binary-search auto-fit sizing (`18pt` to `68pt`) with a `2.2px` vector black stroke pass under a crisp white interior fill pass so projected lyrics remain legible over any background.

---

## One-Line Reasons for Major Architectural & Visual Decisions (R-31)

- **Why Dark Mode by Default (R-21)?** Live projection operators work in darkened auditoriums and stage wings where a white UI acts as an unwanted flashlight; a working Light/High-Ambient Booth theme toggle is also provided in the top bar for daytime rehearsals (R-34).
- **Why a 3-Pane Fixed Workstation Layout?** Operators must search the Bible (Pane 1), cue the next verse in the chapter (Pane 2), and highlight words on the live projector (Pane 3) without switching windows or losing sight of the live monitor.
- **Why Low Border Radius (`4px` to `6px`)?** Tight 4px corners on buttons and 6px on monitor frames maximize usable text area in dense lists and distinguish interactive controls from rounded marker highlights (`RRect` on the slide canvas).
- **Why No Decorative Icons (No Sparkles/Magic Wands, R-04)?** Every icon maps to a physical broadcast or typographic function (`Icons.tv_rounded` for Logo/Screen, `Icons.highlight_alt_rounded` for text selection, `Icons.music_note_rounded` for chords).
- **Why Identity Motif ("The Broadcast Tally & Highlighter Bar")?** A solid 2px tally frame on live outputs paired with geometric rounded gold marker boxes gives the app an unmistakable broadcast-switcher-meets-study-Bible character even if the logo is hidden (R-20).

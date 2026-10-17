# Slide Rendering & Live Scripture Annotation Specification

---

## 1. Normalized Virtual Coordinate System (`10000 × 10000`)

To maintain 100% layout compatibility with legacy VideoPsalm (`VideoPsalm.ScreenControl` / `DesignerCanvas`) while supporting arbitrary display resolutions (720p, 1080p, 1440p, 4K, and tiny UI thumbnails), all slide element regions are defined in a resolution-independent **`10000 × 10000`** virtual coordinate space.

### Coordinate Transformation Formula
Given any target canvas size $(W, H)$ in logical pixels:
$$\text{scaleX} = \frac{W}{10000.0}, \quad \text{scaleY} = \frac{H}{10000.0}$$

A virtual rectangle $R_v = (X_v, Y_v, W_v, H_v)$ maps to screen pixels as:
$$R_s = \text{Rect.fromLTWH}(X_v \cdot \text{scaleX},\; Y_v \cdot \text{scaleY},\; W_v \cdot \text{scaleX},\; H_v \cdot \text{scaleY})$$

### Default Region Presets
| Region | Full-Screen Preset $(X_v, Y_v, W_v, H_v)$ | Lower-Third Preset $(X_v, Y_v, W_v, H_v)$ | Purpose |
| :--- | :--- | :--- | :--- |
| **Header** | `(500, 400, 9000, 900)` | `(500, 6800, 9000, 600)` | Book/Chapter:Verse reference or Song Title + Stanza Tag |
| **Body** | `(600, 1400, 8800, 7400)` | `(500, 7450, 9000, 1950)` | Main Bible Verse text or Song Lyrics + Inline Chords |
| **Footer** | `(500, 8950, 9000, 650)` | `(500, 9450, 9000, 350)` | Copyright, Author, CCLI License #, Translation Badge |

---

## 2. Layer Compositor (`VirtualSlideCanvas`)

Each `VirtualSlideCanvas` composites 4 isolated hardware-accelerated layers:

```mermaid
flowchart TD
    Root["VirtualSlideCanvas (AspectRatio 16:9 / Target Ratio)"]
    Root --> L0["Layer 0: BackgroundLayer (RepaintBoundary)<br/>Solid / Gradient / Image / MediaKit Video / GLSL Shader"]
    Root --> L1["Layer 1: Backdrop Dimmer / Vignette<br/>Configurable Tint + Blur (BackdropFilter optional)"]
    Root --> L2["Layer 2: SlideTextOverlay (RepaintBoundary)<br/>Header + Body (OutlinedText + Highlights + Chords) + Footer"]
    Root --> L3["Layer 3: Live Transition & Panic Overlay<br/>Blackout Fade / Logo Overlay / Alert Banner"]
```

---

## 3. High-Contrast `OutlinedText` & Auto-Fit Typography Engine

Projected text must be effortless to read from 100+ feet away over bright moving backgrounds.

### 3.1 Auto-Fit Binary Search Sizing
When rendering text inside `rectBody`:
1. Start with bounds `[minFontSize = 14.0 * scaleY, maxFontSize = style.baseFontSize * scaleY]`.
2. Perform a 6-step binary search (`< 0.15ms` execution time) using Flutter's `TextPainter`:
   * Measure `textPainter.layout(maxWidth: rectBody.width)`.
   * Check if `textPainter.height <= rectBody.height` and no single word overflows horizontally.
3. Lock the optimal font size $F_{\text{opt}}$ and cache the layout until either the slide content, annotation state, or canvas size changes.

### 3.2 Multi-Pass Vector Stroke + Shadow Rendering
To replicate and improve upon WPF's `DrawingContext.DrawGeometry`:
1. **Pass 1 (Drop Shadow):** Painted via `Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(2, 3))` or an offset background `TextPainter`.
2. **Pass 2 (Vector Outline Stroke):** Painted using a `Paint()..style = PaintingStyle.stroke..strokeWidth = strokeWidth..strokeJoin = StrokeJoin.round` in the foreground `TextStyle` before drawing the fill pass.
3. **Pass 3 (Character Fill + Span Formatting):** Draws the crisp interior fill of each glyph, applying any live user color overrides.

---

## 4. Live Interactive Scripture Emphasis Specification

This subsystem enables the operator to select any portion of a live Bible verse (or song stanza) and apply rich, animated emphasis in real time.

### 4.1 Domain Model (`VerseAnnotation`)

```dart
enum EmphasisType {
  markerHighlight, // Rounded highlighter box behind the selected words
  textColor,       // Custom foreground glyph color (e.g., Gold, Coral, Cyan)
  italic,          // Italic font style
  bold,            // Extra-bold font weight
  underline,       // Animated accent underline beneath the words
  spotlightDim,    // Dims all UNSELECTED text in the verse to 35% opacity
}

class VerseAnnotation {
  final String id;
  final int startOffset; // Inclusive character index in raw verse string
  final int endOffset;   // Exclusive character index in raw verse string
  final Set<EmphasisType> types;
  final int? customTextColorArgb;
  final int? customHighlightColorArgb;
  final DateTime createdAt;

  const VerseAnnotation({
    required this.id,
    required this.startOffset,
    required this.endOffset,
    required this.types,
    this.customTextColorArgb,
    this.customHighlightColorArgb,
    required this.createdAt,
  });
}
```

### 4.2 Non-Destructive Span Slicing Algorithm
Given a raw verse string $S$ of length $N$ and a list of active `VerseAnnotation` objects $A = \{a_1, a_2, \dots, a_k\}$:
1. **Boundary Collection:** Collect all unique offset boundaries $\{0, N\} \cup \{a_i.\text{startOffset}, a_i.\text{endOffset}\}$ sorted in ascending order.
2. **Interval Segmentation:** For each adjacent pair $[p_j, p_{j+1})$, find all annotations covering that interval.
3. **Style Resolution:**
   * Check if **any** active annotation in $A$ has `EmphasisType.spotlightDim`.
   * If `spotlightDim` is active and interval $[p_j, p_{j+1})$ is **not** covered by any annotation, multiply its base text opacity by `0.35` (dimming unselected words).
   * If the interval **is** covered by one or more annotations, merge their styles (`fontWeight: FontWeight.w800`, `fontStyle: FontStyle.italic`, `color: customTextColor`, etc.) into a `TextSpan`.

### 4.3 Animated Rounded Marker Highlight (`CustomPainter`)
Standard `TextStyle.backgroundColor` produces harsh, unpadded rectangles that clip ascenders/descenders and cannot be animated smoothly. Instead, our `SlideTextPainter` renders marker highlights geometrically:

1. Lay out the full `TextSpan` tree using `TextPainter`.
2. For each annotation with `EmphasisType.markerHighlight` (or `EmphasisType.underline`):
   * Query `List<TextBox> boxes = textPainter.getBoxesForSelection(TextSelection(baseOffset: a.startOffset, extentOffset: a.endOffset))`.
   * Merge adjacent `TextBox` rectangles on the same line and inflate horizontally by `6.0 * scaleX` and vertically by `2.0 * scaleY`.
   * Apply the annotation's entrance animation progress $t \in [0.0, 1.0]$ (250ms `Curves.easeOutCubic` wipe from left to right):
     $$W_{\text{animated}} = R_{\text{box}}.\text{width} \times t$$
   * Draw `RRect.fromRectAndRadius(animatedRect, Radius.circular(8.0 * scaleY))` behind the text pass using the selected highlighter color (e.g., Warm Gold `#F59E0B` at 85% opacity).

### 4.4 Operator UX & Keyboard Workflow
Inside the **Live Monitor Panel**:
1. The operator sees an interactive transcript card of the currently live verse right below the visual slide preview (or can drag directly over the interactive preview).
2. **Mouse Drag Selection:** Selecting any text range immediately reveals a floating `QuickFormatToolbar` above the selection and arms single-key shortcuts:

| Shortcut / Action | Effect Applied to Selected Text |
| :--- | :--- |
| **`1`** or 🟨 **Gold Highlight** | Applies `markerHighlight` (Warm Gold `#F59E0B`) + bold text |
| **`2`** or 🎨 **Gold Text** | Applies `textColor` (`#FDE047` Bright Gold) + `bold` |
| **`3`** or 🎨 **Cyan / Accent Text** | Applies `textColor` (`#38BDF8` Sky Cyan) |
| **`4`** or 🔦 **Pastor Spotlight** | Toggles `spotlightDim` (dims the rest of the verse so only selected words shine) |
| **`I`** / **`B`** / **`U`** | Toggles `italic`, `bold`, or animated `underline` on the selection |
| **`Backspace`** / **`Delete`** | Removes formatting from the current selection |
| **`Esc`** or 🧹 **Clear All** | Smoothly fades out all live annotations on the current verse |

---

## 5. Multi-Output Semantic Adaptation

Because `VerseAnnotation` is transmitted as semantic metadata rather than a pre-flattened bitmap:
* **Main Projector (Full Screen):** Renders the animated rounded marker box, drop shadows, and Pastor Spotlight dimming.
* **Livestream Lower-Third (NDI / OBS):** Automatically adapts `markerHighlight` into high-contrast **Bold Gold Text** (or a subtle bottom accent bar) if the lower-third theme prefers transparent backgrounds without solid boxes.
* **Stage Monitor:** Highlights the emphasized words in high-visibility yellow so the speaker or worship leader sees the operator's emphasis in real time.

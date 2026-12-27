import 'package:material_ui/material_ui.dart';
import '../../domain/models/song_models.dart';
import '../../domain/models/verse_annotation.dart';

/// Callback signature when an annotation is created, updated, or removed on a slide.
typedef OnAnnotationChanged = void Function(
  String slideId,
  int slideIndex,
  VerseAnnotation annotation,
);

typedef OnClearAnnotations = void Function(String slideId, int slideIndex);

/// High-performance controller managing text styling state and character-level
/// verse selections without causing UI jank or unneeded widget rebuilds.
class SlideFormattingController extends ChangeNotifier {
  // Active typography state
  String _fontFamily = 'Cormorant Garamond';
  double _fontSize = 32.0;
  bool _isBold = true;
  bool _isItalic = false;
  bool _isStrikethrough = false;
  TextAlign _textAlign = TextAlign.center;
  Color? _customTextColor;

  // Active selection state
  TextSelection _currentSelection = const TextSelection.collapsed(offset: -1);
  String? _selectionSlideId;
  int? _selectionSlideIndex;
  String _rawSlideBody = '';
  bool _selectionIsSong = false;
  List<VerseAnnotation> _activeSlideAnnotations = const [];

  // Getters
  String get fontFamily => _fontFamily;
  double get fontSize => _fontSize;
  bool get isBold => _isBold;
  bool get isItalic => _isItalic;
  bool get isStrikethrough => _isStrikethrough;
  TextAlign get textAlign => _textAlign;
  Color? get customTextColor => _customTextColor;

  TextSelection get currentSelection => _currentSelection;
  String? get selectionSlideId => _selectionSlideId;
  int? get selectionSlideIndex => _selectionSlideIndex;
  List<VerseAnnotation> get activeSlideAnnotations => _activeSlideAnnotations;

  bool get hasActiveSelection {
    return _selectionSlideId != null &&
        _currentSelection.isValid &&
        !_currentSelection.isCollapsed &&
        _currentSelection.start != _currentSelection.end;
  }

  int get selectionStart {
    if (!hasActiveSelection) return -1;
    final a = _currentSelection.start;
    final b = _currentSelection.end;
    return a < b ? a : b;
  }

  int get selectionEnd {
    if (!hasActiveSelection) return -1;
    final a = _currentSelection.start;
    final b = _currentSelection.end;
    return a < b ? b : a;
  }

  String get selectedTextSnippet {
    if (!hasActiveSelection || _rawSlideBody.isEmpty) return '';
    final clean = _selectionIsSong
        ? ChordParser.stripChords(_rawSlideBody)
        : _rawSlideBody;
    final start = selectionStart.clamp(0, clean.length);
    final end = selectionEnd.clamp(0, clean.length);
    if (start >= end) return '';
    return clean.substring(start, end);
  }

  /// Evaluates all emphasis types active on the current selection.
  Set<EmphasisType> get activeSelectionEmphasisTypes {
    if (!hasActiveSelection) return const {};
    final start = selectionStart;
    final end = selectionEnd;
    final types = <EmphasisType>{};
    for (final a in _activeSlideAnnotations) {
      if (a.isValid && a.startOffset < end && a.endOffset > start) {
        types.addAll(a.types);
      }
    }
    return types;
  }

  bool isEmphasisActiveOnSelection(EmphasisType type) {
    return activeSelectionEmphasisTypes.contains(type);
  }

  bool get isSelectionBold =>
      hasActiveSelection ? isEmphasisActiveOnSelection(EmphasisType.bold) : _isBold;

  bool get isSelectionItalic =>
      hasActiveSelection ? isEmphasisActiveOnSelection(EmphasisType.italic) : _isItalic;

  bool get isSelectionStrikethrough =>
      hasActiveSelection
          ? isEmphasisActiveOnSelection(EmphasisType.strikethrough)
          : _isStrikethrough;

  bool get isSelectionUnderline =>
      hasActiveSelection
          ? isEmphasisActiveOnSelection(EmphasisType.underline)
          : false;

  int? get selectionTextColorArgb {
    if (!hasActiveSelection) return null;
    final start = selectionStart;
    final end = selectionEnd;
    for (final a in _activeSlideAnnotations) {
      if (a.isValid &&
          a.startOffset < end &&
          a.endOffset > start &&
          a.customTextColorArgb != null) {
        return a.customTextColorArgb;
      }
    }
    return null;
  }

  int? get selectionHighlightColorArgb {
    if (!hasActiveSelection) return null;
    final start = selectionStart;
    final end = selectionEnd;
    for (final a in _activeSlideAnnotations) {
      if (a.isValid &&
          a.startOffset < end &&
          a.endOffset > start &&
          a.customHighlightColorArgb != null) {
        return a.customHighlightColorArgb;
      }
    }
    return null;
  }

  /// Updates active slide annotations from source and notifies UI listeners.
  void updateActiveSlideAnnotations(List<VerseAnnotation> annotations) {
    _activeSlideAnnotations = annotations;
    notifyListeners();
  }

  /// Updates text selection smoothly. Avoids notifying if offsets did not change.
  void setSelection({
    required TextSelection selection,
    required String slideId,
    required int slideIndex,
    required String rawSlideBody,
    bool isSong = false,
    List<VerseAnnotation>? annotations,
  }) {
    final sameAnnotations = annotations == null ||
        (_activeSlideAnnotations.length == annotations.length &&
            _activeSlideAnnotations == annotations);

    if (_selectionSlideId == slideId &&
        _selectionSlideIndex == slideIndex &&
        _currentSelection.start == selection.start &&
        _currentSelection.end == selection.end &&
        _rawSlideBody == rawSlideBody &&
        _selectionIsSong == isSong &&
        sameAnnotations) {
      return;
    }

    _currentSelection = selection;
    _selectionSlideId = slideId;
    _selectionSlideIndex = slideIndex;
    _rawSlideBody = rawSlideBody;
    _selectionIsSong = isSong;
    if (annotations != null) {
      _activeSlideAnnotations = annotations;
    }
    notifyListeners();
  }

  /// Clears active selection without disrupting the UI.
  void clearSelection() {
    if (!hasActiveSelection && _selectionSlideId == null) return;
    _currentSelection = const TextSelection.collapsed(offset: -1);
    _selectionSlideId = null;
    _selectionSlideIndex = null;
    _rawSlideBody = '';
    notifyListeners();
  }

  // Typography state mutators
  void setFontFamily(String family) {
    if (_fontFamily == family) return;
    _fontFamily = family;
    notifyListeners();
  }

  void setFontSize(double size) {
    if (_fontSize == size) return;
    _fontSize = size;
    notifyListeners();
  }

  void toggleBold() {
    _isBold = !_isBold;
    notifyListeners();
  }

  void toggleItalic() {
    _isItalic = !_isItalic;
    notifyListeners();
  }

  void toggleStrikethrough() {
    _isStrikethrough = !_isStrikethrough;
    notifyListeners();
  }

  void setTextAlign(TextAlign align) {
    if (_textAlign == align) return;
    _textAlign = align;
    notifyListeners();
  }

  void setCustomTextColor(Color? color) {
    if (_customTextColor == color) return;
    _customTextColor = color;
    notifyListeners();
  }

  /// Builds a [VerseAnnotation] for the active character selection.
  VerseAnnotation? createAnnotationForSelection({
    required Set<EmphasisType> types,
    int? customTextColorArgb,
    int? customHighlightColorArgb,
  }) {
    if (!hasActiveSelection) return null;
    return VerseAnnotation(
      id: 'ann_${DateTime.now().microsecondsSinceEpoch}',
      startOffset: selectionStart,
      endOffset: selectionEnd,
      types: types,
      customTextColorArgb: customTextColorArgb,
      customHighlightColorArgb: customHighlightColorArgb,
      createdAt: DateTime.now(),
    );
  }

  /// Toggles an [EmphasisType] on the current selection while preserving/accumulating
  /// all other formatting on that selection and slide.
  List<VerseAnnotation>? toggleEmphasisForSelection(EmphasisType type) {
    if (!hasActiveSelection) return null;
    final updated = threadFormattingOnRange(
      annotations: _activeSlideAnnotations,
      startOffset: selectionStart,
      endOffset: selectionEnd,
      toggleType: type,
    );
    _activeSlideAnnotations = updated;
    notifyListeners();
    return updated;
  }

  /// Sets or updates the marker highlight color on the current selection while
  /// preserving all other formatting on that selection and slide.
  List<VerseAnnotation>? setHighlightColorForSelection(int argb) {
    if (!hasActiveSelection) return null;
    final updated = threadFormattingOnRange(
      annotations: _activeSlideAnnotations,
      startOffset: selectionStart,
      endOffset: selectionEnd,
      setHighlightColorArgb: argb,
    );
    _activeSlideAnnotations = updated;
    notifyListeners();
    return updated;
  }

  /// Sets or updates the text color on the current selection while preserving
  /// all other formatting on that selection and slide.
  List<VerseAnnotation>? setTextColorForSelection(int argb) {
    if (!hasActiveSelection) return null;
    final updated = threadFormattingOnRange(
      annotations: _activeSlideAnnotations,
      startOffset: selectionStart,
      endOffset: selectionEnd,
      setTextColorArgb: argb,
    );
    _activeSlideAnnotations = updated;
    notifyListeners();
    return updated;
  }

  /// Clears formatting exclusively from the active text selection while leaving
  /// annotations on the rest of the slide intact.
  List<VerseAnnotation>? clearSelectionFormatting() {
    if (!hasActiveSelection) return null;
    final updated = threadFormattingOnRange(
      annotations: _activeSlideAnnotations,
      startOffset: selectionStart,
      endOffset: selectionEnd,
      clearAll: true,
    );
    _activeSlideAnnotations = updated;
    notifyListeners();
    return updated;
  }
}


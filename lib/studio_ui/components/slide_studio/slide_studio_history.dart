import '../../../domain/models/presentation_deck.dart';

/// Immutable snapshot of deck state + active slide index for Undo/Redo.
class SlideStudioSnapshot {
  final PresentationDeck deck;
  final int activeSlideIndex;

  const SlideStudioSnapshot({
    required this.deck,
    required this.activeSlideIndex,
  });
}

/// Bounded undo/redo stack for [SlideStudioModal].
///
/// Coalesces rapid typing edits within [coalesceWindow] so pressing Ctrl+Z
/// reverts meaningful authoring edits rather than single keystrokes.
class SlideStudioHistory {
  final int maxEntries;
  final Duration coalesceWindow;

  final List<SlideStudioSnapshot> _undoStack = [];
  final List<SlideStudioSnapshot> _redoStack = [];
  DateTime? _lastTypingPush;
  String? _lastTypingKey;

  SlideStudioHistory({
    this.maxEntries = 50,
    this.coalesceWindow = const Duration(milliseconds: 900),
  });

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  int get undoCount => _undoStack.length;
  int get redoCount => _redoStack.length;

  /// Records [snapshot] onto the undo stack before a mutation.
  ///
  /// Pass a [typingKey] (e.g. `'header:slide_1'`) for continuous text field
  /// edits so consecutive keystrokes within [coalesceWindow] share one undo
  /// boundary. Structural actions (add/delete/reorder/smart-paste/background)
  /// omit [typingKey] and always push a fresh boundary.
  void recordBeforeChange(
    SlideStudioSnapshot snapshot, {
    String? typingKey,
  }) {
    final now = DateTime.now();
    if (typingKey != null &&
        typingKey == _lastTypingKey &&
        _lastTypingPush != null &&
        now.difference(_lastTypingPush!) < coalesceWindow &&
        _undoStack.isNotEmpty) {
      _lastTypingPush = now;
      _redoStack.clear();
      return;
    }

    _undoStack.add(snapshot);
    if (_undoStack.length > maxEntries) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    _lastTypingKey = typingKey;
    _lastTypingPush = typingKey != null ? now : null;
  }

  /// Pops the previous snapshot and saves [current] onto the redo stack.
  SlideStudioSnapshot? undo(SlideStudioSnapshot current) {
    if (_undoStack.isEmpty) return null;
    final previous = _undoStack.removeLast();
    _redoStack.add(current);
    _lastTypingKey = null;
    _lastTypingPush = null;
    return previous;
  }

  /// Restores the next snapshot from the redo stack and pushes [current] back
  /// onto the undo stack.
  SlideStudioSnapshot? redo(SlideStudioSnapshot current) {
    if (_redoStack.isEmpty) return null;
    final next = _redoStack.removeLast();
    _undoStack.add(current);
    _lastTypingKey = null;
    _lastTypingPush = null;
    return next;
  }

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
    _lastTypingKey = null;
    _lastTypingPush = null;
  }
}

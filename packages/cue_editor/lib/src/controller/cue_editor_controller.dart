import 'package:flutter/widgets.dart';

import '../model/cue_document.dart';
import 'attributed_text_editing_controller.dart';

/// Per-block runtime editing state owned by [CueEditorController].
class CueBlockRuntime {
  CueBlockRuntime({
    required this.textController,
    required this.focusNode,
    required this.undoController,
  });

  final AttributedTextEditingController textController;
  final FocusNode focusNode;
  final UndoHistoryController undoController;

  void dispose() {
    textController.dispose();
    focusNode.dispose();
    undoController.dispose();
  }
}

/// Central state controller coordinating [CueEditorToolbar] and [CueEditorView].
///
/// Tracks the active [CueDocument], per-block text/selection/undo controllers,
/// active & live block IDs, guarded read-only unlock state, and formatting
/// operations that preserve span offsets across text edits.
class CueEditorController extends ChangeNotifier {
  CueEditorController({
    CueDocument? initialDocument,
    String? activeBlockId,
    String? liveBlockId,
    this.onBeforeUnlockEdit,
    this.onBlockCued,
    this.onBlockAdded,
    this.onBlockTextChanged,
    this.onBlockSpansChanged,
    this.onDocumentChanged,
  }) : _document = initialDocument ?? const CueDocument(id: 'empty') {
    _activeBlockId = activeBlockId;
    _liveBlockId = liveBlockId;
    _rebuildRuntimes(preserveExisting: false);
  }

  /// Guard hook invoked when a user attempts to edit a `readOnly` block
  /// (e.g. a Bible verse). Return `true` to unlock editing for that block.
  Future<bool> Function(CueBlock block)? onBeforeUnlockEdit;

  /// Fired when a block is cued On Air (click header or Cue button).
  void Function(int index, CueBlock block)? onBlockCued;

  /// Fired when a new block is appended via [addBlock].
  void Function(int index, CueBlock block)? onBlockAdded;

  /// Fired whenever a block's text changes (with spans already shifted).
  void Function(int index, CueBlock block)? onBlockTextChanged;

  /// Fired whenever a block's formatting spans change.
  void Function(int index, CueBlock block)? onBlockSpansChanged;

  /// Fired whenever the document changes (text or spans).
  void Function(CueDocument document)? onDocumentChanged;

  CueDocument _document;
  String? _activeBlockId;
  String? _liveBlockId;
  final Set<String> _unlockedBlockIds = <String>{};
  final Map<String, CueBlockRuntime> _runtimes = <String, CueBlockRuntime>{};

  String? _selectionBlockId;
  TextSelection _activeSelection = const TextSelection.collapsed(offset: -1);
  bool _suppressTextListener = false;
  int _spanCounter = 0;

  CueDocument get document => _document;
  List<CueBlock> get blocks => _document.blocks;
  String? get activeBlockId => _activeBlockId;
  String? get liveBlockId => _liveBlockId;
  String? get selectionBlockId => _selectionBlockId;
  TextSelection get activeSelection => _activeSelection;

  CueBlock? get activeBlock => blockById(_activeBlockId);
  CueBlock? get selectionBlock => blockById(_selectionBlockId);

  bool get hasSelection =>
      _selectionBlockId != null &&
      _activeSelection.isValid &&
      !_activeSelection.isCollapsed &&
      _activeSelection.start != _activeSelection.end;

  int get selectionStart {
    if (!hasSelection) return -1;
    return _activeSelection.start < _activeSelection.end
        ? _activeSelection.start
        : _activeSelection.end;
  }

  int get selectionEnd {
    if (!hasSelection) return -1;
    return _activeSelection.start < _activeSelection.end
        ? _activeSelection.end
        : _activeSelection.start;
  }

  CueBlock? blockById(String? id) {
    if (id == null) return null;
    for (final b in _document.blocks) {
      if (b.id == id) return b;
    }
    return null;
  }

  int indexOfBlock(String? id) {
    if (id == null) return -1;
    return _document.blocks.indexWhere((b) => b.id == id);
  }

  /// Returns true if [blockId] is currently locked against text edits.
  bool isBlockReadOnly(String blockId) {
    final block = blockById(blockId);
    if (block == null) return false;
    return block.readOnly && !_unlockedBlockIds.contains(blockId);
  }

  /// Returns true if [blockId] was originally read-only and has been unlocked.
  bool isBlockUnlocked(String blockId) => _unlockedBlockIds.contains(blockId);

  CueBlockRuntime runtimeFor(String blockId) {
    final existing = _runtimes[blockId];
    if (existing != null) return existing;
    final block = blockById(blockId);
    final created = _createRuntime(
      block ?? CueBlock(id: blockId, label: '', text: ''),
    );
    _runtimes[blockId] = created;
    return created;
  }

  /// Evaluates all emphases active across the current text selection.
  Set<CueEmphasis> get activeSelectionEmphases {
    if (!hasSelection) return const {};
    final block = selectionBlock;
    if (block == null) return const {};
    final start = selectionStart;
    final end = selectionEnd;
    final emphases = <CueEmphasis>{};
    for (final span in block.spans) {
      if (span.isValid && span.start < end && span.end > start) {
        emphases.addAll(span.emphases);
      }
    }
    return emphases;
  }

  bool isEmphasisActive(CueEmphasis type) =>
      activeSelectionEmphases.contains(type);

  int? get selectionTextColorArgb {
    if (!hasSelection) return null;
    final block = selectionBlock;
    if (block == null) return null;
    final start = selectionStart;
    final end = selectionEnd;
    for (final span in block.spans) {
      if (span.isValid &&
          span.start < end &&
          span.end > start &&
          span.foregroundColorArgb != null) {
        return span.foregroundColorArgb;
      }
    }
    return null;
  }

  int? get selectionHighlightColorArgb {
    if (!hasSelection) return null;
    final block = selectionBlock;
    if (block == null) return null;
    final start = selectionStart;
    final end = selectionEnd;
    for (final span in block.spans) {
      if (span.isValid &&
          span.start < end &&
          span.end > start &&
          span.highlightColorArgb != null) {
        return span.highlightColorArgb;
      }
    }
    return null;
  }

  bool get hasAnySpansOnTargetBlock {
    final block = selectionBlock ?? activeBlock;
    return block != null && block.spans.isNotEmpty;
  }

  /// Replaces or synchronizes the loaded [CueDocument].
  void setDocument(
    CueDocument nextDocument, {
    String? activeBlockId,
    String? liveBlockId,
    bool preserveUnlocks = false,
  }) {
    final documentChanged = _document.id != nextDocument.id;
    _document = nextDocument;
    if (activeBlockId != null) {
      _activeBlockId = activeBlockId;
    } else if (_activeBlockId == null || blockById(_activeBlockId) == null) {
      _activeBlockId = nextDocument.blocks.isNotEmpty
          ? nextDocument.blocks.first.id
          : null;
    }
    if (liveBlockId != null) {
      _liveBlockId = liveBlockId;
    }
    if (documentChanged && !preserveUnlocks) {
      _unlockedBlockIds.clear();
      _selectionBlockId = null;
      _activeSelection = const TextSelection.collapsed(offset: -1);
    }
    _rebuildRuntimes(preserveExisting: !documentChanged);
    notifyListeners();
  }

  void setLiveBlockId(String? blockId) {
    if (_liveBlockId == blockId) return;
    _liveBlockId = blockId;
    notifyListeners();
  }

  void setActiveBlockId(String? blockId) {
    if (_activeBlockId == blockId) return;
    _activeBlockId = blockId;
    notifyListeners();
  }

  /// Appends [block] to the active document, creates its runtime, optionally
  /// focuses it for immediate typing, and notifies listeners.
  void addBlock(CueBlock block, {bool focus = true}) {
    final updatedBlocks = List<CueBlock>.from(_document.blocks)..add(block);
    final newIndex = updatedBlocks.length - 1;
    _document = _document.copyWith(
      blocks: List<CueBlock>.unmodifiable(updatedBlocks),
    );
    final runtime = _createRuntime(block);
    _runtimes[block.id] = runtime;
    _activeBlockId = block.id;
    notifyListeners();
    onBlockAdded?.call(newIndex, block);
    onDocumentChanged?.call(_document);
    if (focus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_runtimes[block.id] == runtime) {
          runtime.focusNode.requestFocus();
        }
      });
    }
  }

  /// Requests focus on [blockId]'s text field if present.
  void focusBlock(String blockId) {
    final runtime = _runtimes[blockId];
    if (runtime == null) return;
    _activeBlockId = blockId;
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_runtimes[blockId] == runtime) {
        runtime.focusNode.requestFocus();
      }
    });
  }

  /// Triggers the On Air cue callback for the block at [index].
  void cueBlock(int index) {
    if (index < 0 || index >= _document.blocks.length) return;
    final block = _document.blocks[index];
    _activeBlockId = block.id;
    _liveBlockId = block.id;
    notifyListeners();
    onBlockCued?.call(index, block);
  }

  /// Requests permission to unlock a guarded `readOnly` block via
  /// [onBeforeUnlockEdit]. Returns `true` if the block is now editable.
  Future<bool> requestUnlockBlock(String blockId) async {
    final block = blockById(blockId);
    if (block == null) return false;
    if (!isBlockReadOnly(blockId)) return true;

    final guard = onBeforeUnlockEdit;
    final allowed = guard != null ? await guard(block) : true;
    if (!allowed) return false;

    _unlockedBlockIds.add(blockId);
    _activeBlockId = blockId;
    notifyListeners();
    _runtimes[blockId]?.focusNode.requestFocus();
    return true;
  }

  /// Toggles an emphasis attribute (bold, italic, underline, strikethrough,
  /// spotlightDim, markerHighlight) on the active selection.
  void toggleEmphasis(CueEmphasis type) {
    if (!hasSelection) return;
    final blockIndex = indexOfBlock(_selectionBlockId);
    if (blockIndex == -1) return;

    final block = _document.blocks[blockIndex];
    final start = selectionStart.clamp(0, block.text.length);
    final end = selectionEnd.clamp(0, block.text.length);
    if (start >= end) return;

    final nextSpans = List<CueTextSpan>.from(block.spans);
    final exactIdx = nextSpans.indexWhere(
      (s) => s.start == start && s.end == end,
    );

    if (exactIdx != -1) {
      final existing = nextSpans[exactIdx];
      final updatedEmphases = Set<CueEmphasis>.from(existing.emphases);
      if (updatedEmphases.contains(type)) {
        updatedEmphases.remove(type);
      } else {
        updatedEmphases.add(type);
      }
      if (updatedEmphases.isEmpty) {
        nextSpans.removeAt(exactIdx);
      } else {
        nextSpans[exactIdx] = existing.copyWith(emphases: updatedEmphases);
      }
    } else {
      nextSpans.add(
        CueTextSpan(
          id: _nextSpanId(),
          start: start,
          end: end,
          emphases: {type},
          createdAt: DateTime.now(),
        ),
      );
    }

    _commitBlockSpans(blockIndex, nextSpans);
  }

  /// Applies or clears a foreground text color on the active selection.
  void setTextColor(int? colorArgb) {
    if (!hasSelection) return;
    final blockIndex = indexOfBlock(_selectionBlockId);
    if (blockIndex == -1) return;

    final block = _document.blocks[blockIndex];
    final start = selectionStart.clamp(0, block.text.length);
    final end = selectionEnd.clamp(0, block.text.length);
    if (start >= end) return;

    final nextSpans = List<CueTextSpan>.from(block.spans);
    final exactIdx = nextSpans.indexWhere(
      (s) => s.start == start && s.end == end,
    );

    if (exactIdx != -1) {
      final existing = nextSpans[exactIdx];
      final updatedEmphases = Set<CueEmphasis>.from(existing.emphases);
      if (colorArgb == null) {
        updatedEmphases.remove(CueEmphasis.textColor);
      } else {
        updatedEmphases.add(CueEmphasis.textColor);
      }
      if (updatedEmphases.isEmpty) {
        nextSpans.removeAt(exactIdx);
      } else {
        nextSpans[exactIdx] = existing.copyWith(
          emphases: updatedEmphases,
          foregroundColorArgb: colorArgb,
          clearForegroundColor: colorArgb == null,
        );
      }
    } else if (colorArgb != null) {
      nextSpans.add(
        CueTextSpan(
          id: _nextSpanId(),
          start: start,
          end: end,
          emphases: const {CueEmphasis.textColor},
          foregroundColorArgb: colorArgb,
          createdAt: DateTime.now(),
        ),
      );
    }

    _commitBlockSpans(blockIndex, nextSpans);
  }

  /// Applies or clears a marker highlight color on the active selection.
  void setHighlightColor(int? colorArgb) {
    if (!hasSelection) return;
    final blockIndex = indexOfBlock(_selectionBlockId);
    if (blockIndex == -1) return;

    final block = _document.blocks[blockIndex];
    final start = selectionStart.clamp(0, block.text.length);
    final end = selectionEnd.clamp(0, block.text.length);
    if (start >= end) return;

    final nextSpans = List<CueTextSpan>.from(block.spans);
    final exactIdx = nextSpans.indexWhere(
      (s) => s.start == start && s.end == end,
    );

    if (exactIdx != -1) {
      final existing = nextSpans[exactIdx];
      final updatedEmphases = Set<CueEmphasis>.from(existing.emphases);
      if (colorArgb == null) {
        updatedEmphases.remove(CueEmphasis.markerHighlight);
      } else {
        updatedEmphases.add(CueEmphasis.markerHighlight);
      }
      if (updatedEmphases.isEmpty) {
        nextSpans.removeAt(exactIdx);
      } else {
        nextSpans[exactIdx] = existing.copyWith(
          emphases: updatedEmphases,
          highlightColorArgb: colorArgb,
          clearHighlightColor: colorArgb == null,
        );
      }
    } else if (colorArgb != null) {
      nextSpans.add(
        CueTextSpan(
          id: _nextSpanId(),
          start: start,
          end: end,
          emphases: const {CueEmphasis.markerHighlight},
          highlightColorArgb: colorArgb,
          createdAt: DateTime.now(),
        ),
      );
    }

    _commitBlockSpans(blockIndex, nextSpans);
  }

  /// Clears all formatting spans on the selected/active block.
  void clearActiveBlockSpans() {
    final targetId = _selectionBlockId ?? _activeBlockId;
    final blockIndex = indexOfBlock(targetId);
    if (blockIndex == -1) return;
    if (_document.blocks[blockIndex].spans.isEmpty) return;
    _commitBlockSpans(blockIndex, const []);
  }

  void clearSelection() {
    if (_selectionBlockId == null && !_activeSelection.isValid) return;
    _selectionBlockId = null;
    _activeSelection = const TextSelection.collapsed(offset: -1);
    notifyListeners();
  }

  String _nextSpanId() =>
      'span_${DateTime.now().microsecondsSinceEpoch}_${_spanCounter++}';

  void _commitBlockSpans(int blockIndex, List<CueTextSpan> nextSpans) {
    final block = _document.blocks[blockIndex];
    final updatedBlock = block.copyWith(
      spans: List<CueTextSpan>.unmodifiable(nextSpans),
    );
    final updatedBlocks = List<CueBlock>.from(_document.blocks);
    updatedBlocks[blockIndex] = updatedBlock;
    _document = _document.copyWith(
      blocks: List<CueBlock>.unmodifiable(updatedBlocks),
    );
    _runtimes[block.id]?.textController.updateSpans(updatedBlock.spans);
    notifyListeners();
    onBlockSpansChanged?.call(blockIndex, updatedBlock);
    onDocumentChanged?.call(_document);
  }

  void _rebuildRuntimes({required bool preserveExisting}) {
    final nextIds = _document.blocks.map((b) => b.id).toSet();
    final staleIds = _runtimes.keys
        .where((id) => !preserveExisting || !nextIds.contains(id))
        .toList();
    for (final id in staleIds) {
      _runtimes.remove(id)?.dispose();
    }

    _suppressTextListener = true;
    try {
      for (final block in _document.blocks) {
        final existing = _runtimes[block.id];
        if (existing != null) {
          if (existing.textController.text != block.text) {
            final prevSel = existing.textController.selection;
            final clampedOffset = prevSel.baseOffset.clamp(
              0,
              block.text.length,
            );
            existing.textController.value = TextEditingValue(
              text: block.text,
              selection: TextSelection.collapsed(offset: clampedOffset),
            );
          }
          existing.textController.updateSpans(block.spans);
        } else {
          _runtimes[block.id] = _createRuntime(block);
        }
      }
    } finally {
      _suppressTextListener = false;
    }
  }

  CueBlockRuntime _createRuntime(CueBlock block) {
    final textController = AttributedTextEditingController(
      text: block.text,
      spans: block.spans,
    );
    final focusNode = FocusNode(debugLabel: 'CueBlock_${block.id}');
    final undoController = UndoHistoryController();

    textController.addListener(() => _handleBlockControllerChanged(block.id));
    focusNode.addListener(() {
      if (focusNode.hasFocus && _activeBlockId != block.id) {
        _activeBlockId = block.id;
        notifyListeners();
      }
    });

    return CueBlockRuntime(
      textController: textController,
      focusNode: focusNode,
      undoController: undoController,
    );
  }

  void _handleBlockControllerChanged(String blockId) {
    if (_suppressTextListener) return;
    final blockIndex = indexOfBlock(blockId);
    if (blockIndex == -1) return;

    final runtime = _runtimes[blockId];
    if (runtime == null) return;

    final block = _document.blocks[blockIndex];
    final newText = runtime.textController.text;
    final sel = runtime.textController.selection;

    var changedSelection = false;
    if (sel.isValid && !sel.isCollapsed && sel.start != sel.end) {
      if (_selectionBlockId != blockId || _activeSelection != sel) {
        _selectionBlockId = blockId;
        _activeSelection = sel;
        changedSelection = true;
      }
    } else if (_selectionBlockId == blockId && runtime.focusNode.hasFocus) {
      _selectionBlockId = null;
      _activeSelection = const TextSelection.collapsed(offset: -1);
      changedSelection = true;
    }

    if (newText != block.text) {
      final shiftedSpans = shiftSpansForTextEdit(
        oldText: block.text,
        newText: newText,
        spans: block.spans,
      );
      final updatedBlock = block.copyWith(
        text: newText,
        spans: List<CueTextSpan>.unmodifiable(shiftedSpans),
      );
      final updatedBlocks = List<CueBlock>.from(_document.blocks);
      updatedBlocks[blockIndex] = updatedBlock;
      _document = _document.copyWith(
        blocks: List<CueBlock>.unmodifiable(updatedBlocks),
      );
      _suppressTextListener = true;
      try {
        runtime.textController.updateSpans(updatedBlock.spans);
      } finally {
        _suppressTextListener = false;
      }
      notifyListeners();
      onBlockTextChanged?.call(blockIndex, updatedBlock);
      onDocumentChanged?.call(_document);
      return;
    }

    if (changedSelection) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final runtime in _runtimes.values) {
      runtime.dispose();
    }
    _runtimes.clear();
    super.dispose();
  }
}

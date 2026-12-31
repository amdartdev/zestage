import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/scripture_listener/live_scripture_controller.dart';
import '../../../core/theme/studio_theme.dart';
import '../common/search_input_field.dart';
import '../common/studio_button.dart';

/// Searchable full-session sermon transcript history view designed for easily
/// reviewing spoken points and copying notes into Zestage's Sermon Notes /
/// Slide Studio.
///
/// Retains all finalized lines throughout the open app session (surviving
/// start/stop cycles) and supports instant multi-term highlighting and 1-click
/// copy of individual lines, filtered matches, or the full transcript.
class TranscriptHistoryView extends StatefulWidget {
  final LiveScriptureController controller;
  final ValueChanged<String>? onCopiedFeedback;

  const TranscriptHistoryView({
    super.key,
    required this.controller,
    this.onCopiedFeedback,
  });

  @override
  State<TranscriptHistoryView> createState() => _TranscriptHistoryViewState();
}

class _TranscriptHistoryViewState extends State<TranscriptHistoryView> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _query = '';
  int _lastLineCount = 0;

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _copyText(String text, String toastLabel) async {
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    widget.onCopiedFeedback?.call(toastLabel);
  }

  void _maybeAutoScroll(int lineCount) {
    if (_query.isNotEmpty || lineCount <= _lastLineCount) {
      _lastLineCount = lineCount;
      return;
    }
    _lastLineCount = lineCount;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final maxExtent = _scrollController.position.maxScrollExtent;
      // Only auto-scroll if the user is already near the bottom
      if (maxExtent - _scrollController.offset < 120) {
        final reducedMotion =
            mounted && MediaQuery.disableAnimationsOf(context);
        if (reducedMotion) {
          _scrollController.jumpTo(maxExtent);
        } else {
          _scrollController.animateTo(
            maxExtent,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
          );
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    final ctrl = widget.controller;
    final allCount = ctrl.sessionTranscripts.length;
    final visibleLines = ctrl.searchTranscripts(_query);
    final isFiltered = _query.trim().isNotEmpty;
    final hasPartial = ctrl.livePartialTranscript.isNotEmpty && !isFiltered;

    _maybeAutoScroll(allCount);

    final queryTerms = _query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchInputField(
          key: const ValueKey('transcript-history-search'),
          controller: _searchController,
          hintText: 'Search session transcript...',
          shortcutHint: null,
          telemetryText: isFiltered
              ? '${visibleLines.length} / $allCount'
              : (allCount > 0 ? '$allCount lines' : null),
          onChanged: (val) => setState(() => _query = val),
          onClear: () => setState(() => _query = ''),
        ),
        const SizedBox(height: StudioSpacing.xs),
        Row(
          children: [
            StudioButton(
              key: const ValueKey('transcript-copy-btn'),
              label: isFiltered
                  ? 'Copy Matches (${visibleLines.length})'
                  : 'Copy All for Notes',
              icon: Icons.copy_rounded,
              dense: true,
              variant: StudioButtonVariant.secondary,
              onPressed: visibleLines.isEmpty
                  ? null
                  : () {
                      final formatted = ctrl.formatTranscriptForNotes(
                        filterQuery: isFiltered ? _query : null,
                      );
                      _copyText(
                        formatted,
                        isFiltered
                            ? 'Copied ${visibleLines.length} matching lines'
                            : 'Copied full session transcript ($allCount lines)',
                      );
                    },
            ),
            const Spacer(),
            if (allCount > 0)
              StudioButton(
                label: 'Clear',
                dense: true,
                variant: StudioButtonVariant.ghost,
                onPressed: ctrl.clearSessionTranscripts,
              ),
          ],
        ),
        const SizedBox(height: StudioSpacing.xs),
        Expanded(
          child: RepaintBoundary(
            child: Container(
              decoration: BoxDecoration(
                color: palette.subPanel,
                borderRadius: BorderRadius.circular(StudioRadii.sm),
                border: Border.all(color: palette.border),
              ),
              child: (visibleLines.isEmpty && !hasPartial)
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(StudioSpacing.md),
                        child: Text(
                          isFiltered
                              ? 'No transcript lines match "$_query".'
                              : 'Everything transcribed during this service stays here until Zestage closes, ready to search and copy into sermon notes.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(StudioSpacing.sm),
                      itemCount: visibleLines.length + (hasPartial ? 1 : 0),
                      separatorBuilder: (_, _) => Divider(
                        height: 10,
                        color: palette.border.withValues(alpha: 0.45),
                      ),
                      itemBuilder: (context, index) {
                        if (hasPartial && index == visibleLines.length) {
                          return Text(
                            ctrl.livePartialTranscript,
                            style: TextStyle(
                              color: palette.accentAmber,
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                              height: 1.35,
                            ),
                          );
                        }
                        final line = visibleLines[index];
                        return _TranscriptLineTile(
                          line: line,
                          highlightTerms: queryTerms,
                          onCopy: () =>
                              _copyText(line.text, 'Copied transcript line'),
                        );
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TranscriptLineTile extends StatefulWidget {
  final LiveTranscriptLine line;
  final List<String> highlightTerms;
  final VoidCallback onCopy;

  const _TranscriptLineTile({
    required this.line,
    required this.highlightTerms,
    required this.onCopy,
  });

  @override
  State<_TranscriptLineTile> createState() => _TranscriptLineTileState();
}

class _TranscriptLineTileState extends State<_TranscriptLineTile> {
  bool _hovered = false;

  String _formatTime(DateTime t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    final ss = t.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  TextSpan _buildHighlightedText(StudioPalette palette) {
    final text = widget.line.text;
    final baseStyle = TextStyle(
      color: palette.textPrimary,
      fontSize: 12,
      height: 1.38,
    );
    if (widget.highlightTerms.isEmpty) {
      return TextSpan(text: text, style: baseStyle);
    }

    final pattern = RegExp(
      widget.highlightTerms.map(RegExp.escape).join('|'),
      caseSensitive: false,
    );
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: TextStyle(
            color: palette.textPrimary,
            fontWeight: FontWeight.w700,
            backgroundColor: palette.accentAmber.withValues(alpha: 0.28),
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return TextSpan(style: baseStyle, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studioPalette;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              _formatTime(widget.line.timestamp),
              style: TextStyle(
                color: palette.textMuted,
                fontSize: 10.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: StudioSpacing.xs),
          Expanded(
            child: SelectableText.rich(_buildHighlightedText(palette)),
          ),
          if (_hovered)
            IconButton(
              tooltip: 'Copy line',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
              icon: Icon(
                Icons.copy_outlined,
                size: 13,
                color: palette.textSecondary,
              ),
              onPressed: widget.onCopy,
            ),
        ],
      ),
    );
  }
}

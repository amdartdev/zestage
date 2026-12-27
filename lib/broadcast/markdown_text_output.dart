import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../domain/models/output_layout_config.dart';
import '../domain/models/projection_slide.dart';
import '../domain/models/song_models.dart';
import '../domain/models/verse_annotation.dart';

enum MarkdownWriteStatus { idle, writing, written, failed }

String? markdownOverlay(
  ProjectionSlide slide,
  OutputLayoutConfig layout,
  ScreenDisplayState state, {
  required bool fromDeck,
}) {
  if (fromDeck ||
      (slide.category != SlideCategory.bible &&
          slide.category != SlideCategory.song)) {
    return null;
  }
  final showing =
      state == ScreenDisplayState.displayed ||
      state == ScreenDisplayState.frozen;
  final header = slide.header.trim();
  final sections = {
    'type': slide.category == SlideCategory.bible ? 'bible' : 'lyrics',
    'header': showing && layout.titleSpec.visible && header.isNotEmpty
        ? _escapeMarkup(_appendLine(header, slide.subHeader))
        : '',
    'body':
        showing &&
            layout.bodySpec.visible &&
            slide.template != SlideTemplate.blankCanvas
        ? _bodyMarkup(slide)
        : '',
    'footer': showing && layout.footerSpec.visible
        ? _escapeMarkup(slide.footer.trim())
        : '',
  };
  return sections.entries
      .map((entry) => '<${entry.key}>${entry.value}</${entry.key}>\n')
      .join();
}

String _bodyMarkup(ProjectionSlide slide) {
  if (slide.hasBullets) {
    final count = slide.isProgressiveReveal && slide.visibleStep > 0
        ? slide.visibleStep.clamp(1, slide.bullets.length)
        : slide.bullets.length;
    return _escapeMarkup(
      slide.bullets.take(count).map((line) => '\u2022 $line').join('\n'),
    );
  }

  final body = slide.category == SlideCategory.song
      ? ChordParser.stripChords(slide.body)
      : slide.body;
  final markup = sliceTextWithAnnotations(
    body,
    slide.annotations,
  ).map(_formatSegment).join();
  return slide.template == SlideTemplate.twoColumn
      ? _appendLine(markup, _escapeMarkup(slide.secondaryBody ?? ''))
      : markup;
}

String _formatSegment(ResolvedTextSegment segment) {
  final text = _escapeMarkup(segment.text);
  final attributes = [
    if (segment.highlightColor case final color?)
      'background="${_pangoColor(color.toARGB32())}"',
    if (segment.foregroundColor case final color?)
      'foreground="${_pangoColor(color.toARGB32())}"',
    if (segment.isBold) 'weight="bold"',
    if (segment.isItalic) 'style="italic"',
    if (segment.isUnderlined) 'underline="single"',
    if (segment.isStrikethrough) 'strikethrough="true"',
    if (segment.isDimmedBySpotlight) 'alpha="35%"',
  ];
  return attributes.isEmpty
      ? text
      : '<span ${attributes.join(' ')}>$text</span>';
}

String _pangoColor(int argb) {
  final rgb = (argb & 0xffffff).toRadixString(16).padLeft(6, '0');
  final alpha = (argb >>> 24) & 0xff;
  return alpha == 0xff
      ? '#$rgb'
      : '#$rgb${alpha.toRadixString(16).padLeft(2, '0')}';
}

String _escapeMarkup(String text) => text
    .replaceAll('\u0000', '\uFFFD')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String _appendLine(String primary, String? secondary) =>
    secondary == null || secondary.isEmpty
    ? primary
    : primary.isEmpty
    ? secondary
    : '$primary\n$secondary';

/// Serializes changes and coalesces queued snapshots for a slow destination.
class MarkdownTextOutput extends ChangeNotifier {
  String? _path;
  int _generation = 0;
  String? _requested;
  String? _written;
  bool _pending = false;
  Future<void>? _worker;
  bool _disposed = false;
  MarkdownWriteStatus _status = MarkdownWriteStatus.idle;
  bool get isEnabled => _path != null;
  MarkdownWriteStatus get status => _status;
  Future<void> get settled => _worker ?? Future.value();

  bool configure(String? path) {
    if (_path == path) return false;
    _path = path;
    _generation++;
    _requested = null;
    _written = null;
    _pending = false;
    _setStatus(MarkdownWriteStatus.idle);
    return true;
  }

  void publish(String? snapshot) {
    if (_path == null || snapshot == null || snapshot == _requested) return;
    _requested = snapshot;
    _schedule();
  }

  void retry() {
    if (_status == MarkdownWriteStatus.failed) _schedule();
  }

  void _schedule() {
    _pending = true;
    _worker ??= Future<void>.microtask(_drain);
    _setStatus(MarkdownWriteStatus.writing);
  }

  Future<void> _drain() async {
    while (_pending) {
      _pending = false;
      final path = _path!;
      final snapshot = _requested!;
      final generation = _generation;
      try {
        if (snapshot != _written) {
          await _replace(path, snapshot, generation);
        }
        if (generation == _generation) {
          _written = snapshot;
          if (!_pending) _setStatus(MarkdownWriteStatus.written);
        }
      } on FileSystemException {
        if (generation == _generation && !_pending) {
          _setStatus(MarkdownWriteStatus.failed);
        }
      }
    }
    _worker = null;
  }

  Future<void> _replace(String path, String snapshot, int generation) async {
    final target = File(path);
    final sibling = target.parent;
    final staging = await sibling.createTemp('.zestage-markdown-');
    try {
      final file = File(p.join(staging.path, 'overlay.md'));
      await file.writeAsString(snapshot, encoding: utf8, flush: true);
      // Windows readers can temporarily block replacement if their handles
      // do not share delete access. Give polling readers time to close.
      for (var attempt = 0; generation == _generation; attempt++) {
        try {
          await file.rename(path);
          return;
        } on FileSystemException catch (error) {
          final mayBeLocked =
              Platform.isWindows &&
              const {5, 32, 33}.contains(error.osError?.errorCode);
          if (!mayBeLocked || attempt == 4) rethrow;
          await Future<void>.delayed(Duration(milliseconds: 10 << attempt));
        }
      }
    } finally {
      try {
        await staging.delete(recursive: true);
      } on FileSystemException {
        // Cleanup failure should not turn a successful replacement into a retry.
      }
    }
  }

  void _setStatus(MarkdownWriteStatus status) {
    if (_disposed || status == _status) return;
    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    configure(null);
    super.dispose();
  }
}

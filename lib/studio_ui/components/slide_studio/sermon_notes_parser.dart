import '../../../data/database/bible_service.dart';
import '../../../domain/models/projection_slide.dart';

/// Intelligent parser that converts structured markdown sermon notes and outlines
/// into auto-paginated [ProjectionSlide] objects with verse auto-expansion.
class SermonNotesParser {
  /// Maximum number of bullet points permitted per slide before auto-paginating.
  static const int maxBulletsPerSlide = 5;

  static final RegExp _headerRegex = RegExp(
    r'^(?:#{1,3}\s+|[0-9]+\.\s+|POINT\s+\d+:?\s*|[IVXLCDM]+\.\s+)(.+)$',
    caseSensitive: false,
  );

  static final RegExp _bulletRegex = RegExp(r'^(?:[-*•]\s+|\d+\)\s+)(.+)$');

  static final RegExp _verseCmdRegex = RegExp(
    r'^\/verse\s+(.+)$',
    caseSensitive: false,
  );

  static final RegExp _speakerNoteRegex = RegExp(
    r'^(?:\[(?:Note|Speaker\s*Note):\s*(.+)\]|>+\s*(?:Note|Speaker\s*Note):\s*(.+)|(?:Speaker\s*Note|NOTE):\s*(.+))$',
    caseSensitive: false,
  );

  static final RegExp _explicitDividerRegex = RegExp(r'^---+|\*\*\*+|___+$');

  static final RegExp _quoteRegex = RegExp(
    r'^(?:>+\s*)?["“]?([^"”\n]+?)["”]?\s*(?:[-—]\s*(.+))?$',
  );

  static final RegExp _inlineScriptureRegex = RegExp(
    r'\b((?:(?:[1-3](?:st|nd|rd)?)\s+)?(?:Song\s+of\s+(?:Solomon|Songs)|[A-Za-z]+))\s+(\d+):(\d+(?:-\d+)?)\b',
    caseSensitive: false,
  );

  /// Extracts all scripture references found in [text] (deduplicated, preserving order).
  static List<String> extractScriptureReferences(String text) {
    final seen = <String>{};
    final refs = <String>[];
    for (final match in _inlineScriptureRegex.allMatches(text)) {
      final raw = match.group(0)?.trim();
      if (raw != null && raw.isNotEmpty) {
        final normalized = raw.replaceAll(RegExp(r'\s+'), ' ');
        final key = normalized.toLowerCase();
        if (seen.add(key)) {
          refs.add(normalized);
        }
      }
    }
    return refs;
  }

  /// Parses [rawText] outline into a list of [ProjectionSlide] objects.
  static Future<List<ProjectionSlide>> parseOutline({
    required String rawText,
    required BibleService bibleService,
    BackgroundSpec defaultBackground = BackgroundSpec.shaderAurora,
    String? translationAbbr,
    bool expandInlineScriptures = false,
    int maxVersesPerScriptureSlide = 0,
  }) async {
    final lines = rawText.split('\n');
    final slides = <ProjectionSlide>[];

    String currentHeader = '';
    String? currentSubHeader;
    bool currentIsH1 = false;
    final currentBullets = <String>[];
    final pendingInlineRefs = <String>[];
    String currentSpeakerNotes = '';
    SlideTemplate? forcedTemplate;
    String? secondaryBody;
    int slideCounter = 0;

    Future<void> flushCurrentSlide() async {
      if (currentHeader.isEmpty &&
          currentBullets.isEmpty &&
          currentSpeakerNotes.isEmpty) {
        return;
      }

      final headerText = currentHeader.isNotEmpty
          ? currentHeader
          : (currentBullets.isNotEmpty ? currentBullets.first : 'Sermon Slide');

      if (forcedTemplate == SlideTemplate.keyQuote) {
        slideCounter++;
        slides.add(
          ProjectionSlide(
            id: 'slide_${DateTime.now().microsecondsSinceEpoch}_$slideCounter',
            category: SlideCategory.custom,
            template: SlideTemplate.keyQuote,
            header: headerText,
            body: currentBullets.join('\n'),
            footer: secondaryBody ?? '',
            speakerNotes: currentSpeakerNotes,
            background: defaultBackground,
          ),
        );
      } else if (forcedTemplate == SlideTemplate.twoColumn) {
        slideCounter++;
        slides.add(
          ProjectionSlide(
            id: 'slide_${DateTime.now().microsecondsSinceEpoch}_$slideCounter',
            category: SlideCategory.custom,
            template: SlideTemplate.twoColumn,
            header: headerText,
            body: currentBullets.isNotEmpty ? currentBullets.first : '',
            secondaryBody: secondaryBody ?? '',
            footer: '',
            speakerNotes: currentSpeakerNotes,
            background: defaultBackground,
          ),
        );
      } else if (currentBullets.length > maxBulletsPerSlide) {
        // Auto-paginate long bullet lists across multiple slides
        final chunks = <List<String>>[];
        for (var i = 0; i < currentBullets.length; i += maxBulletsPerSlide) {
          final end = (i + maxBulletsPerSlide < currentBullets.length)
              ? i + maxBulletsPerSlide
              : currentBullets.length;
          chunks.add(currentBullets.sublist(i, end));
        }

        for (var p = 0; p < chunks.length; p++) {
          slideCounter++;
          final chunk = chunks[p];
          final partSuffix = chunks.length > 1 ? ' (Part ${p + 1})' : '';
          slides.add(
            ProjectionSlide(
              id: 'slide_${DateTime.now().microsecondsSinceEpoch}_$slideCounter',
              category: SlideCategory.custom,
              template: SlideTemplate.headingBullets,
              header: '$headerText$partSuffix',
              body: chunk.join('\n'),
              bullets: chunk,
              totalSteps: chunk.length,
              visibleStep: 1,
              isProgressiveReveal: chunk.length > 1,
              footer: '',
              speakerNotes: p == 0 ? currentSpeakerNotes : '',
              background: defaultBackground,
            ),
          );
        }
      } else {
        slideCounter++;
        final isBullets = currentBullets.isNotEmpty;
        slides.add(
          ProjectionSlide(
            id: 'slide_${DateTime.now().microsecondsSinceEpoch}_$slideCounter',
            category: SlideCategory.custom,
            template: isBullets
                ? SlideTemplate.headingBullets
                : SlideTemplate.titleSubtitle,
            header: headerText,
            subHeader: isBullets ? null : currentSubHeader,
            body: currentBullets.join('\n'),
            bullets: List.unmodifiable(currentBullets),
            totalSteps: currentBullets.isNotEmpty ? currentBullets.length : 1,
            visibleStep: isBullets ? 1 : 0,
            isProgressiveReveal: currentBullets.length > 1,
            footer: '',
            speakerNotes: currentSpeakerNotes,
            background: defaultBackground,
          ),
        );
      }

      final refsToExpand = expandInlineScriptures
          ? List<String>.from(pendingInlineRefs)
          : const <String>[];

      currentHeader = '';
      currentSubHeader = null;
      currentIsH1 = false;
      currentBullets.clear();
      pendingInlineRefs.clear();
      currentSpeakerNotes = '';
      forcedTemplate = null;
      secondaryBody = null;

      for (final ref in refsToExpand) {
        final expanded = await createScriptureSlides(
          reference: ref,
          bibleService: bibleService,
          defaultBackground: defaultBackground,
          translationAbbr: translationAbbr,
          maxVersesPerSlide: maxVersesPerScriptureSlide,
        );
        slides.addAll(expanded);
      }
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;

      // 1. Explicit slide divider (--- or ***)
      if (_explicitDividerRegex.hasMatch(line)) {
        await flushCurrentSlide();
        continue;
      }

      // 2. Explicit /verse command
      final verseCmdMatch = _verseCmdRegex.firstMatch(line);
      if (verseCmdMatch != null) {
        await flushCurrentSlide();
        final ref = verseCmdMatch.group(1)!.trim();
        final scriptureSlides = await createScriptureSlides(
          reference: ref,
          bibleService: bibleService,
          defaultBackground: defaultBackground,
          translationAbbr: translationAbbr,
          maxVersesPerSlide: maxVersesPerScriptureSlide,
        );
        slides.addAll(scriptureSlides);
        continue;
      }

      // 3. Speaker / Sermon Private Note
      final noteMatch = _speakerNoteRegex.firstMatch(line);
      if (noteMatch != null) {
        final noteText =
            (noteMatch.group(1) ??
                    noteMatch.group(2) ??
                    noteMatch.group(3) ??
                    '')
                .trim();
        if (currentHeader.isEmpty &&
            currentBullets.isEmpty &&
            slides.isNotEmpty) {
          // Attach trailing speaker notes (e.g. right after a quote or two-column slide)
          // to the immediately preceding slide rather than spawning an orphan slide.
          final prev = slides.last;
          final mergedNotes = prev.speakerNotes.isNotEmpty
              ? '${prev.speakerNotes}\n$noteText'
              : noteText;
          slides[slides.length - 1] = prev.copyWith(speakerNotes: mergedNotes);
        } else if (currentSpeakerNotes.isNotEmpty) {
          currentSpeakerNotes += '\n$noteText';
        } else {
          currentSpeakerNotes = noteText;
        }
        continue;
      }

      // 4. Two-Column syntax: "Left Column || Right Column" (or concise "Left vs Right")
      final hasPipeSeparator = line.contains('||');
      final hasVsSeparator = !hasPipeSeparator && line.contains(' vs ');
      if (hasPipeSeparator || hasVsSeparator) {
        final parts = hasPipeSeparator ? line.split('||') : line.split(' vs ');
        final isConciseVs =
            hasPipeSeparator ||
            (parts.length == 2 &&
                parts[0].trim().split(RegExp(r'\s+')).length <= 6 &&
                parts[1].trim().split(RegExp(r'\s+')).length <= 6);
        if (parts.length >= 2 && isConciseVs) {
          if (currentBullets.isNotEmpty || forcedTemplate != null) {
            await flushCurrentSlide();
          }
          if (currentHeader.isEmpty) currentHeader = 'Comparison';
          currentBullets.add(parts[0].trim());
          secondaryBody = parts[1].trim();
          forcedTemplate = SlideTemplate.twoColumn;
          await flushCurrentSlide();
          continue;
        }
      }

      // 5. Quote detection: > "Quote..." - Speaker
      if (line.startsWith('>') ||
          line.startsWith('"') ||
          line.startsWith('“')) {
        final quoteMatch = _quoteRegex.firstMatch(line);
        if (quoteMatch != null) {
          await flushCurrentSlide();
          final quoteText = quoteMatch.group(1)!.trim();
          final author = quoteMatch.group(2)?.trim() ?? '';
          forcedTemplate = SlideTemplate.keyQuote;
          currentHeader = 'Key Quote';
          currentBullets.add(quoteText);
          secondaryBody = author;
          await flushCurrentSlide();
          continue;
        }
      }

      // 6. Section / Point Header
      final headerMatch = _headerRegex.firstMatch(line);
      if (headerMatch != null) {
        await flushCurrentSlide();
        currentHeader = headerMatch.group(1)!.trim();
        currentIsH1 = line.startsWith('# ') && !line.startsWith('##');
        continue;
      }

      // 7. Bullet Point
      final bulletMatch = _bulletRegex.firstMatch(line);
      if (bulletMatch != null) {
        final bulletText = bulletMatch.group(1)!.trim();
        currentBullets.add(bulletText);

        // Check if the bullet line contains an inline scripture reference like "(Rom 8:28)"
        final inlineRef = _extractFirstScriptureReference(bulletText);
        if (inlineRef != null) {
          if (!pendingInlineRefs.contains(inlineRef)) {
            pendingInlineRefs.add(inlineRef);
          }
          if (currentSpeakerNotes.isEmpty) {
            currentSpeakerNotes = 'Scripture reference: $inlineRef';
          }
        }
        continue;
      }

      // 8. Standalone scripture reference on a line (e.g., "John 3:16" or "Rom 8:28")
      final standaloneRef = _extractStandaloneScriptureReference(line);
      if (standaloneRef != null) {
        await flushCurrentSlide();
        final scriptureSlides = await createScriptureSlides(
          reference: standaloneRef,
          bibleService: bibleService,
          defaultBackground: defaultBackground,
          translationAbbr: translationAbbr,
          maxVersesPerSlide: maxVersesPerScriptureSlide,
        );
        slides.addAll(scriptureSlides);
        continue;
      }

      // 9. Unformatted plain line
      if (currentHeader.isEmpty) {
        currentHeader = line;
      } else if (currentIsH1 &&
          currentSubHeader == null &&
          currentBullets.isEmpty) {
        currentSubHeader = line;
      } else {
        currentBullets.add(line);
      }
    }

    await flushCurrentSlide();
    return slides;
  }

  /// Extracts a standalone scripture reference if the line consists primarily of one.
  static String? _extractStandaloneScriptureReference(String line) {
    final match = _inlineScriptureRegex.firstMatch(line);
    if (match != null && match.group(0) != null) {
      final ref = match.group(0)!.trim();
      // If the match covers most of the line (e.g. "John 3:16", "(John 3:16)", "John 3:16-17")
      if (line.replaceAll(RegExp(r'[\(\)\[\]]'), '').trim() == ref) {
        return ref;
      }
    }
    return null;
  }

  /// Extracts the first inline scripture reference in a line, if present.
  static String? _extractFirstScriptureReference(String line) {
    final match = _inlineScriptureRegex.firstMatch(line);
    return match?.group(0)?.trim();
  }

  /// Queries [BibleService] and constructs one or more formatted [ProjectionSlide]s
  /// with [SlideTemplate.scriptureCallout]. When [maxVersesPerSlide] > 0 and the
  /// passage exceeds that count, it is paginated cleanly across multiple slides.
  static Future<List<ProjectionSlide>> createScriptureSlides({
    required String reference,
    required BibleService bibleService,
    required BackgroundSpec defaultBackground,
    String? translationAbbr,
    int maxVersesPerSlide = 0,
  }) async {
    final now = DateTime.now();
    final safeRef = reference.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    try {
      final verses = await bibleService.queryReference(
        reference,
        versionAbbr: translationAbbr,
      );

      if (verses.isNotEmpty) {
        final chunks = <List<dynamic>>[];
        if (maxVersesPerSlide > 0 && verses.length > maxVersesPerSlide) {
          for (var i = 0; i < verses.length; i += maxVersesPerSlide) {
            final end = (i + maxVersesPerSlide < verses.length)
                ? i + maxVersesPerSlide
                : verses.length;
            chunks.add(verses.sublist(i, end));
          }
        } else {
          chunks.add(verses);
        }

        final result = <ProjectionSlide>[];
        for (var idx = 0; idx < chunks.length; idx++) {
          final chunk = chunks[idx];
          final first = chunk.first;
          final last = chunk.last;
          final verseBody = chunk.map((v) => v.text).join(' ');
          final headerText = chunk.length == 1
              ? '${first.bookName} ${first.chapter}:${first.verse}'
              : '${first.bookName} ${first.chapter}:${first.verse}-${last.verse}';
          final translationLabel = first.translationAbbrev.isNotEmpty
              ? first.translationAbbrev
              : (translationAbbr ?? 'KJV');

          result.add(
            ProjectionSlide(
              id: 'slide_scripture_${now.microsecondsSinceEpoch}_${safeRef}_$idx',
              category: SlideCategory.bible,
              template: SlideTemplate.scriptureCallout,
              header: '$headerText ($translationLabel)',
              subHeader: headerText,
              body: verseBody,
              footer: translationLabel,
              speakerNotes: 'Reading: $headerText',
              background: defaultBackground,
            ),
          );
        }
        return result;
      }
    } catch (_) {}

    // Fallback if Bible verse lookup is offline or uninstalled
    return [
      ProjectionSlide(
        id: 'slide_scripture_${now.microsecondsSinceEpoch}_$safeRef',
        category: SlideCategory.bible,
        template: SlideTemplate.scriptureCallout,
        header: reference,
        subHeader: reference,
        body: 'Scripture text for $reference',
        footer: translationAbbr ?? 'Bible',
        speakerNotes: 'Reference: $reference',
        background: defaultBackground,
      ),
    ];
  }
}

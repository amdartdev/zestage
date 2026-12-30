import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:scripture_listener/scripture_listener.dart';
import 'package:test/test.dart';

void main() {
  group('SpokenReferenceParser', () {
    test('parses exact and spoken Bible references including ranges and homophones', () {
      expect(
        SpokenReferenceParser.extractReferences('Turn to John 3:16 today')
            .map((r) => r.formatted)
            .toList(),
        ['John 3:16'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Let us read John three verse sixteen together',
        ).map((r) => r.formatted).toList(),
        ['John 3:16'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Open to first corinthians chapter thirteen verses four to seven',
        ).map((r) => r.formatted).toList(),
        ['1 Corinthians 13:4-7'],
      );

      // Common STT homophone ("songs" -> "Psalms") and compound spoken numbers
      expect(
        SpokenReferenceParser.extractReferences(
          'In songs twenty three verse one we see the shepherd',
        ).map((r) => r.formatted).toList(),
        ['Psalms 23:1'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Psalm one hundred and nineteen verse one hundred and five',
        ).map((r) => r.formatted).toList(),
        ['Psalms 119:105'],
      );
    });

    test('parses natural preaching bridge phrases and book wrapper prefixes', () {
      expect(
        SpokenReferenceParser.extractReferences(
          'Open your Bibles to the book of John chapter 3 from verse 12',
        ).map((r) => r.formatted).toList(),
        ['John 3:12'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Turn to the gospel according to Luke chapter 4, starting at verse 18',
        ).map((r) => r.formatted).toList(),
        ['Luke 4:18'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'The gospel according to St. Luke chapter 4 read with me from verse 18',
        ).map((r) => r.formatted).toList(),
        ['Luke 4:18'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'In the epistle to the Romans chapter 8 reading from verse 28',
        ).map((r) => r.formatted).toList(),
        ['Romans 8:28'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Romans chapter 8 verses 28 down to 31',
        ).map((r) => r.formatted).toList(),
        ['Romans 8:28-31'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Romans chapter 8 verses 28 up to 31',
        ).map((r) => r.formatted).toList(),
        ['Romans 8:28-31'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'John chapter 3 verse 1 to the end',
        ).map((r) => r.formatted).toList(),
        ['John 3:1'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          "John chapter 3 let's read from verse 16",
        ).map((r) => r.formatted).toList(),
        ['John 3:16'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'John chapter 3 look down at verse 16',
        ).map((r) => r.formatted).toList(),
        ['John 3:16'],
      );
    });

    test('parses single-chapter books without requiring chapter 1', () {
      expect(
        SpokenReferenceParser.extractReferences('Jude verse 24')
            .map((r) => r.formatted)
            .toList(),
        ['Jude 1:24'],
      );

      expect(
        SpokenReferenceParser.extractReferences('Philemon verse 6')
            .map((r) => r.formatted)
            .toList(),
        ['Philemon 1:6'],
      );

      expect(
        SpokenReferenceParser.extractReferences('3 John verse 2')
            .map((r) => r.formatted)
            .toList(),
        ['3 John 1:2'],
      );

      expect(
        SpokenReferenceParser.extractReferences('Second John from verses 4 to 6')
            .map((r) => r.formatted)
            .toList(),
        ['2 John 1:4-6'],
      );

      expect(
        SpokenReferenceParser.extractReferences('Obadiah verse 15')
            .map((r) => r.formatted)
            .toList(),
        ['Obadiah 1:15'],
      );
    });

    test('parses reversed reference order and chapter ordinals', () {
      expect(
        SpokenReferenceParser.extractReferences('verse 12 of John chapter 3')
            .map((r) => r.formatted)
            .toList(),
        ['John 3:12'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'the third chapter of John, verse 16',
        ).map((r) => r.formatted).toList(),
        ['John 3:16'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'the twentieth chapter of Exodus from verse 3',
        ).map((r) => r.formatted).toList(),
        ['Exodus 20:3'],
      );

      expect(
        SpokenReferenceParser.extractReferences('verse 24 of Jude')
            .map((r) => r.formatted)
            .toList(),
        ['Jude 1:24'],
      );

      final chapOnly = SpokenReferenceParser.extractReferences(
        'chapter 8 of Romans',
      );
      expect(chapOnly, hasLength(1));
      expect(chapOnly.first.isChapterOnly, isTrue);
      expect(chapOnly.first.formatted, 'Romans 8');
    });

    test('parses chapter-only announcements and avoids duplicates on full refs', () {
      final romans = SpokenReferenceParser.extractReferences(
        'Turn with me to Romans chapter 8',
      );
      expect(romans, hasLength(1));
      expect(romans.first.isChapterOnly, isTrue);
      expect(romans.first.formatted, 'Romans 8');

      final psalm = SpokenReferenceParser.extractReferences(
        'Let us open to Psalm 23',
      );
      expect(psalm, hasLength(1));
      expect(psalm.first.isChapterOnly, isTrue);
      expect(psalm.first.formatted, 'Psalms 23');

      final fullPsalm = SpokenReferenceParser.extractReferences(
        'Let us open to Psalm 23 verse 1',
      );
      expect(fullPsalm.map((r) => r.formatted).toList(), ['Psalms 23:1']);

      // Bare <Book> <Chapter> without the word "chapter"
      final bareKings = SpokenReferenceParser.extractReferences(
        'Alright 2 Kings 3.',
      );
      expect(bareKings, hasLength(1));
      expect(bareKings.first.isChapterOnly, isTrue);
      expect(bareKings.first.formatted, '2 Kings 3');

      final bareMark = SpokenReferenceParser.extractReferences(
        'Turn to Mark 4',
      );
      expect(bareMark, hasLength(1));
      expect(bareMark.first.isChapterOnly, isTrue);
      expect(bareMark.first.formatted, 'Mark 4');

      // False-positive safety on common English words
      expect(
        SpokenReferenceParser.extractReferences(
          'Please mark 2 things down on your notepad',
        ),
        isEmpty,
      );
      expect(
        SpokenReferenceParser.extractReferences('It acts 2 times faster now'),
        isEmpty,
      );
      expect(
        SpokenReferenceParser.extractReferences('I had a job 3 years ago'),
        isEmpty,
      );
    });

    test('parses gapped references with interjections between chapter and verse', () {
      expect(
        SpokenReferenceParser.extractReferences(
          'Alright 2 Kings 3 pardon me verse 27.',
        ).map((r) => r.formatted).toList(),
        ['2 Kings 3:27'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Alright, 2 Kings 3. Pardon me, verse 27.',
        ).map((r) => r.formatted).toList(),
        ['2 Kings 3:27'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Second Kings 3, sorry everyone, from verse 27 to 30',
        ).map((r) => r.formatted).toList(),
        ['2 Kings 3:27-30'],
      );

      expect(
        SpokenReferenceParser.extractReferences(
          'Alright Acts 2 pardon me verse 4',
        ).map((r) => r.formatted).toList(),
        ['Acts 2:4'],
      );

      // Must NOT bridge across another Bible book mention
      expect(
        SpokenReferenceParser.extractReferences(
          'Compare Romans 8 and John 3 verse 16',
        ).map((r) => r.formatted).toList(),
        ['Romans 8', 'John 3:16'],
      );
    });

    test('enforces canonical 66-book chapter and verse bounds', () {
      expect(SpokenReferenceParser.canonicalChapterCounts.length, 66);
      expect(
        SpokenReferenceParser.extractReferences('John chapter 25 verse 1'),
        isEmpty,
      );
      expect(
        SpokenReferenceParser.extractReferences('Jude chapter 2 verse 1'),
        isEmpty,
      );
      expect(
        SpokenReferenceParser.extractReferences('Psalms chapter 151 verse 1'),
        isEmpty,
      );
      expect(
        SpokenReferenceParser.extractReferences('John chapter 25'),
        isEmpty,
      );
      expect(
        SpokenReferenceParser.extractReferences('John 3:200'),
        isEmpty,
      );
    });

    test('extracts contextual follow-ups against active passage', () {
      expect(
        SpokenReferenceParser.extractContextualFollowUp(
          'from verse 12',
          activeBook: 'John',
          activeChapter: 3,
        )?.formatted,
        'John 3:12',
      );

      expect(
        SpokenReferenceParser.extractContextualFollowUp(
          'now look at verse 16',
          activeBook: 'John',
          activeChapter: 3,
          activeVerse: 12,
        )?.formatted,
        'John 3:16',
      );

      expect(
        SpokenReferenceParser.extractContextualFollowUp(
          'chapter 4 verse 1',
          activeBook: 'John',
          activeChapter: 3,
          activeVerse: 16,
        )?.formatted,
        'John 4:1',
      );

      expect(
        SpokenReferenceParser.extractContextualFollowUp(
          'chapter 25 verse 1',
          activeBook: 'John',
          activeChapter: 3,
          activeVerse: 16,
        ),
        isNull,
      );

      expect(
        SpokenReferenceParser.extractContextualFollowUp(
          'the next verse',
          activeBook: 'John',
          activeChapter: 3,
          activeVerse: 16,
        )?.formatted,
        'John 3:17',
      );

      expect(
        SpokenReferenceParser.extractContextualFollowUp(
          'the next verse',
          activeBook: 'John',
          activeChapter: 3,
        ),
        isNull,
      );
    });
  });

  group('IndirectQuoteMatcher & ScriptureListenerEngine', () {
    final sampleCorpus = const [
      IndexedBibleVerse(
        book: 'John',
        chapter: 3,
        verse: 16,
        text:
            'For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.',
      ),
      IndexedBibleVerse(
        book: 'Psalms',
        chapter: 23,
        verse: 4,
        text:
            'Yea, though I walk through the valley of the shadow of death, I will fear no evil: for thou art with me; thy rod and thy staff they comfort me.',
      ),
      IndexedBibleVerse(
        book: 'Hebrews',
        chapter: 11,
        verse: 1,
        text:
            'Now faith is the substance of things hoped for, the evidence of things not seen.',
      ),
      IndexedBibleVerse(
        book: 'Romans',
        chapter: 8,
        verse: 1,
        text:
            'There is therefore now no condemnation to them which are in Christ Jesus.',
      ),
      IndexedBibleVerse(
        book: 'Romans',
        chapter: 8,
        verse: 28,
        text:
            'And we know that all things work together for good to them that love God, to them who are the called according to his purpose.',
      ),
      IndexedBibleVerse(
        book: '2 Kings',
        chapter: 3,
        verse: 1,
        text:
            'Now Jehoram the son of Ahab began to reign over Israel in Samaria the eighteenth year of Jehoshaphat king of Judah.',
      ),
      IndexedBibleVerse(
        book: '2 Kings',
        chapter: 3,
        verse: 27,
        text:
            'Then he took his eldest son that should have reigned in his stead, and offered him for a burnt offering upon the wall.',
      ),
    ];

    test('matches indirect Bible quotes and ignores unrelated speech', () {
      final engine = ScriptureListenerEngine(sampleCorpus);

      final psalmMatches = engine.processTranscript(
        'Even though I walk through the valley of the shadow of death I will fear no evil',
      );
      expect(psalmMatches, isNotEmpty);
      expect(psalmMatches.first.kind, ScriptureMatchKind.indirectQuote);
      expect(psalmMatches.first.reference, 'Psalms 23:4');

      final hebrewsMatches = engine.processTranscript(
        'Remember church, faith is the substance of things hoped for and evidence of things not seen',
      );
      expect(hebrewsMatches, isNotEmpty);
      expect(hebrewsMatches.first.reference, 'Hebrews 11:1');

      final chatter = engine.processTranscript(
        'Welcome everyone to Sunday service, please silence your phones before we begin announcements',
      );
      expect(chatter, isEmpty);
    });

    test('pins exact references ahead of indirect quote matches', () {
      final engine = ScriptureListenerEngine(sampleCorpus);
      final matches = engine.processTranscript(
        'Turn to Romans eight verse twenty eight where it says all things work together for good to them that love God',
      );
      expect(matches, isNotEmpty);
      expect(matches.first.kind, ScriptureMatchKind.exactReference);
      expect(matches.first.reference, 'Romans 8:28');
      expect(matches.first.confidence, 1.0);
      expect(matches.first.previewText, contains('work together for good'));
    });

    test('stitches exact references split across consecutive utterances', () {
      final engine = ScriptureListenerEngine(sampleCorpus);
      final first = engine.processTranscript('Turn with me to the book of Romans');
      expect(first, isEmpty);

      final second = engine.processTranscript('chapter eight verse twenty eight');
      expect(second, isNotEmpty);
      expect(second.first.kind, ScriptureMatchKind.exactReference);
      expect(second.first.reference, 'Romans 8:28');
      expect(second.first.previewText, contains('work together for good'));
    });

    test('cleans Whisper non-speech hallucination markers and detects loops/ads', () {
      expect(
        WhisperServerTranscriber.cleanWhisperTranscript(
          ' [BLANK_AUDIO]  (music) Turn to John 3:16 [Music] ',
        ),
        'Turn to John 3:16',
      );
      expect(
        WhisperServerTranscriber.cleanWhisperTranscript('[BLANK_AUDIO]'),
        isEmpty,
      );
      expect(
        detectWhisperHallucination('Thanks for watching and subscribe!'),
        isNotNull,
      );
      expect(
        detectWhisperHallucination('the lord the lord lord lord lord lord'),
        isNotNull,
      );
      expect(
        detectWhisperHallucination('Turn to John chapter 3 verse 16'),
        isNull,
      );
      expect(computeDynamicAudioCtx(16000 * 2), 164); // 2s -> 100 + 64
      expect(computeDynamicAudioCtx(16000 * 30), 1500); // 30s -> capped at 1500
    });

    test('deduplicates repeated references within the 1.2s window and tags confidence bands', () {
      final engine = ScriptureListenerEngine(sampleCorpus);
      final t0 = DateTime(2026, 12, 29, 10, 0, 0);
      final first = engine.processTranscript('Turn to John 3:16', now: t0);
      expect(first, hasLength(1));
      expect(first.first.band, ScriptureConfidenceBand.confident);

      // Same reference 500ms later is suppressed by 1.2s dedup window
      final dup = engine.processTranscript(
        'Turn to John 3:16',
        now: t0.add(const Duration(milliseconds: 500)),
      );
      expect(dup, isEmpty);

      // After 1.5s it can be emitted again
      final later = engine.processTranscript(
        'Turn to John 3:16',
        now: t0.add(const Duration(milliseconds: 1500)),
      );
      expect(later, hasLength(1));
    });

    test('promotes armed pending chapter context when a verse immediately follows', () {
      final engine = ScriptureListenerEngine(sampleCorpus);
      final t0 = DateTime(2026, 12, 30, 10, 0, 0);

      final chapter = engine.processTranscript(
        'Open to Romans chapter 8',
        now: t0,
      );
      expect(chapter, hasLength(1));
      expect(chapter.first.kind, ScriptureMatchKind.chapterReference);
      expect(chapter.first.reference, 'Romans 8:1');
      expect(chapter.first.confidence, 0.85);
      expect(chapter.first.previewText, contains('no condemnation'));

      final promoted = engine.processTranscript(
        'from verse 28',
        now: t0.add(const Duration(seconds: 3)),
      );
      expect(promoted, hasLength(1));
      expect(promoted.first.kind, ScriptureMatchKind.exactReference);
      expect(promoted.first.reference, 'Romans 8:28');
      expect(promoted.first.confidence, 0.95);
      expect(promoted.first.previewText, contains('work together for good'));

      // Promoted chapter stays active in the single-slot context window
      final followUp = engine.processTranscript(
        'look at the next verse',
        now: t0.add(const Duration(seconds: 6)),
      );
      expect(followUp, hasLength(1));
      expect(followUp.first.kind, ScriptureMatchKind.contextualFollowUp);
      expect(followUp.first.reference, 'Romans 8:29');
      expect(followUp.first.confidence, 0.85);
    });

    test('handles gapped "2 Kings 3 pardon me verse 27", split utterances, and single-slot override', () {
      final engine = ScriptureListenerEngine(sampleCorpus);
      final t0 = DateTime(2026, 12, 30, 10, 0, 0);

      // 1. Same-utterance gapped reference
      final sameUtterance = engine.processTranscript(
        'Alright 2 Kings 3 pardon me verse 27.',
        now: t0,
      );
      expect(sameUtterance, hasLength(1));
      expect(sameUtterance.first.kind, ScriptureMatchKind.exactReference);
      expect(sameUtterance.first.reference, '2 Kings 3:27');
      expect(sameUtterance.first.confidence, 1.0);
      expect(sameUtterance.first.previewText, contains('eldest son'));

      // 2. Split across two utterances: bare chapter -> 85% verse 1, then verse 27
      engine.resetContext();
      final bareChap = engine.processTranscript(
        'Alright 2 Kings 3',
        now: t0,
      );
      expect(bareChap, hasLength(1));
      expect(bareChap.first.kind, ScriptureMatchKind.chapterReference);
      expect(bareChap.first.reference, '2 Kings 3:1');
      expect(bareChap.first.confidence, 0.85);
      expect(bareChap.first.previewText, contains('Jehoram'));

      final pairedVerse = engine.processTranscript(
        'pardon me verse 27.',
        now: t0.add(const Duration(seconds: 3)),
      );
      expect(pairedVerse, hasLength(1));
      expect(pairedVerse.first.kind, ScriptureMatchKind.exactReference);
      expect(pairedVerse.first.reference, '2 Kings 3:27');
      expect(pairedVerse.first.confidence, 0.95);
      expect(pairedVerse.first.previewText, contains('eldest son'));

      // 3. Single-slot override: recognizing a new (book, chapter) replaces the previous one
      engine.resetContext();
      final firstCtx = engine.processTranscript('Alright 2 Kings 3', now: t0);
      expect(firstCtx.first.reference, '2 Kings 3:1');

      final overrideCtx = engine.processTranscript(
        'Actually turn to Romans 8',
        now: t0.add(const Duration(seconds: 2)),
      );
      expect(overrideCtx, hasLength(1));
      expect(overrideCtx.first.kind, ScriptureMatchKind.chapterReference);
      expect(overrideCtx.first.reference, 'Romans 8:1');
      expect(overrideCtx.first.confidence, 0.85);

      final pairedAfterOverride = engine.processTranscript(
        'verse 28',
        now: t0.add(const Duration(seconds: 4)),
      );
      expect(pairedAfterOverride, hasLength(1));
      expect(pairedAfterOverride.first.reference, 'Romans 8:28');
      expect(pairedAfterOverride.first.kind, ScriptureMatchKind.exactReference);
      expect(pairedAfterOverride.first.confidence, 0.95);
    });

    test('demotes fast 95% promotion after 2 non-verse utterances or >15s, and blocks other-book false pairings', () {
      final engine = ScriptureListenerEngine(sampleCorpus);
      final t0 = DateTime(2026, 12, 30, 10, 0, 0);

      // 1. After 2 unrelated utterances, fast 95% promotion demotes to 85% contextual follow-up
      final chap1 = engine.processTranscript('Open to Romans chapter 8', now: t0);
      expect(chap1.first.reference, 'Romans 8:1');

      expect(
        engine.processTranscript(
          'Before we read, remember the youth retreat is this Saturday.',
          now: t0.add(const Duration(seconds: 3)),
        ),
        isEmpty,
      );
      expect(
        engine.processTranscript(
          'Please sign up in the lobby right after service.',
          now: t0.add(const Duration(seconds: 6)),
        ),
        isEmpty,
      );
      final laterVerse = engine.processTranscript(
        'verse 28',
        now: t0.add(const Duration(seconds: 9)),
      );
      expect(laterVerse, hasLength(1));
      expect(laterVerse.first.reference, 'Romans 8:28');
      expect(laterVerse.first.kind, ScriptureMatchKind.contextualFollowUp);
      expect(laterVerse.first.confidence, 0.85);

      // 2. After >15 seconds, fast 95% promotion demotes to 85% contextual follow-up
      engine.resetContext();
      final chap2 = engine.processTranscript('Open to Romans chapter 8', now: t0);
      expect(chap2.first.reference, 'Romans 8:1');
      final after16s = engine.processTranscript(
        'from verse 28',
        now: t0.add(const Duration(seconds: 16)),
      );
      expect(after16s, hasLength(1));
      expect(after16s.first.reference, 'Romans 8:28');
      expect(after16s.first.kind, ScriptureMatchKind.contextualFollowUp);
      expect(after16s.first.confidence, 0.85);

      // 3. Mentioning another book prevents false pairing against active Romans context
      engine.resetContext();
      final chap3 = engine.processTranscript('Open to Romans chapter 8', now: t0);
      expect(chap3.first.reference, 'Romans 8:1');
      expect(
        engine.processTranscript(
          'Isaiah also speaks about this in verse 5',
          now: t0.add(const Duration(seconds: 3)),
        ),
        isEmpty,
      );
    });

    test('resolves contextual follow-ups within 3-minute confirmed passage window', () {
      final engine = ScriptureListenerEngine(sampleCorpus);
      final t0 = DateTime(2026, 12, 30, 10, 0, 0);

      final initial = engine.processTranscript(
        'Open your Bibles to the book of John chapter 3 from verse 12',
        now: t0,
      );
      expect(initial, hasLength(1));
      expect(initial.first.kind, ScriptureMatchKind.exactReference);
      expect(initial.first.reference, 'John 3:12');
      expect(initial.first.confidence, 1.0);

      final v16 = engine.processTranscript(
        'now look at verse 16',
        now: t0.add(const Duration(seconds: 10)),
      );
      expect(v16, hasLength(1));
      expect(v16.first.kind, ScriptureMatchKind.contextualFollowUp);
      expect(v16.first.reference, 'John 3:16');
      expect(v16.first.confidence, 0.85);
      expect(v16.first.previewText, contains('For God so loved the world'));

      final v17 = engine.processTranscript(
        'the next verse',
        now: t0.add(const Duration(seconds: 20)),
      );
      expect(v17, hasLength(1));
      expect(v17.first.kind, ScriptureMatchKind.contextualFollowUp);
      expect(v17.first.reference, 'John 3:17');
      expect(v17.first.confidence, 0.85);

      final chap4 = engine.processTranscript(
        'chapter 4 verse 1',
        now: t0.add(const Duration(seconds: 30)),
      );
      expect(chap4, hasLength(1));
      expect(chap4.first.kind, ScriptureMatchKind.contextualFollowUp);
      expect(chap4.first.reference, 'John 4:1');
      expect(chap4.first.confidence, 0.85);

      // Mentioning another book does not false-trigger against active John context
      expect(
        engine.processTranscript(
          'In Romans look at verse 5',
          now: t0.add(const Duration(seconds: 40)),
        ),
        isEmpty,
      );

      // After 3 minutes without activity, confirmed passage context expires
      expect(
        engine.processTranscript(
          'look at verse 10',
          now: t0.add(const Duration(minutes: 4)),
        ),
        isEmpty,
      );
    });
  });

  group('BibleCorpusLoader & Full 31,102-verse Benchmark', () {
    test('parses Zestage schemaVersion 1 JSON cleanly', () {
      const sampleJson = '''
      {
        "schemaVersion": 1,
        "id": "nkjv",
        "name": "NEW KING JAMES VERSION",
        "books": [
          {
            "bookNumber": 19,
            "name": "Psalm",
            "chapters": {
              "23": {
                "1": "The LORD is my shepherd; I shall not want."
              }
            }
          }
        ]
      }
      ''';
      final loaded = BibleCorpusLoader.loadFromJsonString(sampleJson);
      expect(loaded.translationId, 'nkjv');
      expect(loaded.verses.length, 1);
      expect(loaded.verses.first.reference, 'Psalms 23:1');
    });

    test('indexes and queries installed full Zestage Bible rapidly with low false positives', () {
      final files = BibleCorpusLoader.discoverInstalledBibleFiles();
      if (files.isEmpty) {
        markTestSkipped('No installed Zestage Bible JSON found on this machine');
        return;
      }

      final loadSw = Stopwatch()..start();
      final corpus = BibleCorpusLoader.loadFromFile(files.first.path);
      final engine = ScriptureListenerEngine(corpus.verses);
      loadSw.stop();

      expect(engine.indexedVerseCount, greaterThan(30000));
      // Full 31k verse load + index (resilient to background CPU load in JIT test mode)
      expect(loadSw.elapsedMilliseconds, lessThan(10000));

      final querySw = Stopwatch()..start();
      final psalm = engine.processTranscript(
        'Even though I walk through the valley of the shadow of death I will fear no evil',
      );
      querySw.stop();

      expect(psalm, isNotEmpty);
      expect(psalm.first.reference, 'Psalms 23:4');
      expect(querySw.elapsedMilliseconds, lessThan(100));

      engine.resetContext();
      final phil = engine.processTranscript(
        'I can do all things through Christ who strengthens me',
      );
      expect(phil, isNotEmpty);
      expect(phil.first.reference, 'Philippians 4:13');

      engine.resetContext();
      final chatter = engine.processTranscript(
        'Good morning church, we are so glad you joined us today in the building for worship',
      );
      expect(chatter, isEmpty);
    });
  });

  group('Rust NativeAudioPipelineBridge (FFI)', () {
    test('resamples 48kHz stereo PCM16 and emits VAD segment with zero dropped samples', () {
      final dllPath = Platform.isWindows
          ? 'native/target/release/scripture_listener_native.dll'
          : Platform.isMacOS
          ? 'native/target/release/libscripture_listener_native.dylib'
          : 'native/target/release/libscripture_listener_native.so';
      final dllFile = File(dllPath);
      if (!dllFile.existsSync()) {
        markTestSkipped('Native library not built at $dllPath');
        return;
      }

      final bridge = NativeAudioPipelineBridge.open(
        libraryPath: dllFile.absolute.path,
        inputSampleRate: 48000,
        inputChannels: 2,
      );
      addTearDown(bridge.dispose);

      // 500ms silence -> 600ms 300Hz stereo speech tone -> 500ms silence at 48kHz
      final silence500ms = Int16List(24000 * 2);
      final speech600ms = Int16List(28800 * 2);
      for (var frame = 0; frame < 28800; frame++) {
        final sample =
            (math.sin(2.0 * math.pi * 300.0 * frame / 48000.0) * 9000.0)
                .round();
        speech600ms[frame * 2] = sample;
        speech600ms[frame * 2 + 1] = sample;
      }

      bridge.pushPcm16(silence500ms);
      bridge.pushPcm16(speech600ms);
      bridge.pushPcm16(silence500ms);

      final segment = bridge.pollSegment();
      expect(segment, isNotNull);
      expect(segment!.length, greaterThan(18000));

      final stats = bridge.stats();
      expect(stats.droppedSamples, 0);
      expect(stats.segmentsEmitted, 1);
      expect(stats.totalSamplesPushed, greaterThan(20000));

      // Device enumeration via cpal returns a valid list (may be empty on headless CI)
      final devices = bridge.listDevices(includeLoopback: true);
      expect(devices, isA<List<NativeAudioDevice>>());

      // WAV encoder produces a valid RIFF/WAVE header for the emitted segment
      final wav = encodeMono16kWav(segment);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(wav.length, 44 + segment.length * 2);
    });
  });

  group('SherpaStreamingTranscriber (Streaming Zipformer)', () {
    test('loads INT8 Zipformer and transcribes test WAV faster than real time on CPU', () {
      const modelDir = '.models/sherpa-onnx-streaming-zipformer-en-2023-06-26';
      final wavFile = File('$modelDir/test_wavs/0.wav');
      if (!wavFile.existsSync()) {
        markTestSkipped('Sherpa-ONNX model not downloaded at $modelDir');
        return;
      }

      final transcriber = SherpaStreamingTranscriber.open(modelDir: modelDir);
      addTearDown(transcriber.dispose);

      final bytes = wavFile.readAsBytesSync();
      final bd = ByteData.sublistView(bytes, 44);
      final samples = Float32List(bd.lengthInBytes ~/ 2);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
      }

      final sw = Stopwatch()..start();
      // Feed in 100ms streaming chunks + 1.2s trailing silence to trigger endpoint
      var transcript = '';
      for (var offset = 0; offset < samples.length; offset += 1600) {
        final end = math.min(offset + 1600, samples.length);
        final u = transcriber.feedAudio(samples.sublist(offset, end));
        if (u.finalizedText != null && u.finalizedText!.isNotEmpty) {
          transcript = u.finalizedText!;
        } else if (u.partialText.isNotEmpty) {
          transcript = u.partialText;
        }
      }
      final tail = transcriber.feedAudio(Float32List(16000));
      if (tail.finalizedText != null && tail.finalizedText!.isNotEmpty) {
        transcript = tail.finalizedText!;
      }
      sw.stop();

      final clipSecs = samples.length / 16000.0;
      final rtf = (sw.elapsedMilliseconds / 1000.0) / clipSecs;
      print(
        'Sherpa-ONNX decoded ${clipSecs.toStringAsFixed(2)}s in '
        '${sw.elapsedMilliseconds}ms (RTF=${rtf.toStringAsFixed(2)}x): "$transcript"',
      );
      expect(transcript.toUpperCase(), contains('AFTER EARLY NIGHTFALL'));
      expect(rtf, lessThan(1.0));
    });
  });

  group('AsrEngineConfig, Deepgram & Parakeet-TDT', () {
    test('serializes AsrEngineConfig and builds Deepgram Nova-3 URI with Bible keyterms', () {
      const cfg = AsrEngineConfig(
        mode: AsrEngineMode.autoHybrid,
        deepgramApiKey: 'secret-key',
        parakeetModelDir: '.models/parakeet',
        zipformerModelDir: '.models/zipformer',
        numThreads: 4,
      );
      final json = cfg.toJson();
      // API key must NOT be serialized into plain JSON settings
      expect(json.containsKey('deepgramApiKey'), isFalse);
      final restored = AsrEngineConfig.fromJson(json, deepgramApiKey: 'secret-key');
      expect(restored.mode, AsrEngineMode.autoHybrid);
      expect(restored.hasDeepgramKey, isTrue);
      expect(restored.parakeetModelDir, '.models/parakeet');

      final dg = DeepgramLiveTranscriber(apiKey: 'secret-key');
      final uri = dg.buildListenUri();
      expect(uri.host, 'api.deepgram.com');
      expect(uri.queryParameters['model'], 'nova-3');
      expect(uri.queryParameters['endpointing'], '75');
      expect(uri.queryParameters['encoding'], 'linear16');
      expect(uri.query, contains('keyterm=Habakkuk'));

      final pcm = DeepgramLiveTranscriber.float32ToLinear16Bytes(
        Float32List.fromList([0.0, 1.0, -1.0]),
      );
      expect(pcm.length, 6);
    });

    test('Parakeet-TDT-0.6B-v2 INT8 transcribes test WAV on CPU', () async {
      const modelDir = '.models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8';
      const wavPath = '.models/sherpa-onnx-streaming-zipformer-en-2023-06-26/test_wavs/0.wav';
      if (!Directory(modelDir).existsSync() || !File(wavPath).existsSync()) {
        markTestSkipped('Parakeet model or test WAV not present');
        return;
      }

      final parakeet = ParakeetOfflineTranscriber.open(modelDir: modelDir);
      addTearDown(parakeet.dispose);

      final bytes = File(wavPath).readAsBytesSync();
      final bd = ByteData.sublistView(bytes, 44);
      final samples = Float32List(bd.lengthInBytes ~/ 2);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
      }

      final sw = Stopwatch()..start();
      final text = await parakeet.transcribe(samples);
      sw.stop();

      final clipSecs = samples.length / 16000.0;
      final rtf = (sw.elapsedMilliseconds / 1000.0) / clipSecs;
      print(
        'Parakeet-TDT decoded ${clipSecs.toStringAsFixed(2)}s in '
        '${sw.elapsedMilliseconds}ms (RTF=${rtf.toStringAsFixed(2)}x): "$text"',
      );
      expect(text.toLowerCase(), contains('after early nightfall'));
    });

    test('ParakeetIsolateWorker loads and transcribes off the main isolate', () async {
      const modelDir = '.models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8';
      const wavPath = '.models/sherpa-onnx-streaming-zipformer-en-2023-06-26/test_wavs/0.wav';
      if (!Directory(modelDir).existsSync() || !File(wavPath).existsSync()) {
        markTestSkipped('Parakeet model or test WAV not present');
        return;
      }

      final worker = await ParakeetIsolateWorker.open(modelDir: modelDir);
      addTearDown(worker.dispose);

      final bytes = File(wavPath).readAsBytesSync();
      final bd = ByteData.sublistView(bytes, 44);
      final samples = Float32List(bd.lengthInBytes ~/ 2);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
      }

      final text = await worker.transcribe(samples);
      expect(text.toLowerCase(), contains('after early nightfall'));
    });

    test('SpeechModelManager defaults to Parakeet, detects installed models, and removes them', () async {
      final tempDir = await Directory.systemTemp.createTemp('zestage_models_');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final mgr = SpeechModelManager(modelsDirectory: tempDir);
      expect(SpeechModelManager.defaultModelId, 'parakeet-tdt-0.6b-v2-int8');
      expect(mgr.isInstalled(SpeechModelManager.defaultModelId), isFalse);

      // Simulate installed Parakeet directory with verification marker
      final parakeetDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8',
      )..createSync(recursive: true);
      File('${parakeetDir.path}${Platform.pathSeparator}tokens.txt')
          .writeAsStringSync('a 0\n');

      expect(mgr.isInstalled(SpeechModelManager.defaultModelId), isTrue);
      final cfg = mgr.buildConfig(
        mode: AsrEngineMode.autoHybrid,
        defaultLocalModelId: SpeechModelManager.defaultModelId,
        deepgramApiKey: 'dg-test',
      );
      expect(cfg.defaultLocalModelId, 'parakeet-tdt-0.6b-v2-int8');
      expect(cfg.parakeetModelDir, parakeetDir.path);

      expect(await mgr.removeModel(SpeechModelManager.defaultModelId), isTrue);
      expect(mgr.isInstalled(SpeechModelManager.defaultModelId), isFalse);
    });
  });

  group('TranscriptStitcher', () {
    test('deduplicates exact overlap words and merges incomplete sentences', () {
      final res = TranscriptStitcher.stitch(
        previousText: 'The bible says in John that',
        incomingText: 'that whosoever believes',
        elapsedSincePrevious: const Duration(seconds: 2),
      );
      expect(res.shouldMergeWithPrevious, isTrue);
      expect(res.text, 'The bible says in John that whosoever believes');
    });

    test('repairs clipped mid-word prefixes across chunk boundaries', () {
      final res = TranscriptStitcher.stitch(
        previousText: 'The bible says in John that who',
        incomingText: 'whosoever believes',
        elapsedSincePrevious: const Duration(seconds: 2),
      );
      expect(res.shouldMergeWithPrevious, isTrue);
      expect(res.text, 'The bible says in John that whosoever believes');
    });

    test('starts a clean new line after terminal punctuation while stripping overlap stutter', () {
      final res = TranscriptStitcher.stitch(
        previousText: 'For God so loved the world.',
        incomingText: 'world He gave His only begotten Son.',
        elapsedSincePrevious: const Duration(seconds: 2),
      );
      expect(res.shouldMergeWithPrevious, isFalse);
      expect(res.text, 'He gave His only begotten Son.');
    });
  });
}

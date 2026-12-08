import 'package:flutter_test/flutter_test.dart';
import 'package:zestage/data/database/app_database.dart';
import 'package:zestage/data/database/bible_service.dart';
import 'package:zestage/domain/models/bible_models.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/studio_ui/components/slide_studio/sermon_notes_parser.dart';

/// Test stub for BibleService that returns deterministic verses for scripture auto-expansion.
class TestBibleService extends BibleService {
  final Map<String, List<BibleVerseItem>> simulatedVerses;

  TestBibleService({this.simulatedVerses = const {}});

  @override
  Future<List<BibleVerseItem>> queryReference(
    String referenceString, {
    String? versionAbbr,
  }) async {
    final normalized = referenceString.trim();
    if (simulatedVerses.containsKey(normalized)) {
      return simulatedVerses[normalized]!;
    }
    return super.queryReference(referenceString, versionAbbr: versionAbbr);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late TestBibleService bibleService;

  setUp(() async {
    db = AppDatabase.inMemory();
    bibleService = TestBibleService(
      simulatedVerses: {
        'Rom 8:28': [
          const BibleVerseItem(
            bookNumber: 45,
            bookName: 'Romans',
            chapter: 8,
            verse: 28,
            text: 'And we know that all things work together for good to them that love God.',
            translationAbbrev: 'KJV',
          ),
        ],
        'John 3:16': [
          const BibleVerseItem(
            bookNumber: 43,
            bookName: 'John',
            chapter: 3,
            verse: 16,
            text: 'For God so loved the world, that he gave his only begotten Son.',
            translationAbbrev: 'KJV',
          ),
        ],
        'John 3:16-17': [
          const BibleVerseItem(
            bookNumber: 43,
            bookName: 'John',
            chapter: 3,
            verse: 16,
            text: 'For God so loved the world, that he gave his only begotten Son.',
            translationAbbrev: 'KJV',
          ),
          const BibleVerseItem(
            bookNumber: 43,
            bookName: 'John',
            chapter: 3,
            verse: 17,
            text: 'For God sent not his Son into the world to condemn the world.',
            translationAbbrev: 'KJV',
          ),
        ],
      },
    );
    await bibleService.initialize(database: db, connectRepository: false);
  });

  tearDown(() {
    db.close();
  });

  group('SermonNotesParser Outline Grammar & Markdown Structure', () {
    test('parses Markdown titles (#) and section headers (##) into distinct slides', () async {
      const outline = '''
# Sunday Sermon: The Power of Hope

## 1. Grounded in Promise
- Hope does not disappoint
- Anchored in Christ
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(2));

      // First slide: Title slide
      expect(slides[0].header, equals('Sunday Sermon: The Power of Hope'));
      expect(slides[0].template, equals(SlideTemplate.titleSubtitle));
      expect(slides[0].bullets, isEmpty);

      // Second slide: Heading + bullets
      expect(slides[1].header, equals('1. Grounded in Promise'));
      expect(slides[1].template, equals(SlideTemplate.headingBullets));
      expect(slides[1].bullets, equals(['Hope does not disappoint', 'Anchored in Christ']));
      expect(slides[1].isProgressiveReveal, isTrue);
      expect(slides[1].totalSteps, equals(2));
      expect(slides[1].visibleStep, equals(1));
    });

    test('parses Roman numerals (I. , II. ) and POINT [N]: as slide headers', () async {
      const outline = '''
I. The Nature of Faith
- Substance of things hoped for
- Evidence of things not seen

POINT 2: The Reward of Faith
- Without faith it is impossible to please God
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(2));
      expect(slides[0].header, equals('The Nature of Faith'));
      expect(slides[0].bullets.length, equals(2));

      expect(slides[1].header, equals('The Reward of Faith'));
      expect(slides[1].bullets.length, equals(1));
    });

    test('supports bullet list markers: dashes (-), asterisks (*), bullets (•), and numbers (1))', () async {
      const outline = '''
## Diverse Bullet Formats
- Dash bullet point
* Asterisk bullet point
• Unicode bullet point
1) Parenthesis numbered point
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].bullets.length, equals(4));
      expect(slides[0].bullets[0], equals('Dash bullet point'));
      expect(slides[0].bullets[1], equals('Asterisk bullet point'));
      expect(slides[0].bullets[2], equals('Unicode bullet point'));
      expect(slides[0].bullets[3], equals('Parenthesis numbered point'));
    });

    test('explicit slide divider (--- or ***) forces a slide break', () async {
      const outline = '''
## Introduction
First thought on intro
---
## Conclusion
Final thought
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(2));
      expect(slides[0].header, equals('Introduction'));
      expect(slides[1].header, equals('Conclusion'));
    });

    test('two-column comparison syntax (Left || Right or Left vs Right)', () async {
      const outline = '''
## Comparison of Covenants
The Old Covenant || The New Covenant
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].template, equals(SlideTemplate.twoColumn));
      expect(slides[0].body, equals('The Old Covenant'));
      expect(slides[0].secondaryBody, equals('The New Covenant'));
    });

    test('key quote syntax (> "Quote" - Author)', () async {
      const outline = '''
> "He is no fool who gives what he cannot keep to gain what he cannot lose." - Jim Elliot
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].template, equals(SlideTemplate.keyQuote));
      expect(slides[0].header, equals('Key Quote'));
      expect(slides[0].body, contains('He is no fool who gives what he cannot keep'));
      expect(slides[0].footer, equals('Jim Elliot'));
    });
  });

  group('SermonNotesParser Auto-Pagination (>5 Bullets)', () {
    test('does not paginate when bullets are <= 5', () async {
      const outline = '''
## Five Essentials
- Bullet 1
- Bullet 2
- Bullet 3
- Bullet 4
- Bullet 5
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].header, equals('Five Essentials'));
      expect(slides[0].bullets.length, equals(5));
      expect(slides[0].totalSteps, equals(5));
    });

    test('auto-paginates 8 bullets into two slides (5 + 3) with Part 1 and Part 2 suffixes', () async {
      const outline = '''
## Core Principles
- Point 1
- Point 2
- Point 3
- Point 4
- Point 5
- Point 6
- Point 7
- Point 8
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(2));

      // Part 1
      expect(slides[0].header, equals('Core Principles (Part 1)'));
      expect(slides[0].bullets.length, equals(5));
      expect(slides[0].bullets.first, equals('Point 1'));
      expect(slides[0].bullets.last, equals('Point 5'));
      expect(slides[0].totalSteps, equals(5));

      // Part 2
      expect(slides[1].header, equals('Core Principles (Part 2)'));
      expect(slides[1].bullets.length, equals(3));
      expect(slides[1].bullets.first, equals('Point 6'));
      expect(slides[1].bullets.last, equals('Point 8'));
      expect(slides[1].totalSteps, equals(3));
    });

    test('auto-paginates 12 bullets into 3 slides (5 + 5 + 2)', () async {
      final bullets = List.generate(12, (i) => '- Item ${i + 1}').join('\n');
      final outline = '## Extended Outline\n$bullets';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(3));
      expect(slides[0].header, equals('Extended Outline (Part 1)'));
      expect(slides[0].bullets.length, equals(5));

      expect(slides[1].header, equals('Extended Outline (Part 2)'));
      expect(slides[1].bullets.length, equals(5));

      expect(slides[2].header, equals('Extended Outline (Part 3)'));
      expect(slides[2].bullets.length, equals(2));
    });
  });

  group('SermonNotesParser Slash Commands & Scripture Auto-Expansion', () {
    test('/verse Rom 8:28 auto-expands into scriptureCallout slide with verse text', () async {
      const outline = '''
## Main Point
- Trust in Divine sovereignty

/verse Rom 8:28

## Next Point
- Walking forward
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(3));

      // Middle slide is the auto-expanded scripture slide
      final scriptureSlide = slides[1];
      expect(scriptureSlide.category, equals(SlideCategory.bible));
      expect(scriptureSlide.template, equals(SlideTemplate.scriptureCallout));
      expect(scriptureSlide.header, contains('Romans 8:28'));
      expect(
        scriptureSlide.body,
        equals('And we know that all things work together for good to them that love God.'),
      );
      expect(scriptureSlide.footer, equals('KJV'));
      expect(scriptureSlide.speakerNotes, contains('Romans 8:28'));
    });

    test('/verse with multi-verse range formats header with verse range', () async {
      const outline = '''
/verse John 3:16-17
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      final slide = slides.first;
      expect(slide.template, equals(SlideTemplate.scriptureCallout));
      expect(slide.header, contains('John 3:16-17'));
      expect(slide.body, contains('For God so loved the world'));
      expect(slide.body, contains('For God sent not his Son'));
    });
  });

  group('SermonNotesParser Inline Scripture & Speaker Notes', () {
    test('standalone scripture citation on a line creates scriptureCallout slide', () async {
      const outline = '''
## Foundation
- Life in the Spirit

John 3:16
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(2));
      expect(slides[1].template, equals(SlideTemplate.scriptureCallout));
      expect(slides[1].header, contains('John 3:16'));
      expect(slides[1].body, contains('For God so loved the world'));
    });

    test('bracketed scripture citation [John 3:16] creates scriptureCallout slide', () async {
      const outline = '''
[John 3:16]
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].template, equals(SlideTemplate.scriptureCallout));
      expect(slides[0].header, contains('John 3:16'));
    });

    test('inline scripture reference in bullet attaches note to preceding slide', () async {
      const outline = '''
## Walk Worthy
- Live in unity (Rom 8:28)
- Guard your speech
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].speakerNotes, contains('Rom 8:28'));
    });

    test('extracts [Note: ...] and > Note: ... attaching to slide speakerNotes', () async {
      const outline = '''
## Point One: Humility
- Put others first
[Note: Share the missionary illustration here]
> Note: Check stage countdown clock
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].speakerNotes, contains('Share the missionary illustration here'));
      expect(slides[0].speakerNotes, contains('Check stage countdown clock'));
    });

    test('extracts Speaker Note: ... syntax for slide speakerNotes', () async {
      const outline = '''
# Welcome
Speaker Note: Welcome all first-time visitors warmly
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].speakerNotes, equals('Welcome all first-time visitors warmly'));
    });
  });

  group('SermonNotesParser Fallbacks & Robustness', () {
    test('returns empty list when input text is blank or whitespace', () async {
      expect(await SermonNotesParser.parseOutline(rawText: '', bibleService: bibleService), isEmpty);
      expect(await SermonNotesParser.parseOutline(rawText: '   \n  \n  ', bibleService: bibleService), isEmpty);
    });

    test('unresolvable scripture reference falls back gracefully without throwing', () async {
      const outline = '''
/verse NonExistentBook 99:99
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      final fallbackSlide = slides.first;
      expect(fallbackSlide.template, equals(SlideTemplate.scriptureCallout));
      expect(fallbackSlide.header, equals('NonExistentBook 99:99'));
      expect(fallbackSlide.body, contains('NonExistentBook 99:99'));
      expect(fallbackSlide.speakerNotes, contains('NonExistentBook 99:99'));
    });

    test('outline without headings defaults to title slide or sermon slide', () async {
      const outline = '''
- Plain bullet without header A
- Plain bullet without header B
''';

      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );

      expect(slides.length, equals(1));
      expect(slides[0].header, isNotEmpty);
      expect(slides[0].bullets.length, equals(2));
    });

    test('pairs # H1 title with an immediate subtitle line without turning into bullets', () async {
      const outline = '''
# Living in Grace
Walking in unmerited favor
''';
      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );
      expect(slides.length, equals(1));
      expect(slides[0].template, equals(SlideTemplate.titleSubtitle));
      expect(slides[0].header, equals('Living in Grace'));
      expect(slides[0].subHeader, equals('Walking in unmerited favor'));
      expect(slides[0].bullets, isEmpty);
    });

    test('does not false-positive ordinary prose containing " vs " into twoColumn', () async {
      const outline = '''
## Understanding Grace
This long sermon sentence compares living in quiet humility vs trying to earn approval through endless striving every single day
''';
      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );
      expect(slides.length, equals(1));
      expect(slides[0].template, isNot(equals(SlideTemplate.twoColumn)));
    });

    test('attaches trailing speaker note after a quote to the quote slide', () async {
      const outline = '''
> "Grace is free, but not cheap." - Dietrich Bonhoeffer
[Note: Pause for reflection]
''';
      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
      );
      expect(slides.length, equals(1));
      expect(slides[0].template, equals(SlideTemplate.keyQuote));
      expect(slides[0].speakerNotes, contains('Pause for reflection'));
    });

    test('extracts multi-word book references and optionally expands inline verses', () async {
      final refs = SermonNotesParser.extractScriptureReferences(
        'Read Song of Solomon 2:1 and Rom 8:28 today.',
      );
      expect(refs, equals(['Song of Solomon 2:1', 'Rom 8:28']));

      const outline = '''
## Promises
- God works all things together (Rom 8:28)
''';
      final slides = await SermonNotesParser.parseOutline(
        rawText: outline,
        bibleService: bibleService,
        expandInlineScriptures: true,
      );
      expect(slides.length, equals(2));
      expect(slides[0].template, equals(SlideTemplate.headingBullets));
      expect(slides[1].template, equals(SlideTemplate.scriptureCallout));
      expect(slides[1].header, contains('Romans 8:28'));
    });

    test('paginates multi-verse scripture passages when maxVersesPerScriptureSlide is set', () async {
      final slides = await SermonNotesParser.createScriptureSlides(
        reference: 'John 3:16-17',
        bibleService: bibleService,
        defaultBackground: BackgroundSpec.shaderAurora,
        maxVersesPerSlide: 1,
      );
      expect(slides.length, equals(2));
      expect(slides[0].header, contains('John 3:16'));
      expect(slides[1].header, contains('John 3:17'));
    });
  });
}

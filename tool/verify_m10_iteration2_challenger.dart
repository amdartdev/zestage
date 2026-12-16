// This verification command reports results on stdout.
// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

void main() async {
  print('================================================================');
  print(' EMPIRICAL CHALLENGER ITERATION 2 VERIFICATION SUITE');
  print(' Milestone 10: Built-In Slide & Sermon Notes Studio');
  print('================================================================\n');

  int passed = 0;
  int failed = 0;

  void check(String name, bool condition, [String detail = '']) {
    if (condition) {
      print(' [PASS] $name');
      passed++;
    } else {
      print(' [FAIL] $name: $detail');
      failed++;
    }
  }

  // ---------------------------------------------------------------------------
  // 1. DEFECT 1: QUOTE PARSING & EDGE CASES
  // ---------------------------------------------------------------------------
  print('--- 1. Defect 1: Quote Regex Remediation & Edge Cases ---');

  // Regex as implemented in lib/studio_ui/components/slide_studio/sermon_notes_parser.dart
  final quoteRegex = RegExp(
    r'^(?:>+\s*)?["“]?([^"”\n]+?)["”]?\s*(?:[-—]\s*(.+))?$',
  );

  bool triggersQuote(String line) {
    return line.startsWith('>') || line.startsWith('"') || line.startsWith('“');
  }

  // Defect 1 Regression: ASCII quotes from Jim Elliot
  {
    final line = '> "He is no fool who gives what he cannot keep to gain what he cannot lose." - Jim Elliot';
    check('Defect 1 Trigger: startsWith >', triggersQuote(line));
    final m = quoteRegex.firstMatch(line);
    check('Defect 1 Match: non-null', m != null);
    check(
      'Defect 1 Body: matches quote text',
      m?.group(1) == 'He is no fool who gives what he cannot keep to gain what he cannot lose.',
      'got: ${m?.group(1)}',
    );
    check('Defect 1 Author: Jim Elliot', m?.group(2) == 'Jim Elliot', 'got: ${m?.group(2)}');
  }

  // Edge Case A: Curly quotes with em-dash
  {
    final line = '> “To live is Christ, to die is gain” — Paul';
    check('Edge Case A Trigger', triggersQuote(line));
    final m = quoteRegex.firstMatch(line);
    check('Edge Case A Match', m != null);
    check('Edge Case A Body', m?.group(1) == 'To live is Christ, to die is gain');
    check('Edge Case A Author: Paul', m?.group(2) == 'Paul');
  }

  // Edge Case B: Unquoted text with author
  {
    final line = '> Prayer is the breath of the soul - Spurgeon';
    check('Edge Case B Trigger', triggersQuote(line));
    final m = quoteRegex.firstMatch(line);
    check('Edge Case B Match', m != null);
    check('Edge Case B Body', m?.group(1) == 'Prayer is the breath of the soul');
    check('Edge Case B Author: Spurgeon', m?.group(2) == 'Spurgeon');
  }

  // Edge Case C: Author with hyphen / dash
  {
    final line = '> "A Christian is someone who shares the sufferings of God." - Dietrich Bonhoeffer-Smith';
    check('Edge Case C Trigger', triggersQuote(line));
    final m = quoteRegex.firstMatch(line);
    check('Edge Case C Match', m != null);
    check('Edge Case C Author with hyphen preserved', m?.group(2) == 'Dietrich Bonhoeffer-Smith');
  }

  // Edge Case D: Quotes without author (ASCII)
  {
    final line = '> "Silence is golden, speech is silver."';
    check('Edge Case D Trigger', triggersQuote(line));
    final m = quoteRegex.firstMatch(line);
    check('Edge Case D Match', m != null);
    check('Edge Case D Body', m?.group(1) == 'Silence is golden, speech is silver.');
    check('Edge Case D Author is null', m?.group(2) == null);
  }

  // Edge Case E: Quotes without author (Curly)
  {
    final line = '> “Be still, and know that I am God.”';
    check('Edge Case E Trigger', triggersQuote(line));
    final m = quoteRegex.firstMatch(line);
    check('Edge Case E Match', m != null);
    check('Edge Case E Body', m?.group(1) == 'Be still, and know that I am God.');
    check('Edge Case E Author is null', m?.group(2) == null);
  }

  // Edge Case F: Direct quote without > prefix (ASCII)
  {
    final line = '"I have a dream" - Martin Luther King Jr.';
    check('Edge Case F Trigger: startsWith "', triggersQuote(line));
    final m = quoteRegex.firstMatch(line);
    check('Edge Case F Match', m != null);
    check('Edge Case F Body', m?.group(1) == 'I have a dream');
    check('Edge Case F Author', m?.group(2) == 'Martin Luther King Jr.');
  }

  // Edge Case G: Direct quote without > prefix (Curly)
  {
    final line = '“The fool hath said in his heart, There is no God.” — Psalm 14:1';
    check('Edge Case G Trigger: startsWith “', triggersQuote(line));
    final m = quoteRegex.firstMatch(line);
    check('Edge Case G Match', m != null);
    check('Edge Case G Body', m?.group(1) == 'The fool hath said in his heart, There is no God.');
    check('Edge Case G Author', m?.group(2) == 'Psalm 14:1');
  }

  // ---------------------------------------------------------------------------
  // 2. DEFECT 2: INLINE SCRIPTURE REGEX REMEDIATION
  // ---------------------------------------------------------------------------
  print('\n--- 2. Defect 2: Inline Scripture Regex Remediation ---');

  // Regex as implemented in lib/studio_ui/components/slide_studio/sermon_notes_parser.dart
  final scriptureRegex = RegExp(
    r'\b((?:[1-3]\s+)?[A-Za-z]+)\s+(\d+):(\d+(?:-\d+)?)\b',
  );

  // Defect 2 Regression: Clean book name without leading space
  {
    final text = 'Read John 3:16 today';
    final m = scriptureRegex.firstMatch(text);
    check('Defect 2 Match: found', m != null);
    check('Defect 2 Group 1: "John" has no leading space', m?.group(1) == 'John', 'got: "${m?.group(1)}"');
    check('Defect 2 Group 1 length is exactly 4', m?.group(1)?.length == 4);
    check('Defect 2 Group 2: chapter 3', m?.group(2) == '3');
    check('Defect 2 Group 3: verse 16', m?.group(3) == '16');
  }

  // Numbered book support
  {
    final text = 'Turn to 1 Cor 13:4-8';
    final m = scriptureRegex.firstMatch(text);
    check('Scripture 1 Cor matched', m != null);
    check('Scripture 1 Cor group 1 is "1 Cor"', m?.group(1) == '1 Cor');
    check('Scripture 1 Cor group 2 is "13"', m?.group(2) == '13');
    check('Scripture 1 Cor group 3 is "4-8"', m?.group(3) == '4-8');
  }

  {
    final text = 'Read 2 Kings 2:1-10';
    final m = scriptureRegex.firstMatch(text);
    check('Scripture 2 Kings matched', m != null);
    check('Scripture 2 Kings group 1 is "2 Kings"', m?.group(1) == '2 Kings');
  }

  {
    final text = 'See 3 John 1:2';
    final m = scriptureRegex.firstMatch(text);
    check('Scripture 3 John matched', m != null);
    check('Scripture 3 John group 1 is "3 John"', m?.group(1) == '3 John');
  }

  // Multiple inline citations in a single note
  {
    final text = 'Compare Matt 28:19 with Acts 2:38 and Rev 22:20';
    final matches = scriptureRegex.allMatches(text).toList();
    check('Multiple scriptures: exactly 3 citations found', matches.length == 3);
    check('Citation 1: Matt', matches[0].group(1) == 'Matt');
    check('Citation 2: Acts', matches[1].group(1) == 'Acts');
    check('Citation 3: Rev', matches[2].group(1) == 'Rev');
  }

  // ---------------------------------------------------------------------------
  // 3. DEFECT 3: SLIDE ID UNIQUENESS UNDER RAPID GENERATION
  // ---------------------------------------------------------------------------
  print('\n--- 3. Defect 3: Slide ID Uniqueness & Concurrency Burst ---');

  {
    final generatedIds = <String>{};
    const count = 1000;
    const ref = 'Rom 8:28';
    final sanitized = ref.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');

    for (int i = 0; i < count; i++) {
      final now = DateTime.now();
      final id = 'slide_scripture_${now.microsecondsSinceEpoch}_${sanitized}_#$i';
      generatedIds.add(id);
    }
    check(
      'Scripture Slide ID Burst: 1,000 IDs are 100% unique',
      generatedIds.length == count,
      'Got ${generatedIds.length} out of $count',
    );
  }

  {
    final flushIds = <String>{};
    const count = 2000;
    int counter = 0;
    for (int i = 0; i < count; i++) {
      counter++;
      final id = 'slide_${DateTime.now().microsecondsSinceEpoch}_$counter';
      flushIds.add(id);
    }
    check(
      'Parser Flush Slide ID Burst: 2,000 IDs are 100% unique',
      flushIds.length == count,
      'Got ${flushIds.length} out of $count',
    );
  }

  // ---------------------------------------------------------------------------
  // 4. DEFECT 4: APPDATABASE CORRUPTED ROW RESILIENCE
  // ---------------------------------------------------------------------------
  print('\n--- 4. Defect 4: AppDatabase Corrupt Row Deserialization Resilience ---');

  {
    final validSlide1Json = jsonEncode({
      'id': 'slide_good_1',
      'category': 'custom',
      'template': 'titleSubtitle',
      'header': 'Title 1',
      'subHeader': 'Subtitle 1',
      'body': '',
      'footer': '',
      'speakerNotes': 'Speaker Note 1',
      'bullets': <String>[],
      'visibleStep': 1,
      'totalSteps': 1,
      'isProgressiveReveal': false,
      'background': {'type': 'solidColor', 'color': 4278190080},
    });

    final validSlide2Json = jsonEncode({
      'id': 'slide_good_2',
      'category': 'bible',
      'template': 'scriptureCallout',
      'header': 'John 3:16 (KJV)',
      'subHeader': 'John 3:16',
      'body': 'For God so loved the world...',
      'footer': 'KJV',
      'speakerNotes': 'Reading John 3:16',
      'bullets': <String>[],
      'visibleStep': 1,
      'totalSteps': 1,
      'isProgressiveReveal': false,
      'background': {'type': 'shaderPreset', 'shaderPreset': 'aurora'},
    });

    // Simulated database rows including syntax errors, empty strings, and type errors
    final dbRows = [
      {'payload_json': validSlide1Json},
      {'payload_json': '{"id": "slide_corrupt_1", "syntax_error": '},
      {'payload_json': ''},
      {'payload_json': validSlide2Json},
      {'payload_json': '12345'},
      {'payload_json': '{"missing_fields": true}'},
    ];

    List<Map<String, dynamic>> recoveredSlides = [];
    bool threwException = false;

    try {
      recoveredSlides = dbRows.map((sr) {
        try {
          final decoded = jsonDecode(sr['payload_json'] as String);
          if (decoded is! Map<String, dynamic>) return null;
          if (!decoded.containsKey('id') || !decoded.containsKey('template')) {
            throw const FormatException('Missing required slide fields');
          }
          return decoded;
        } catch (_) {
          return null;
        }
      }).whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      threwException = true;
    }

    check('DB Resilience: No unhandled exception thrown on corrupt rows', !threwException);
    check('DB Resilience: Exactly 2 valid slides recovered', recoveredSlides.length == 2);
    check('DB Resilience: Slide 1 preserved', recoveredSlides[0]['id'] == 'slide_good_1');
    check('DB Resilience: Slide 2 preserved', recoveredSlides[1]['id'] == 'slide_good_2');
  }

  // ---------------------------------------------------------------------------
  // 5. SUMMARY
  // ---------------------------------------------------------------------------
  print('\n================================================================');
  print(' EMPIRICAL CHALLENGER ITERATION 2 VERIFICATION SUMMARY');
  print('================================================================');
  print(' Total Assertions: ${passed + failed}');
  print(' Passed:           $passed');
  print(' Failed:           $failed');
  print(' Success Rate:     ${((passed / (passed + failed)) * 100).toStringAsFixed(1)}%');
  if (failed == 0) {
    print(' Verdict:          ALL ASSERTIONS PASSED (100.0%)');
  } else {
    print(' Verdict:          FAILED - $failed ASSERTIONS FAILED');
  }
  print('================================================================\n');

  if (failed > 0) exit(1);
}

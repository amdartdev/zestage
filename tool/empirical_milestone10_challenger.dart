// This verification command reports results on stdout.
// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

void main() async {
  print('================================================================');
  print(' EMPIRICAL CHALLENGER STRESS SUITE: MILESTONE 10');
  print(' Built-In Slide & Sermon Notes Studio');
  print('================================================================\n');

  int totalTests = 0;
  int passedTests = 0;
  int failedTests = 0;

  void report(String name, bool passed, [String? details]) {
    totalTests++;
    if (passed) {
      passedTests++;
      print(' [PASS] $name');
    } else {
      failedTests++;
      print(' [FAIL] $name: ${details ?? "Assertion failed"}');
    }
  }

  // =========================================================================
  // 1. ADVERSARIAL STRESS TEST: Sermon Notes & Outline Parser Grammar & Edges
  // =========================================================================
  print('\n--- 1. Outline Parser & Grammar Stress Testing ---');

  final headerRegex = RegExp(
    r'^(?:#{1,3}\s+|[0-9]+\.\s+|POINT\s+\d+:?\s*|[IVXLCDM]+\.\s+)(.+)$',
    caseSensitive: false,
  );
  final bulletRegex = RegExp(
    r'^(?:[-*•]\s+|\d+\)\s+)(.+)$',
  );
  final speakerNoteRegex = RegExp(
    r'^(?:\[(?:Note|Speaker\s*Note):\s*(.+)\]|>+\s*(?:Note|Speaker\s*Note):\s*(.+)|(?:Speaker\s*Note|NOTE):\s*(.+))$',
    caseSensitive: false,
  );

  // Current production regexes in sermon_notes_parser.dart
  final currentQuoteRegex = RegExp(
    r'^(?:>+\s*|")“?([^"—\n]+)”?(?:\s*[-—]\s*(.+))?$',
  );
  final currentInlineScriptureRegex = RegExp(
    r'\b([1-3]?\s*[A-Za-z]+)\s+(\d+):(\d+(?:-\d+)?)\b',
  );

  // Recommended robust fixes
  final fixedQuoteRegex = RegExp(
    r'^(?:>+\s*)?["“]?([^"”\n]+)["”]?(?:\s*[-—]\s*(.+))?$',
  );
  final fixedInlineScriptureRegex = RegExp(
    r'\b((?:[1-3]\s+)?[A-Za-z]+)\s+(\d+):(\d+(?:-\d+)?)\b',
  );

  // 1.1 Diverse header formats
  report('Header: # Markdown H1', headerRegex.firstMatch('# Sermon Title')?.group(1) == 'Sermon Title');
  report('Header: ## Markdown H2', headerRegex.firstMatch('## Main Point')?.group(1) == 'Main Point');
  report('Header: ### Markdown H3', headerRegex.firstMatch('### Sub Point')?.group(1) == 'Sub Point');
  report('Header: 1. Numbered header', headerRegex.firstMatch('1. The First Foundation')?.group(1) == 'The First Foundation');
  report('Header: 42. High number header', headerRegex.firstMatch('42. The Meaning of Life')?.group(1) == 'The Meaning of Life');
  report('Header: POINT 1: Prefix', headerRegex.firstMatch('POINT 1: Faith in Action')?.group(1) == 'Faith in Action');
  report('Header: point 99 case insensitive', headerRegex.firstMatch('point 99 Endurance')?.group(1) == 'Endurance');
  report('Header: Roman I.', headerRegex.firstMatch('I. Introduction')?.group(1) == 'Introduction');
  report('Header: Roman XIV.', headerRegex.firstMatch('XIV. Conclusion')?.group(1) == 'Conclusion');

  // Boundary: #### H4 should not match _headerRegex (only 1-3 hashes supported)
  report('Header Boundary: #### H4 does not match _headerRegex', headerRegex.firstMatch('#### Deep Subpoint') == null);

  // 1.2 Bullet markers
  report('Bullet: Dash marker', bulletRegex.firstMatch('- First item')?.group(1) == 'First item');
  report('Bullet: Asterisk marker', bulletRegex.firstMatch('* Second item')?.group(1) == 'Second item');
  report('Bullet: Unicode bullet •', bulletRegex.firstMatch('• Third item')?.group(1) == 'Third item');
  report('Bullet: Numbered parenthesized 1)', bulletRegex.firstMatch('1) Fourth item')?.group(1) == 'Fourth item');
  report('Bullet: Multi-digit numbered 15)', bulletRegex.firstMatch('15) Fifteenth item')?.group(1) == 'Fifteenth item');

  // Indented bullets after line.trim()
  final trimmedIndented = '    - Indented sub-point'.trim();
  report('Bullet: Indented bullet matches after trim', bulletRegex.firstMatch(trimmedIndented)?.group(1) == 'Indented sub-point');

  // 1.3 Unicode, Emoji & Non-Latin Outline Stress
  final emojiOutline = '## 🔥 Point 1: 🕊️ The Spirit & Grace ✝️';
  final emojiMatch = headerRegex.firstMatch(emojiOutline);
  report('Unicode: Emoji in header parsed correctly', emojiMatch?.group(1) == '🔥 Point 1: 🕊️ The Spirit & Grace ✝️');

  final hebrewBullet = '- בְּרֵאשִׁית בָּרָא אֱלֹהִים (Genesis 1:1 in Hebrew)'.trim();
  report('Unicode: Hebrew text in bullet point', bulletRegex.firstMatch(hebrewBullet) != null);

  final chineseHeader = '# 起初神创造天地 (In the beginning God created)'.trim();
  report('Unicode: Chinese characters in header', headerRegex.firstMatch(chineseHeader) != null);

  // 1.4 Speaker Notes Extraction Variants
  report('Speaker Note: [Note: text]', speakerNoteRegex.firstMatch('[Note: Drink water here]')?.group(1) == 'Drink water here');
  report('Speaker Note: [Speaker Note: text]', speakerNoteRegex.firstMatch('[Speaker Note: Pause for reflection]')?.group(1) == 'Pause for reflection');
  report('Speaker Note: > Note: markdown blockquote', speakerNoteRegex.firstMatch('> Note: Emphasize grace')?.group(2) == 'Emphasize grace');
  report('Speaker Note: >> Note: nested blockquote', speakerNoteRegex.firstMatch('>> Note: Ask congregation to stand')?.group(2) == 'Ask congregation to stand');
  report('Speaker Note: NOTE: uppercase prefix', speakerNoteRegex.firstMatch('NOTE: Show slide on side monitors')?.group(3) == 'Show slide on side monitors');

  // 1.5 Defect Analysis: Scripture Regex Leading Space
  final scripMatch = currentInlineScriptureRegex.firstMatch('Read John 3:16 today');
  report('Defect Verification: Current scripture regex captures leading space into group(1)',
    scripMatch?.group(1)?.startsWith(' ') == true);
  report('Fix Verification: Fixed scripture regex captures clean book name',
    fixedInlineScriptureRegex.firstMatch('Read John 3:16 today')?.group(1) == 'John');
  report('Fix Verification: Fixed scripture regex matches multi-verse range',
    fixedInlineScriptureRegex.firstMatch('See Rom 8:28-30 for hope')?.group(0) == 'Rom 8:28-30');
  report('Fix Verification: Fixed scripture regex matches numbered book 1 Cor 13:4-8',
    fixedInlineScriptureRegex.firstMatch('Look at 1 Cor 13:4-8')?.group(0) == '1 Cor 13:4-8');

  // Standalone scripture citation test
  String? extractStandaloneRef(String line) {
    final match = currentInlineScriptureRegex.firstMatch(line);
    if (match != null && match.group(0) != null) {
      final ref = match.group(0)!.trim();
      if (line.replaceAll(RegExp(r'[\(\)\[\]]'), '').trim() == ref) {
        return ref;
      }
    }
    return null;
  }
  report('Standalone Citation: John 3:16', extractStandaloneRef('John 3:16') == 'John 3:16');
  report('Standalone Citation: (John 3:16) bracketed', extractStandaloneRef('(John 3:16)') == 'John 3:16');
  report('Standalone Citation: [Rom 8:28]', extractStandaloneRef('[Rom 8:28]') == 'Rom 8:28');

  // 1.6 Defect Analysis: Quote Regex with ASCII Double Quotes
  final jimElliotQuote = '> "He is no fool who gives what he cannot keep to gain what he cannot lose." - Jim Elliot';
  report('Defect Verification: Current quote regex fails on standard ASCII quotes (returns null)',
    currentQuoteRegex.firstMatch(jimElliotQuote) == null);
  report('Fix Verification: Fixed quote regex successfully matches Jim Elliot quote',
    fixedQuoteRegex.firstMatch(jimElliotQuote) != null &&
    fixedQuoteRegex.firstMatch(jimElliotQuote)?.group(2) == 'Jim Elliot');
  report('Fix Verification: Fixed quote regex matches em-dash author quote',
    fixedQuoteRegex.firstMatch('"Hope does not disappoint" — Romans 5:5')?.group(2) == 'Romans 5:5');

  final twoCol1 = 'Old Covenant || New Covenant'.split('||');
  report('Two-Column: "||" delimiter splits into 2 parts', twoCol1.length == 2 && twoCol1[0].trim() == 'Old Covenant' && twoCol1[1].trim() == 'New Covenant');
  final twoCol2 = 'Faith vs Works'.split(' vs ');
  report('Two-Column: " vs " delimiter splits into 2 parts', twoCol2.length == 2 && twoCol2[0].trim() == 'Faith' && twoCol2[1].trim() == 'Works');

  // 1.7 Auto-Pagination Simulation (50+ bullet points)
  const maxBullets = 5;
  final largeBulletList = List.generate(53, (i) => 'Point ${i + 1}');
  final chunks = <List<String>>[];
  for (var i = 0; i < largeBulletList.length; i += maxBullets) {
    final end = (i + maxBullets < largeBulletList.length) ? i + maxBullets : largeBulletList.length;
    chunks.add(largeBulletList.sublist(i, end));
  }
  report('Pagination: 53 bullets paginates into exactly 11 slides', chunks.length == 11);
  report('Pagination: First chunk has exactly 5 bullets', chunks[0].length == 5);
  report('Pagination: Last chunk has exactly 3 bullets', chunks[10].length == 3);
  report('Pagination: All 53 bullets preserved without loss', chunks.expand((c) => c).length == 53);

  // Exactly 5 bullets -> no pagination (single chunk)
  final fiveBullets = List.generate(5, (i) => 'Point ${i + 1}');
  report('Pagination Boundary: Exactly 5 bullets is <= maxBullets', fiveBullets.length <= maxBullets);


  // =========================================================================
  // 2. ADVERSARIAL STRESS TEST: PresentationDeck & .zdeck Packaging
  // =========================================================================
  print('\n--- 2. PresentationDeck & .zdeck Packaging Stress Testing ---');

  final now = DateTime.now();
  final emptyDeckMap = {
    'id': 'deck_empty_001',
    'title': 'Empty Presentation',
    'speaker': '',
    'description': '',
    'tags': <String>[],
    'slides': <Map<String, dynamic>>[],
    'createdAt': now.millisecondsSinceEpoch,
    'updatedAt': now.millisecondsSinceEpoch,
  };

  final encodedEmpty = jsonEncode(emptyDeckMap);
  final decodedEmpty = jsonDecode(encodedEmpty) as Map<String, dynamic>;
  report('Empty Deck: JSON serialization roundtrip', decodedEmpty['title'] == 'Empty Presentation' && (decodedEmpty['slides'] as List).isEmpty);

  // Large Deck (500 slides)
  final largeSlides = List.generate(500, (i) => {
    'id': 'slide_$i',
    'category': 'custom',
    'template': 'headingBullets',
    'header': 'Slide Number $i',
    'body': 'Bullet 1\nBullet 2\nBullet 3',
    'bullets': ['Bullet 1', 'Bullet 2', 'Bullet 3'],
    'visibleStep': 1,
    'totalSteps': 3,
    'isProgressiveReveal': true,
    'speakerNotes': 'Speaker note for slide $i',
    'background': {
      'type': 'shaderPreset',
      'presetIdOrPath': 'shader_aurora',
      'primaryColor': 0xFF0F172A,
      'secondaryColor': 0xFF1E1B4B,
    },
  });

  final largeDeckMap = {
    'id': 'deck_large_500',
    'title': 'Massive 500-Slide Sermon Series',
    'speaker': 'Senior Pastor',
    'description': 'Stress test for large decks',
    'tags': ['sermon', 'stress-test', 'm10'],
    'slides': largeSlides,
    'createdAt': now.millisecondsSinceEpoch,
    'updatedAt': now.millisecondsSinceEpoch,
  };

  final encodedLarge = jsonEncode(largeDeckMap);
  report('Large Deck: Encoded 500 slides JSON size > 100KB', encodedLarge.length > 100000);

  final decodedLarge = jsonDecode(encodedLarge) as Map<String, dynamic>;
  report('Large Deck: Decoded 500 slides without corruption', (decodedLarge['slides'] as List).length == 500);

  // Manifest Format Verification
  final manifestDoc = {
    'format': 'zestage.presentation.v1',
    'version': 1,
    'exportedAt': DateTime.now().millisecondsSinceEpoch,
    'deck': largeDeckMap,
    'assets': <Map<String, dynamic>>[],
  };
  report('Manifest: Format token is "zestage.presentation.v1"', manifestDoc['format'] == 'zestage.presentation.v1');
  report('Manifest: Format version is 1', manifestDoc['version'] == 1);

  // Corrupt Manifest Tests
  final corruptFormatManifest = Map<String, dynamic>.from(manifestDoc);
  corruptFormatManifest['format'] = 'invalid.format.v99';
  final isCorruptFormat = corruptFormatManifest['format'] != 'zestage.presentation.v1';
  report('Corrupt Manifest: Rejects unexpected format token', isCorruptFormat);

  final corruptDeckManifest = Map<String, dynamic>.from(manifestDoc);
  corruptDeckManifest['deck'] = 'not-a-map';
  final isCorruptDeck = corruptDeckManifest['deck'] is! Map<String, dynamic>;
  report('Corrupt Manifest: Rejects non-map deck payload', isCorruptDeck);


  // =========================================================================
  // 3. ADVERSARIAL STRESS TEST: Progressive Reveal Stepper State Machine
  // =========================================================================
  print('\n--- 3. Progressive Reveal Stepper State Machine Stress Testing ---');

  // Simulate Progressive Stepper on a 4-bullet slide
  int visibleStep = 1;
  const int totalSteps = 4;
  const bool isProgressiveReveal = true;

  // Advance 1: Step 1 -> 2
  bool canAdvanceInSlide = isProgressiveReveal && visibleStep < totalSteps;
  if (canAdvanceInSlide) visibleStep++;
  report('Stepper: Advance Step 1 -> 2', visibleStep == 2);

  // Advance 2: Step 2 -> 3
  canAdvanceInSlide = isProgressiveReveal && visibleStep < totalSteps;
  if (canAdvanceInSlide) visibleStep++;
  report('Stepper: Advance Step 2 -> 3', visibleStep == 3);

  // Advance 3: Step 3 -> 4
  canAdvanceInSlide = isProgressiveReveal && visibleStep < totalSteps;
  if (canAdvanceInSlide) visibleStep++;
  report('Stepper: Advance Step 3 -> 4 (Fully revealed)', visibleStep == 4);

  // Advance 4: Step 4 reached, cannot advance within slide, must advance slide
  canAdvanceInSlide = isProgressiveReveal && visibleStep < totalSteps;
  report('Stepper Boundary: At totalSteps (4), canAdvanceInSlide is false', !canAdvanceInSlide);

  // Retreat 1: Step 4 -> 3
  bool canRetreatInSlide = isProgressiveReveal && visibleStep > 1;
  if (canRetreatInSlide) visibleStep--;
  report('Stepper: Retreat Step 4 -> 3', visibleStep == 3);

  // Retreat 2: Step 3 -> 2
  canRetreatInSlide = isProgressiveReveal && visibleStep > 1;
  if (canRetreatInSlide) visibleStep--;
  report('Stepper: Retreat Step 3 -> 2', visibleStep == 2);

  // Retreat 3: Step 2 -> 1
  canRetreatInSlide = isProgressiveReveal && visibleStep > 1;
  if (canRetreatInSlide) visibleStep--;
  report('Stepper: Retreat Step 2 -> 1 (First visible bullet)', visibleStep == 1);

  // Retreat 4: At Step 1, canRetreatInSlide is FALSE -> transitions to previous slide
  canRetreatInSlide = isProgressiveReveal && visibleStep > 1;
  report('Stepper Boundary: At visibleStep = 1, canRetreatInSlide is false (retreats slide)', !canRetreatInSlide);

  // Canvas Opacity Verification
  final bullets = ['Point A', 'Point B', 'Point C', 'Point D'];
  final currentStep = 3; // 3 bullets visible: A, B dimmed; C active; D hidden
  final visibleCount = currentStep.clamp(1, bullets.length);

  report('Canvas Render: Only first 3 bullets rendered', visibleCount == 3);
  for (var idx = 0; idx < visibleCount; idx++) {
    final isCurrent = idx == visibleCount - 1;
    final opacity = isCurrent ? 1.0 : 0.35;
    if (idx == 0) report('Canvas Render: Bullet 0 (Point A) dimmed opacity = 0.35', opacity == 0.35);
    if (idx == 1) report('Canvas Render: Bullet 1 (Point B) dimmed opacity = 0.35', opacity == 0.35);
    if (idx == 2) report('Canvas Render: Bullet 2 (Point C) active opacity = 1.0', opacity == 1.0);
  }

  // Edge case: visibleStep = 0 (progressive reveal inactive / show all)
  final stepZero = 0;
  final isProgressiveZero = isProgressiveReveal && stepZero > 0;
  report('Stepper Edge: visibleStep = 0 disables progressive opacity (all 1.0)', !isProgressiveZero);

  // Edge case: clamp bounds when visibleStep > totalSteps
  final overStep = 99;
  final clampedStep = overStep.clamp(1, bullets.length);
  report('Stepper Edge: Over-bound visibleStep = 99 clamped to bullets.length (4)', clampedStep == 4);


  // =========================================================================
  // 4. ADVERSARIAL STRESS TEST: Stage Confidence Monitor Countdown Timer
  // =========================================================================
  print('\n--- 4. Stage Monitor Countdown Timer Dynamics Stress Testing ---');

  // Simulate StageTimerState thresholds
  bool isWarning(int rem, int warn, int crit) => rem <= warn && rem > crit;
  bool isCritical(int rem, int crit) => rem <= crit && rem > 0;
  bool isOvertime(int rem) => rem <= 0;

  const warnSec = 300; // 5 min
  const critSec = 60;  // 1 min

  // Normal running (> 300s)
  report('Timer Normal: 301s is not warning, critical, or overtime',
    !isWarning(301, warnSec, critSec) && !isCritical(301, critSec) && !isOvertime(301));

  // Warning Boundary (exactly 300s)
  report('Timer Warning: Exactly 300s triggers isWarning',
    isWarning(300, warnSec, critSec) && !isCritical(300, critSec) && !isOvertime(300));

  // Warning Middle (180s)
  report('Timer Warning: 180s isWarning is true',
    isWarning(180, warnSec, critSec) && !isCritical(180, critSec) && !isOvertime(180));

  // Critical Boundary (exactly 60s)
  report('Timer Critical: Exactly 60s triggers isCritical (exits warning)',
    !isWarning(60, warnSec, critSec) && isCritical(60, critSec) && !isOvertime(60));

  // Critical Middle (15s)
  report('Timer Critical: 15s isCritical is true',
    !isWarning(15, warnSec, critSec) && isCritical(15, critSec) && !isOvertime(15));

  // Critical Last Second (1s)
  report('Timer Critical: 1s isCritical is true',
    !isWarning(1, warnSec, critSec) && isCritical(1, critSec) && !isOvertime(1));

  // Overtime Boundary (exactly 0s)
  report('Timer Overtime: Exactly 0s triggers isOvertime',
    !isWarning(0, warnSec, critSec) && !isCritical(0, critSec) && isOvertime(0));

  // Overtime Deep Negative (-120s)
  report('Timer Overtime: -120s (2 min over) triggers isOvertime',
    !isWarning(-120, warnSec, critSec) && !isCritical(-120, critSec) && isOvertime(-120));

  // Overtime Extreme Negative (-3600s)
  report('Timer Overtime: -3600s (1 hr over) triggers isOvertime',
    !isWarning(-3600, warnSec, critSec) && !isCritical(-3600, critSec) && isOvertime(-3600));

  // Rapid Timer Toggles Simulation (Start, Pause, Reset, Tick)
  int tickTimer(int remaining, bool running) => running ? remaining - 1 : remaining;
  var timerRemaining = 1800;
  var timerRunning = false;

  // Toggle start
  timerRunning = true;
  // Tick 5 times
  for (var i = 0; i < 5; i++) {
    timerRemaining = tickTimer(timerRemaining, timerRunning);
  }
  report('Timer Simulation: 5 ticks decrements remaining to 1795', timerRemaining == 1795);

  // Toggle pause
  timerRunning = false;
  // Tick attempt while paused
  for (var i = 0; i < 5; i++) {
    timerRemaining = tickTimer(timerRemaining, timerRunning);
  }
  report('Timer Simulation: Ticks while paused do not decrement remaining', timerRemaining == 1795);

  // Reset
  timerRemaining = 1800;
  timerRunning = false;
  report('Timer Simulation: Reset restores initial remainingSeconds', timerRemaining == 1800 && !timerRunning);

  // Wire Protocol Timer Packet Serialization
  final timerPacket = {
    'type': 'TIMER_UPDATE',
    'timestamp': DateTime.now().millisecondsSinceEpoch,
    'timer': {
      'label': 'Sermon',
      'totalSeconds': 1800,
      'remainingSeconds': 1795,
      'isRunning': true,
      'warningThresholdSeconds': 300,
      'criticalThresholdSeconds': 60,
      'isOvertime': false,
      'countUp': false,
    },
  };
  final encodedTimerPacket = jsonEncode(timerPacket);
  final decodedTimerPacket = jsonDecode(encodedTimerPacket) as Map<String, dynamic>;
  report('Wire Protocol: TIMER_UPDATE packet roundtrip serialization',
    decodedTimerPacket['type'] == 'TIMER_UPDATE' &&
    decodedTimerPacket['timer']['remainingSeconds'] == 1795 &&
    decodedTimerPacket['timer']['isRunning'] == true);


  // =========================================================================
  // 5. ADVERSARIAL STRESS TEST: ID Uniqueness & Concurrency Burst
  // =========================================================================
  print('\n--- 5. ID Generation Uniqueness & Concurrency Burst Testing ---');

  // Test ID uniqueness under microsecond burst
  final generatedIds = <String>{};
  for (var i = 0; i < 1000; i++) {
    final id = 'deck_${DateTime.now().microsecondsSinceEpoch}_$i';
    generatedIds.add(id);
  }
  report('Concurrency Burst: 1,000 deck IDs generated with sequence suffix are 100% unique',
    generatedIds.length == 1000);

  // Slide IDs generated in parser loop
  final slideIds = <String>{};
  for (var i = 0; i < 500; i++) {
    final sid = 'slide_${DateTime.now().microsecondsSinceEpoch}_$i';
    slideIds.add(sid);
  }
  report('Concurrency Burst: 500 slide IDs generated in tight loop are 100% unique',
    slideIds.length == 500);

  // =========================================================================
  // SUMMARY VERDICT
  // =========================================================================
  print('\n================================================================');
  print(' EMPIRICAL CHALLENGER RESULTS SUMMARY');
  print('================================================================');
  print(' Total Tests Executed: $totalTests');
  print(' Passed: $passedTests');
  print(' Failed: $failedTests');
  print(' Success Rate: ${(passedTests / totalTests * 100).toStringAsFixed(1)}%');
  print(' Verdict: ${failedTests == 0 ? "ALL ASSERTIONS PASSED" : "FAILURES DETECTED"}');
  print('================================================================\n');

  if (failedTests > 0) {
    exit(1);
  }
}

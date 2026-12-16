import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/markdown_text_output.dart';
import 'package:zestage/domain/models/output_layout_config.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/verse_annotation.dart';
import 'package:zestage/settings/services/settings_controller.dart';

const _bible = ProjectionSlide(
  id: 'reading',
  category: SlideCategory.bible,
  template: SlideTemplate.twoColumn,
  header: 'Jean 3:16 <FR>',
  subHeader: 'John 3:16',
  body: 'Dieu a aimé\n& donné\u0000',
  secondaryBody: 'God loved',
  footer: 'LSG',
  speakerNotes: 'Private booth notes',
);

const _song = ProjectionSlide(
  id: 'song',
  category: SlideCategory.song,
  header: 'Hymn',
  body: '[G]Amazing grace\n[C]How sweet',
  footer: '',
  showChords: true,
);

const _empty =
    '<type>lyrics</type>\n<header></header>\n<body></body>\n<footer></footer>\n';
const _lyrics =
    '<type>lyrics</type>\n'
    '<header>Hymn</header>\n<body>Amazing grace\nHow sweet</body>\n'
    '<footer></footer>\n';

void main() {
  test('serves the opt-in Markdown feed independently of the file', () async {
    final hub = BroadcastHub(
      initialSlide: const ProjectionSlide(
        id: 'intro',
        category: SlideCategory.announcement,
        header: 'Intro',
        body: '',
        footer: '',
      ),
    );
    final client = HttpClient();
    addTearDown(() async {
      client.close(force: true);
      await hub.stopServer();
      hub.dispose();
    });
    expect(await hub.startServer(port: 0), isTrue);
    final url = Uri.parse('http://127.0.0.1:${hub.serverPort}/overlay.md');

    Future<(int, String)> readFeed() async {
      final response = await (await client.getUrl(url)).close();
      expect(
        response.headers.value(HttpHeaders.cacheControlHeader),
        'no-store',
      );
      if (response.statusCode == HttpStatus.ok) {
        expect(response.headers.contentType?.mimeType, 'text/markdown');
        expect(response.headers.contentType?.charset, 'utf-8');
      }
      return (
        response.statusCode,
        await response.transform(utf8.decoder).join(),
      );
    }

    expect(await readFeed(), (503, ''));
    hub.configureMarkdownHttp(true);
    expect(await readFeed(), (204, ''));
    expect(hub.markdownOutput.isEnabled, isFalse);

    const cue = ProjectionSlide(
      id: 'live',
      header: 'John 1:1',
      body: 'Word & light',
      footer: '',
      category: SlideCategory.bible,
    );
    hub.projectSlide(cue);
    final (status, snapshot) = await readFeed();
    expect(status, 200);
    expect(snapshot, contains('<body>Word &amp; light</body>'));
    hub.replaceLiveAnnotations([
      VerseAnnotation(
        id: 'http-bold',
        startOffset: 0,
        endOffset: 4,
        types: {EmphasisType.bold},
        createdAt: DateTime(2026),
      ),
    ]);
    final decorated = await readFeed();
    expect(decorated.$2, contains('<span weight="bold">Word</span>'));
    hub.setDisplayState(ScreenDisplayState.frozen);
    hub.projectSlide(cue.copyWith(body: 'Next verse'));
    expect(await readFeed(), decorated);
    hub.setDisplayState(ScreenDisplayState.textCleared);
    expect((await readFeed()).$2, contains('<body></body>'));

    hub.configureMarkdownHttp(false);
    expect(await readFeed(), (503, ''));
    hub.configureMarkdownHttp(true);
    expect((await readFeed()).$2, contains('<body></body>'));
  });

  late Directory temp;
  late File target;
  late BroadcastHub hub;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('zestage-markdown-test-');
    target = File(p.join(temp.path, 'overlay.md'));
    hub = BroadcastHub(initialSlide: _bible);
  });

  tearDown(() async {
    await hub.markdownOutput.settled;
    hub.dispose();
    await temp.delete(recursive: true);
  });

  Future<String> readSnapshot() async {
    await hub.markdownOutput.settled;
    return target.readAsString();
  }

  test(
    'exports live text only and leaves the file and timestamp on Deck',
    () async {
      hub.configureMarkdownOutput(target.path);
      expect(
        await readSnapshot(),
        '<type>bible</type>\n'
        '<header>Jean 3:16 &lt;FR&gt;\nJohn 3:16</header>\n'
        '<body>Dieu a aimé\n&amp; donné\uFFFD\nGod loved</body>\n'
        '<footer>LSG</footer>\n',
      );
      hub.projectSlide(_song);
      expect(await readSnapshot(), _lyrics);
      final timestamp = DateTime.utc(2020, 1, 1);
      await target.setLastModified(timestamp);

      hub.setNextSlide(_bible);
      hub.broadcastStageAlert('Private stage alert');
      hub.toggleShowChords();
      hub.updateLiveSlide(_song.copyWith(speakerNotes: 'Private'));
      hub.projectSlide(_bible, fromDeck: true);
      hub.setDisplayState(ScreenDisplayState.textCleared);
      expect(await readSnapshot(), _lyrics);
      expect((await target.lastModified()).toUtc(), timestamp);
    },
  );

  test(
    'panic precedence and Freeze use the effective Broadcast overlay',
    () async {
      hub.projectSlide(_song);
      hub.configureMarkdownOutput(target.path);
      expect(await readSnapshot(), _lyrics);
      hub.setDisplayState(ScreenDisplayState.frozen);
      hub.projectSlide(_bible, fromDeck: true);
      hub.setBroadcastLayout(
        const OutputLayoutConfig(
          titleSpec: ElementBoxSpec(visible: false),
          footerSpec: ElementBoxSpec(visible: false),
        ),
      );
      expect(await readSnapshot(), _lyrics);
      for (final mode in [
        ScreenDisplayState.textCleared,
        ScreenDisplayState.blackScreen,
        ScreenDisplayState.logoScreen,
      ]) {
        hub.setDisplayState(mode);
        expect(await readSnapshot(), _empty);
        hub.setDisplayState(mode);
        expect(await readSnapshot(), _lyrics);
      }
      hub.setDisplayState(ScreenDisplayState.frozen);
      expect(await readSnapshot(), _lyrics);
      hub.projectSlide(_bible);
      expect(
        await readSnapshot(),
        '<type>bible</type>\n<header></header>\n'
        '<body>Dieu a aimé\n&amp; donné\uFFFD\nGod loved</body>\n'
        '<footer></footer>\n',
      );
      hub.configureMarkdownOutput(null);
      hub.projectSlide(_song);
      expect(await readSnapshot(), contains('Dieu a aimé'));
    },
  );

  test(
    'failed destination leaves previous export readable and can retry',
    () async {
      hub.configureMarkdownOutput(target.path);
      hub.projectSlide(_song);
      expect(await readSnapshot(), _lyrics);
      final folder = Directory(p.join(temp.path, 'unavailable'));
      final otherTarget = File(p.join(folder.path, 'overlay.md'));
      hub.configureMarkdownOutput(otherTarget.path);
      await hub.markdownOutput.settled;
      expect(hub.markdownOutput.status, MarkdownWriteStatus.failed);
      expect(await target.readAsString(), _lyrics);
      await folder.create();
      hub.markdownOutput.retry();
      await hub.markdownOutput.settled;
      expect(hub.markdownOutput.status, MarkdownWriteStatus.written);
      expect(await otherTarget.readAsString(), _lyrics);
    },
  );

  test('locked Windows file keeps the previous snapshot until retry', () async {
    hub.projectSlide(_song);
    hub.configureMarkdownOutput(target.path);
    expect(await readSnapshot(), _lyrics);
    final reader = await target.open();
    try {
      hub.projectSlide(_bible);
      await hub.markdownOutput.settled;
      expect(hub.markdownOutput.status, MarkdownWriteStatus.failed);
      expect(await target.readAsString(), _lyrics);
    } finally {
      await reader.close();
    }
    hub.markdownOutput.retry();
    expect(await readSnapshot(), contains('Dieu a aimé'));
  }, skip: !Platform.isWindows);

  test('polling reader sees complete snapshots during live updates', () async {
    final slides = [
      for (var i = 0; i < 12; i++) _song.copyWith(body: 'É$i ' * 20000),
    ];
    final snapshots = slides
        .map(
          (slide) => markdownOverlay(
            slide,
            OutputLayoutConfig.standard,
            ScreenDisplayState.displayed,
            fromDeck: false,
          ),
        )
        .toSet();
    hub.projectSlide(slides.first);
    hub.configureMarkdownOutput(target.path);
    expect(snapshots, contains(await readSnapshot()));

    var done = false;
    var reads = 0;
    final reader = () async {
      while (!done) {
        try {
          final value = await target.readAsString();
          expect(snapshots.contains(value), isTrue, reason: 'Incomplete read');
          reads++;
        } on FileSystemException catch (error) {
          // A Windows reader can race with the replacement itself.
          if (!Platform.isWindows || error.osError?.errorCode != 32) rethrow;
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }();
    try {
      for (var i = 1; i < slides.length; i++) {
        hub.projectSlide(slides[i]);
        if (i.isEven) await hub.markdownOutput.settled;
      }
      expect(
        await readSnapshot() == snapshots.last,
        isTrue,
        reason: 'The final live cue should be exported',
      );
      expect(hub.markdownOutput.status, MarkdownWriteStatus.written);
    } finally {
      done = true;
      await reader;
    }
    expect(reads, greaterThan(1));
  });

  test(
    'writes decorations on live annotation changes and respects Freeze',
    () async {
      hub.projectSlide(_song.copyWith(body: '[G]Amazing & <grace>'));
      hub.configureMarkdownOutput(target.path);
      expect(
        await readSnapshot(),
        contains('<body>Amazing &amp; &lt;grace&gt;</body>'),
      );

      hub.addOrUpdateAnnotation(
        VerseAnnotation(
          id: 'format',
          startOffset: 0,
          endOffset: 9,
          types: {
            EmphasisType.markerHighlight,
            EmphasisType.textColor,
            EmphasisType.bold,
            EmphasisType.italic,
            EmphasisType.underline,
            EmphasisType.strikethrough,
          },
          customHighlightColorArgb: 0x80ffcc00,
          customTextColorArgb: 0xff123456,
          createdAt: DateTime(2026),
        ),
      );
      expect(
        await readSnapshot(),
        contains(
          '<span background="#ffcc0080" foreground="#123456" weight="bold" '
          'style="italic" underline="single" strikethrough="true">Amazing &amp;</span>',
        ),
      );

      hub.toggleSpotlightOnActiveAnnotations();
      final frozenSnapshot = await readSnapshot();
      expect(
        frozenSnapshot,
        contains('<span alpha="35%"> &lt;grace&gt;</span>'),
      );
      hub.setDisplayState(ScreenDisplayState.frozen);
      hub.clearAnnotations();
      expect(await readSnapshot(), frozenSnapshot);
      hub.setDisplayState(ScreenDisplayState.displayed);
      expect(
        await readSnapshot(),
        contains('<body>Amazing &amp; &lt;grace&gt;</body>'),
      );
    },
  );

  test('settings default off and reload path and enabled state', () async {
    final settings = SettingsController();
    await settings.initialize(customDirectory: temp);
    expect(settings.settings.markdownOutputEnabled, isFalse);
    await settings.setMarkdownOutput(enabled: true);
    expect(settings.settings.markdownOutputEnabled, isFalse);
    expect(settings.settings.markdownHttpEnabled, isFalse);
    await settings.updateSettings(
      settings.settings.copyWith(markdownHttpEnabled: true),
    );
    expect(settings.settings.markdownOutputEnabled, isFalse);
    await settings.setMarkdownOutput(path: target.path, enabled: true);
    final restarted = SettingsController();
    await restarted.initialize(customDirectory: temp);
    expect(restarted.settings.markdownOutputPath, target.path);
    expect(restarted.settings.markdownOutputEnabled, isTrue);
    expect(restarted.settings.markdownHttpEnabled, isTrue);
    settings.dispose();
    restarted.dispose();
  });
}

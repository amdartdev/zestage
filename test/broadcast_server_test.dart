import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:zestage/broadcast/broadcast_hub.dart';
import 'package:zestage/broadcast/server/local_broadcast_server.dart';
import 'package:zestage/domain/models/projection_slide.dart';
import 'package:zestage/domain/models/verse_annotation.dart';

void main() {
  group('LocalBroadcastServer Integration Tests', () {
    late LocalBroadcastServer server;

    setUp(() async {
      server = LocalBroadcastServer();
    });

    tearDown(() async {
      await server.stop();
    });

    test('starts server and responds to HTTP endpoints', () async {
      final started = await server.start(
        port: 0,
        address: InternetAddress.loopbackIPv4,
      );
      expect(started, isTrue);
      expect(server.isRunning, isTrue);
      final port = server.port;
      expect(port, greaterThan(0));

      final client = HttpClient();

      // 1. Landing page (/)
      final reqRoot = await client.getUrl(Uri.parse('http://127.0.0.1:$port/'));
      final resRoot = await reqRoot.close();
      expect(resRoot.statusCode, equals(HttpStatus.ok));
      final bodyRoot = await utf8.decodeStream(resRoot);
      expect(bodyRoot, contains('Zestage Broadcast Server'));

      // 2. OBS Overlay (/overlay)
      final reqOverlay = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/overlay'),
      );
      final resOverlay = await reqOverlay.close();
      expect(resOverlay.statusCode, equals(HttpStatus.ok));
      final bodyOverlay = await utf8.decodeStream(resOverlay);
      expect(bodyOverlay, contains('Zestage OBS Lower-Third Overlay'));
      expect(bodyOverlay, contains('--plate-image'));
      expect(bodyOverlay, contains('--plate-opacity'));
      expect(bodyOverlay, contains('plateBorderColor'));
      expect(bodyOverlay, contains('plateImagePath'));
      expect(bodyOverlay, contains("packet.screenState === 'FROZEN'"));
      expect(bodyOverlay, contains('fitElementToBox'));
      expect(bodyOverlay, contains('updatePlateBounds'));
      expect(bodyOverlay, contains('stripChords'));
      expect(bodyOverlay, contains('accentBar'));
      expect(bodyOverlay, contains('plateShaderCanvas'));
      expect(bodyOverlay, contains('/media/shader/'));
      expect(bodyOverlay, isNot(contains("currentSlide.header || 'ZESTAGE'")));

      // 2b. Procedural GLSL shader endpoint (/media/shader/<preset>)
      final reqShader = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/media/shader/aurora'),
      );
      final resShader = await reqShader.close();
      expect(resShader.statusCode, equals(HttpStatus.ok));
      final bodyShader = await utf8.decodeStream(resShader);
      expect(bodyShader, contains('precision highp float;'));
      expect(bodyShader, contains('gl_FragColor'));
      expect(bodyShader, isNot(contains('#include')));

      final reqBadShader = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/media/shader/does_not_exist'),
      );
      final resBadShader = await reqBadShader.close();
      expect(resBadShader.statusCode, equals(HttpStatus.notFound));

      // 3. Stage Display (/stage)
      final reqStage = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/stage'),
      );
      final resStage = await reqStage.close();
      expect(resStage.statusCode, equals(HttpStatus.ok));
      final bodyStage = await utf8.decodeStream(resStage);
      expect(
        bodyStage,
        contains('<title>Zestage Stage Confidence Display</title>'),
      );

      // 4. Status API (/api/status)
      final reqStatus = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/api/status'),
      );
      final resStatus = await reqStatus.close();
      expect(resStatus.statusCode, equals(HttpStatus.ok));
      final bodyStatus = await utf8.decodeStream(resStatus);
      final jsonStatus = jsonDecode(bodyStatus) as Map<String, dynamic>;
      expect(jsonStatus['status'], equals('online'));
      expect(jsonStatus['port'], equals(port));

      client.close();
    });

    test('serves managed plate images safely over HTTP', () async {
      final tempDir = Directory.systemTemp.createTempSync('plate_http_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final imageBytes = <int>[137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3];
      final imageFile = File(
        '${tempDir.path}${Platform.pathSeparator}lower_third.png',
      );
      imageFile.writeAsBytesSync(imageBytes);
      File(
        '${tempDir.path}${Platform.pathSeparator}notes.txt',
      ).writeAsStringSync('not an image');
      final nestedDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}nested',
      )..createSync();
      File(
        '${nestedDir.path}${Platform.pathSeparator}secret.png',
      ).writeAsBytesSync(imageBytes);

      final mediaServer = LocalBroadcastServer(
        mediaDirectoryProvider: () async => tempDir,
      );
      addTearDown(mediaServer.stop);
      final started = await mediaServer.start(
        port: 0,
        address: InternetAddress.loopbackIPv4,
      );
      expect(started, isTrue);
      final port = mediaServer.port;
      final client = HttpClient();

      Future<HttpClientResponse> get(String path) async {
        final req = await client.getUrl(Uri.parse('http://127.0.0.1:$port$path'));
        return req.close();
      }

      final ok = await get('/media/plate/lower_third.png');
      expect(ok.statusCode, equals(HttpStatus.ok));
      expect(ok.headers.contentType?.mimeType, equals('image/png'));
      final body = await ok.fold<List<int>>(
        <int>[],
        (bytes, chunk) => bytes..addAll(chunk),
      );
      expect(body, equals(imageBytes));

      expect(
        (await get('/media/plate/missing.png')).statusCode,
        equals(HttpStatus.notFound),
      );
      expect(
        (await get('/media/plate/notes.txt')).statusCode,
        equals(HttpStatus.notFound),
      );
      expect(
        (await get('/media/plate/nested/secret.png')).statusCode,
        equals(HttpStatus.notFound),
      );
      expect(
        (await get('/media/plate/..%5Csecret.png')).statusCode,
        equals(HttpStatus.notFound),
      );
      expect(
        (await get('/media/plate/..%2Fsecret.png')).statusCode,
        equals(HttpStatus.notFound),
      );

      client.close();
    });

    test(
      'streams real-time slide updates and annotation deltas over WebSocket',
      () async {
        const initialSlide = ProjectionSlide(
          id: 'initial_slide',
          category: SlideCategory.bible,
          header: 'Genesis 1:1',
          body: 'In the beginning God created the heaven and the earth.',
          footer: 'King James Version',
          speakerNotes: 'Stage only notes',
        );

        await server.start(port: 0, address: InternetAddress.loopbackIPv4);
        final port = server.port;

        // Seed initial slide
        server.broadcastSlide(initialSlide, ScreenDisplayState.displayed);

        // Connect WebSocket client
        final channel = WebSocketChannel.connect(
          Uri.parse('ws://127.0.0.1:$port/ws/live'),
        );
        await channel.ready;

        // Collect received messages
        final messages = <String>[];
        final subscription = channel.stream.listen((data) {
          messages.add(data as String);
        });

        // Allow WS handshake and initial message delivery
        await Future<void>.delayed(const Duration(milliseconds: 150));

        expect(messages.isNotEmpty, isTrue);
        final firstPacket = jsonDecode(messages.first) as Map<String, dynamic>;
        expect(firstPacket['type'], equals('SLIDE_UPDATE'));
        expect(firstPacket['slide']['id'], equals('initial_slide'));
        expect(firstPacket['slide']['speakerNotes'], isEmpty);
        final stage = WebSocketChannel.connect(
          Uri.parse('ws://127.0.0.1:$port/ws/stage'),
        );
        await stage.ready;
        final stagePackets = <Map<String, dynamic>>[];
        final stageSubscription = stage.stream.listen((data) {
          stagePackets.add(jsonDecode(data as String) as Map<String, dynamic>);
        });
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(stagePackets.first['slide']['speakerNotes'], 'Stage only notes');

        // Broadcast a second slide
        const secondSlide = ProjectionSlide(
          id: 'second_slide',
          category: SlideCategory.song,
          header: 'Amazing Grace',
          body: 'Amazing grace! How sweet the sound',
          footer: 'John Newton',
        );
        server.broadcastSlide(secondSlide, ScreenDisplayState.displayed);

        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(messages.length, greaterThanOrEqualTo(2));
        final secondPacket = jsonDecode(messages[1]) as Map<String, dynamic>;
        expect(secondPacket['type'], equals('SLIDE_UPDATE'));
        expect(secondPacket['slide']['id'], equals('second_slide'));

        // Broadcast an annotation delta
        final annotations = [
          VerseAnnotation(
            id: 'ann_delta_1',
            startOffset: 0,
            endOffset: 13,
            types: const {EmphasisType.markerHighlight},
            createdAt: DateTime.now(),
          ),
        ];
        server.broadcastAnnotationDelta(
          annotations,
          ScreenDisplayState.displayed,
        );

        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(messages.length, greaterThanOrEqualTo(3));
        final deltaPacket = jsonDecode(messages[2]) as Map<String, dynamic>;
        expect(deltaPacket['type'], equals('ANNOTATION_DELTA'));
        expect(deltaPacket['annotations'].length, equals(1));

        // Broadcast stage alert
        server.broadcastAlert('Test Booth Alert', ScreenDisplayState.displayed);
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(
          messages.map((message) => jsonDecode(message)['type']),
          isNot(contains('ALERT')),
        );
        final alertPacket = stagePackets.last;
        expect(alertPacket['type'], equals('ALERT'));
        expect(alertPacket['alert'], equals('Test Booth Alert'));

        await stageSubscription.cancel();
        await stage.sink.close();
        await subscription.cancel();
        await channel.sink.close();
      },
    );

    test(
      'BroadcastHub manages server lifecycle and auto-broadcasts changes',
      () async {
        const slide = ProjectionSlide(
          id: 'hub_test_slide',
          category: SlideCategory.bible,
          header: 'Psalm 23:1',
          body: 'The LORD is my shepherd; I shall not want.',
          footer: 'King James Version',
        );

        final hub = BroadcastHub(initialSlide: slide, server: server);
        expect(hub.isServerRunning, isFalse);

        final started = await hub.startServer(port: 0);
        expect(started, isTrue);
        expect(hub.isServerRunning, isTrue);

        // Verify hub last packet was synced
        expect(server.lastPacket?.slide?.id, equals('hub_test_slide'));

        // Project new slide via hub
        const newSlide = ProjectionSlide(
          id: 'hub_psalm_23_2',
          category: SlideCategory.bible,
          header: 'Psalm 23:2',
          body: 'He maketh me to lie down in green pastures.',
          footer: 'King James Version',
        );
        hub.projectSlide(newSlide);
        expect(server.lastPacket?.slide?.id, equals('hub_psalm_23_2'));

        // Add annotation via hub -> triggers delta
        hub.addOrUpdateAnnotation(
          VerseAnnotation(
            id: 'hub_ann',
            startOffset: 0,
            endOffset: 5,
            types: const {EmphasisType.bold},
            createdAt: DateTime.now(),
          ),
        );
        expect(hub.liveSlide.annotations.isNotEmpty, isTrue);

        await hub.stopServer();
        expect(hub.isServerRunning, isFalse);
      },
    );
  });
}

import 'dart:async';
import 'dart:io';

import 'package:scripture_listener/scripture_listener.dart';

/// Quick CLI harness to verify live mic / WASAPI loopback capture with zero
/// dropped frames, persistent local `whisper-server` transcription with
/// Bible-primed prompting, and full-Bible exact/indirect scripture matching.
///
/// Examples:
///   dart run bin/live_demo.dart --list-devices
///   dart run bin/live_demo.dart --loopback
///   dart run bin/live_demo.dart --loopback --whisper .whisper\Release\whisper-server.exe --model .models\ggml-base.en.bin
///   dart run bin/live_demo.dart --loopback --bible "C:\path\to\nkjv.json" --whisper .whisper\Release\whisper-server.exe --model .models\ggml-base.en.bin
Future<void> main(List<String> args) async {
  final listOnly = args.contains('--list-devices');
  final loopback = args.contains('--loopback');
  String? argValue(String flag) {
    final idx = args.indexOf(flag);
    return (idx >= 0 && idx + 1 < args.length) ? args[idx + 1] : null;
  }

  final deviceName = argValue('--device');
  final whisperPath = argValue('--whisper');
  final modelPath = argValue('--model');
  final biblePath = argValue('--bible');

  final dllPath = Platform.isWindows
      ? 'native/target/release/scripture_listener_native.dll'
      : Platform.isMacOS
      ? 'native/target/release/libscripture_listener_native.dylib'
      : 'native/target/release/libscripture_listener_native.so';

  final bridge = NativeAudioPipelineBridge.open(
    libraryPath: File(dllPath).absolute.path,
  );

  try {
    final devices = bridge.listDevices(includeLoopback: true);
    print('Detected ${devices.length} audio device(s):');
    for (final dev in devices) {
      print('  - $dev');
    }
    if (listOnly) return;

    // Load full Zestage Bible corpus (explicit --bible or auto-discovered from Zestage's bibles folder)
    final corpus = _loadBibleCorpus(biblePath);
    final indexSw = Stopwatch()..start();
    final engine = ScriptureListenerEngine(corpus.verses);
    indexSw.stop();
    print(
      'Indexed ${engine.indexedVerseCount} verses from ${corpus.translationName} '
      '(${corpus.sourcePath}) in ${indexSw.elapsedMilliseconds}ms.',
    );

    final serverTranscriber = (whisperPath != null && modelPath != null)
        ? WhisperServerTranscriber(
            executablePath: whisperPath,
            modelPath: modelPath,
          )
        : null;
    if (serverTranscriber != null) {
      stdout.write(
        'Loading Whisper model into RAM (audio_ctx=${serverTranscriber.audioCtx}, best_of=1)... ',
      );
      await serverTranscriber.start();
      print('ready (port ${serverTranscriber.activePort}).');
      if (args.contains('--selftest')) {
        stdout.write('Running 4.0s hardware RTF self-test... ');
        final selfTest = await runWhisperSelfTest(serverTranscriber);
        print(selfTest);
      }
    }

    final started = bridge.startCapture(
      deviceName: deviceName,
      loopback: loopback,
    );
    if (!started) {
      stderr.writeln('Failed to start audio capture.');
      exitCode = 1;
      return;
    }

    print(
      '\nListening (${loopback ? "WASAPI loopback" : "microphone"})... Press Ctrl+C to stop.',
    );

    var ticks = 0;
    var transcribing = false;
    final timer = Timer.periodic(const Duration(milliseconds: 150), (_) async {
      ticks++;
      if (transcribing) return;
      final segment = bridge.pollSegment();
      final stats = bridge.stats();
      if (ticks % 13 == 0 && segment == null) {
        print(
          '[LEVEL] pushed=${stats.totalSamplesPushed} dropped=${stats.droppedSamples} '
          'rms=${stats.lastRms.toStringAsFixed(4)} segments=${stats.segmentsEmitted}',
        );
      }
      if (segment == null) return;
      final seconds = (segment.length / 16000.0).toStringAsFixed(2);
      print(
        '[UTTERANCE] ${seconds}s (${segment.length} samples) | pushed=${stats.totalSamplesPushed} dropped=${stats.droppedSamples}',
      );

      if (serverTranscriber != null) {
        transcribing = true;
        try {
          final sw = Stopwatch()..start();
          final text = await serverTranscriber.transcribe(segment);
          sw.stop();
          if (text.isNotEmpty) {
            print('  Transcript (${sw.elapsedMilliseconds}ms): "$text"');
            final matchSw = Stopwatch()..start();
            final suggestions = engine.processTranscript(text);
            matchSw.stop();
            for (final s in suggestions) {
              final preview = s.previewText == null
                  ? ''
                  : ' — "${_truncate(s.previewText!, 96)}"';
              print('  -> Match (${matchSw.elapsedMilliseconds}ms): $s$preview');
            }
          }
        } finally {
          transcribing = false;
        }
      }
    });

    await ProcessSignal.sigint.watch().first;
    timer.cancel();
    await serverTranscriber?.dispose();
  } finally {
    bridge.dispose();
  }
}

LoadedBibleCorpus _loadBibleCorpus(String? explicitPath) {
  if (explicitPath != null && explicitPath.isNotEmpty) {
    return BibleCorpusLoader.loadFromFile(explicitPath);
  }
  final discovered = BibleCorpusLoader.discoverInstalledBibleFiles();
  if (discovered.isNotEmpty) {
    return BibleCorpusLoader.loadFromFile(discovered.first.path);
  }
  return const LoadedBibleCorpus(
    translationId: 'sample',
    translationName: 'Built-in Fallback Sample (no Zestage Bible found)',
    sourcePath: '<embedded>',
    verses: [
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
        book: 'Romans',
        chapter: 8,
        verse: 28,
        text:
            'And we know that all things work together for good to them that love God, to them who are the called according to his purpose.',
      ),
    ],
  );
}

String _truncate(String s, int maxLen) =>
    s.length <= maxLen ? s : '${s.substring(0, maxLen - 1)}…';

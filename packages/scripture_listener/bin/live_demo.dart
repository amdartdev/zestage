import 'dart:async';
import 'dart:io';

import 'package:scripture_listener/scripture_listener.dart';

/// Quick CLI harness to verify live mic / WASAPI loopback capture with zero
/// dropped frames across all configurable ASR modes:
///   - `--mode auto`       Deepgram Nova-3 cloud primary + local Sherpa failover
///   - `--mode deepgram`   Deepgram Nova-3 cloud only (`--deepgram-key` or `DEEPGRAM_API_KEY`)
///   - `--mode parakeet`   100% offline NVIDIA Parakeet-TDT-0.6B-v2 INT8 (CPU)
///   - `--mode zipformer`  100% offline Streaming Zipformer EN INT8 (~50ms partials)
///   - `--mode whisper`    100% offline local `whisper-server.exe`
///
/// Examples:
///   dart run bin/live_demo.dart --list-devices
///   dart run bin/live_demo.dart --loopback --mode parakeet
///   dart run bin/live_demo.dart --loopback --mode zipformer
///   dart run bin/live_demo.dart --loopback --mode auto --deepgram-key YOUR_KEY
Future<void> main(List<String> args) async {
  final listOnly = args.contains('--list-devices');
  final loopback = args.contains('--loopback');
  String? argValue(String flag) {
    final idx = args.indexOf(flag);
    return (idx >= 0 && idx + 1 < args.length) ? args[idx + 1] : null;
  }

  final deviceName = argValue('--device');
  final modeArg = argValue('--mode');
  final parakeetDir = argValue('--parakeet') ??
      '.models/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8';
  final zipformerDir = argValue('--sherpa') ??
      argValue('--zipformer') ??
      '.models/sherpa-onnx-streaming-zipformer-en-2023-06-26';
  final deepgramKey =
      argValue('--deepgram-key') ?? Platform.environment['DEEPGRAM_API_KEY'];
  final whisperPath = argValue('--whisper');
  final modelPath = argValue('--model');
  final biblePath = argValue('--bible');

  // Resolve requested ASR mode (keeps backward-compatible --sherpa / --whisper flags)
  final AsrEngineMode mode;
  if (modeArg != null) {
    mode = AsrEngineMode.fromId(modeArg);
  } else if (args.contains('--sherpa')) {
    mode = AsrEngineMode.localStreamingZipformer;
  } else if (whisperPath != null && modelPath != null) {
    mode = AsrEngineMode.localWhisper;
  } else if (deepgramKey != null && deepgramKey.isNotEmpty) {
    mode = AsrEngineMode.autoHybrid;
  } else if (Directory(parakeetDir).existsSync()) {
    mode = AsrEngineMode.localParakeet;
  } else {
    mode = AsrEngineMode.localStreamingZipformer;
  }

  final config = AsrEngineConfig(
    mode: mode,
    deepgramApiKey: deepgramKey,
    parakeetModelDir: parakeetDir,
    zipformerModelDir: zipformerDir,
    whisperExecutablePath: whisperPath,
    whisperModelPath: modelPath,
  );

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

    final corpus = _loadBibleCorpus(biblePath);
    final indexSw = Stopwatch()..start();
    final engine = ScriptureListenerEngine(corpus.verses);
    indexSw.stop();
    print(
      'Indexed ${engine.indexedVerseCount} verses from ${corpus.translationName} '
      '(${corpus.sourcePath}) in ${indexSw.elapsedMilliseconds}ms.',
    );

    HybridAsrSwitchboard? hybridSwitchboard;
    ParakeetOfflineTranscriber? parakeetTranscriber;
    WhisperServerTranscriber? whisperTranscriber;

    switch (config.mode) {
      case AsrEngineMode.autoHybrid:
      case AsrEngineMode.deepgramCloud:
      case AsrEngineMode.localStreamingZipformer:
        stdout.write('Starting ASR (${config.mode.id})... ');
        final sw = Stopwatch()..start();
        hybridSwitchboard = await HybridAsrSwitchboard.start(config);
        sw.stop();
        print('ready in ${sw.elapsedMilliseconds}ms (state=${hybridSwitchboard.state.name}).');
        hybridSwitchboard.statusLog.listen((msg) => print('[ASR] $msg'));
        break;

      case AsrEngineMode.localParakeet:
        stdout.write('Loading Parakeet-TDT-0.6B-v2 INT8 from ${config.parakeetModelDir}... ');
        final sw = Stopwatch()..start();
        parakeetTranscriber = ParakeetOfflineTranscriber.open(
          modelDir: config.parakeetModelDir!,
          numThreads: config.numThreads,
        );
        sw.stop();
        print('ready in ${sw.elapsedMilliseconds}ms.');
        if (args.contains('--selftest')) {
          stdout.write('Running 4.0s CPU RTF self-test... ');
          print(await runWhisperSelfTest(parakeetTranscriber));
        }
        break;

      case AsrEngineMode.localWhisper:
        if (config.whisperExecutablePath == null ||
            config.whisperModelPath == null) {
          stderr.writeln('Whisper mode requires --whisper <exe> --model <bin>.');
          exitCode = 1;
          return;
        }
        whisperTranscriber = WhisperServerTranscriber(
          executablePath: config.whisperExecutablePath!,
          modelPath: config.whisperModelPath!,
        );
        stdout.write(
          'Loading Whisper model into RAM (audio_ctx=${whisperTranscriber.audioCtx}, best_of=1)... ',
        );
        await whisperTranscriber.start();
        print('ready (port ${whisperTranscriber.activePort}).');
        if (args.contains('--selftest')) {
          stdout.write('Running 4.0s CPU RTF self-test... ');
          print(await runWhisperSelfTest(whisperTranscriber));
        }
        break;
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
      '\nListening (${loopback ? "WASAPI loopback" : "microphone"} | mode=${config.mode.id})... '
      'Press Ctrl+C to stop.',
    );

    late final Timer timer;
    StreamSubscription<LiveTranscriptEvent>? eventSub;

    if (hybridSwitchboard != null) {
      var lastPartial = '';
      eventSub = hybridSwitchboard.events.listen((event) {
        final stats = bridge.stats();
        if (event.isFinal) {
          lastPartial = '';
          print(
            '[FINAL ${event.source} ${event.latencyMs}ms | dropped=${stats.droppedSamples}] "${event.text}"',
          );
          final matchSw = Stopwatch()..start();
          final suggestions = engine.processTranscript(event.text);
          matchSw.stop();
          for (final s in suggestions) {
            final preview = s.previewText == null
                ? ''
                : ' — "${_truncate(s.previewText!, 96)}"';
            print('  -> Match (${matchSw.elapsedMilliseconds}ms): $s$preview');
          }
        } else if (event.text != lastPartial) {
          lastPartial = event.text;
          print('  [live ${event.source} ${event.latencyMs}ms] ${event.text}');
          final fastExact = SpokenReferenceParser.extractReferences(event.text);
          if (fastExact.isNotEmpty) {
            final suggestions = engine.processTranscript(
              event.text,
              maxIndirectMatches: 0,
            );
            for (final s in suggestions) {
              final preview = s.previewText == null
                  ? ''
                  : ' — "${_truncate(s.previewText!, 96)}"';
              print('  => FAST-LANE: $s$preview');
            }
          }
        }
      });

      var ticks = 0;
      timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
        ticks++;
        final chunk = bridge.readAudioChunk(maxSamples: 4096);
        final stats = bridge.stats();
        if (chunk.isEmpty) {
          if (ticks % 40 == 0) {
            print(
              '[LEVEL] pushed=${stats.totalSamplesPushed} dropped=${stats.droppedSamples} '
              'rms=${stats.lastRms.toStringAsFixed(4)}',
            );
          }
          return;
        }
        hybridSwitchboard!.feedAudio(chunk);
      });
    } else {
      // Utterance-segmented mode (Parakeet-TDT-0.6B-v2 or Whisper)
      final SpeechTranscriber batchTranscriber =
          parakeetTranscriber ?? whisperTranscriber!;
      var ticks = 0;
      var transcribing = false;
      timer = Timer.periodic(const Duration(milliseconds: 150), (_) async {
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

        transcribing = true;
        try {
          final sw = Stopwatch()..start();
          final text = await batchTranscriber.transcribe(segment);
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
      });
    }

    await ProcessSignal.sigint.watch().first;
    timer.cancel();
    await eventSub?.cancel();
    await hybridSwitchboard?.dispose();
    parakeetTranscriber?.dispose();
    await whisperTranscriber?.dispose();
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

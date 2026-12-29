import 'dart:io';
import 'dart:typed_data';

import 'package:scripture_listener/scripture_listener.dart';

/// End-to-end prototype benchmark:
///   PCM16 WAV -> Rust SPSC RingBuffer + Resampler + VAD Segmenter (FFI)
///             -> Local whisper.cpp (`whisper-cli.exe` + `ggml-base.en.bin`)
///             -> SpokenReferenceParser + IndirectQuoteMatcher
///
/// Usage:
///   dart run bin/e2e_whisper_test.dart <path-to-pcm16-wav>
Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('Usage: dart run bin/e2e_whisper_test.dart <wav-file>');
    exitCode = 2;
    return;
  }

  final wavFile = File(args.first);
  if (!wavFile.existsSync()) {
    stderr.writeln('WAV file not found: ${wavFile.path}');
    exitCode = 2;
    return;
  }

  final bytes = await wavFile.readAsBytes();
  final header = ByteData.sublistView(bytes);
  final channels = header.getUint16(22, Endian.little);
  final sampleRate = header.getUint32(24, Endian.little);

  // Locate the 'data' chunk
  var offset = 12;
  var dataOffset = 44;
  var dataLength = bytes.length - 44;
  while (offset + 8 <= bytes.length) {
    final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    final chunkSize = header.getUint32(offset + 4, Endian.little);
    if (chunkId == 'data') {
      dataOffset = offset + 8;
      dataLength = chunkSize.clamp(0, bytes.length - dataOffset);
      break;
    }
    offset += 8 + chunkSize + (chunkSize.isOdd ? 1 : 0);
  }

  final sampleCount = dataLength ~/ 2;
  final pcm16 = Int16List(sampleCount);
  for (var i = 0; i < sampleCount; i++) {
    pcm16[i] = header.getInt16(dataOffset + i * 2, Endian.little);
  }
  print(
    'Loaded ${wavFile.path}: ${sampleRate}Hz, ${channels}ch, '
    '${(sampleCount / channels / sampleRate).toStringAsFixed(2)}s',
  );

  final dllPath = File(
    'native/target/release/scripture_listener_native.dll',
  ).absolute.path;
  final whisperServerExe = File('.whisper/Release/whisper-server.exe').absolute.path;
  final modelPath = File('.models/ggml-base.en.bin').absolute.path;

  final bridge = NativeAudioPipelineBridge.open(
    libraryPath: dllPath,
    inputSampleRate: sampleRate,
    inputChannels: channels,
  );
  final transcriber = WhisperServerTranscriber(
    executablePath: whisperServerExe,
    modelPath: modelPath,
  );
  final bootSw = Stopwatch()..start();
  await transcriber.start();
  bootSw.stop();
  print(
    'whisper-server warm on port ${transcriber.activePort} '
    '(model loaded once in ${bootSw.elapsedMilliseconds}ms)',
  );
  final engine = ScriptureListenerEngine(const [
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
      book: '1 Corinthians',
      chapter: 13,
      verse: 4,
      text:
          'Charity suffereth long, and is kind; charity envieth not; charity vaunteth not itself, is not puffed up.',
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
      verse: 28,
      text:
          'And we know that all things work together for good to them that love God, to them who are the called according to his purpose.',
    ),
  ]);

  try {
    // Stream in realistic 20ms chunks + trailing silence to flush final utterance
    final chunkSamples = ((sampleRate * channels) * 20) ~/ 1000;
    final segments = <Float32List>[];

    for (var pos = 0; pos < pcm16.length; pos += chunkSamples) {
      final end = (pos + chunkSamples).clamp(0, pcm16.length);
      bridge.pushPcm16(Int16List.sublistView(pcm16, pos, end));
      while (true) {
        final seg = bridge.pollSegment();
        if (seg == null) break;
        segments.add(seg);
      }
    }
    // Push 600ms trailing silence to finalize last utterance
    bridge.pushPcm16(Int16List(((sampleRate * channels) * 600) ~/ 1000));
    while (true) {
      final seg = bridge.pollSegment();
      if (seg == null) break;
      segments.add(seg);
    }

    final stats = bridge.stats();
    print(
      'Rust pipeline: pushed=${stats.totalSamplesPushed}, '
      'dropped=${stats.droppedSamples}, segments=${segments.length}',
    );

    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final sw = Stopwatch()..start();
      final transcript = await transcriber.transcribe(seg);
      sw.stop();
      final matches = engine.processTranscript(transcript);
      print('\n--- Segment ${i + 1} (${(seg.length / 16000.0).toStringAsFixed(2)}s audio, transcribed in ${sw.elapsedMilliseconds}ms) ---');
      print('Transcript: "$transcript"');
      if (matches.isEmpty) {
        print('Matches: (none)');
      } else {
        for (final m in matches) {
          print('Match: $m');
        }
      }
    }
  } finally {
    await transcriber.dispose();
    bridge.dispose();
  }
}

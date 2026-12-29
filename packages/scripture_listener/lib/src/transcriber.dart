import 'dart:io';
import 'dart:typed_data';

/// Abstract local speech-to-text transcriber consuming 16 kHz mono `f32`
/// utterances produced by the Rust VAD segmenter.
abstract class SpeechTranscriber {
  Future<String> transcribe(Float32List mono16kSamples);
}

/// Encodes 16 kHz mono `f32` samples (`[-1.0, 1.0]`) into a standard RIFF
/// PCM16 WAV byte buffer suitable for `whisper-cli`, `sherpa-onnx`, or saving
/// debug utterances.
Uint8List encodeMono16kWav(Float32List samples, {int sampleRate = 16000}) {
  final numSamples = samples.length;
  final dataByteLength = numSamples * 2;
  final buffer = ByteData(44 + dataByteLength);

  void writeAscii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      buffer.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  buffer.setUint32(4, 36 + dataByteLength, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  buffer.setUint32(16, 16, Endian.little); // PCM chunk size
  buffer.setUint16(20, 1, Endian.little); // PCM format
  buffer.setUint16(22, 1, Endian.little); // Mono
  buffer.setUint32(24, sampleRate, Endian.little);
  buffer.setUint32(28, sampleRate * 2, Endian.little); // Byte rate
  buffer.setUint16(32, 2, Endian.little); // Block align
  buffer.setUint16(34, 16, Endian.little); // Bits per sample
  writeAscii(36, 'data');
  buffer.setUint32(40, dataByteLength, Endian.little);

  for (var i = 0; i < numSamples; i++) {
    final clamped = samples[i].clamp(-1.0, 1.0);
    final pcm16 = (clamped * 32767.0).round().clamp(-32768, 32767);
    buffer.setInt16(44 + i * 2, pcm16, Endian.little);
  }
  return buffer.buffer.asUint8List();
}

/// Local `whisper.cpp` (`whisper-cli`) transcriber runner with an initial
/// biblical hotword prompt to boost accuracy on Bible book names.
class WhisperCliTranscriber implements SpeechTranscriber {
  static const String defaultBiblePrompt =
      'Genesis, Exodus, Leviticus, Numbers, Deuteronomy, Joshua, Judges, Ruth, '
      'Samuel, Kings, Chronicles, Ezra, Nehemiah, Esther, Job, Psalms, Proverbs, '
      'Ecclesiastes, Isaiah, Jeremiah, Lamentations, Ezekiel, Daniel, Hosea, '
      'Joel, Amos, Obadiah, Jonah, Micah, Nahum, Habakkuk, Zephaniah, Haggai, '
      'Zechariah, Malachi, Matthew, Mark, Luke, John, Acts, Romans, Corinthians, '
      'Galatians, Ephesians, Philippians, Colossians, Thessalonians, Timothy, '
      'Titus, Philemon, Hebrews, James, Peter, Jude, Revelation, chapter, verse.';

  final String executablePath;
  final String modelPath;
  final String initialPrompt;
  final int threads;

  const WhisperCliTranscriber({
    required this.executablePath,
    required this.modelPath,
    this.initialPrompt = defaultBiblePrompt,
    this.threads = 4,
  });

  @override
  Future<String> transcribe(Float32List mono16kSamples) async {
    if (mono16kSamples.isEmpty) return '';
    final tempDir = await Directory.systemTemp.createTemp('zestage_stt_');
    final wavFile = File('${tempDir.path}${Platform.pathSeparator}utterance.wav');
    try {
      await wavFile.writeAsBytes(encodeMono16kWav(mono16kSamples), flush: true);
      final result = await Process.run(executablePath, [
        '-m',
        modelPath,
        '-f',
        wavFile.path,
        '-t',
        '$threads',
        '--no-timestamps',
        '--prompt',
        initialPrompt,
      ]);
      if (result.exitCode != 0) {
        throw ProcessException(
          executablePath,
          const [],
          result.stderr.toString(),
          result.exitCode,
        );
      }
      return result.stdout.toString().trim();
    } finally {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    }
  }
}

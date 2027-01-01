# `scripture_listener` (Prototype)

Isolated Rust + Dart prototype for Zestage's real-time livestream/mic audio
transcription pipeline and Bible cross-referencing engine (exact spoken
references + indirect quotes).

## Why Rust + Dart FFI

- **Zero dropped audio frames:** The Rust native crate (`native/`) uses a
  wait-free SPSC ring buffer (`SpscAudioRingBuffer`), stateful streaming
  resampler (`StreamingMonoResampler`, any sample rate → 16 kHz mono `f32`),
  and VAD-guided utterance segmenter (`VadUtteranceSegmenter` with 300 ms
  pre-roll, 400 ms silence flush, and 1 s overlap on long continuous speech).
- **Zero GC pauses on the audio thread:** Compiled as a single `cdylib`
  (`scripture_listener_native.dll`) loaded directly from Dart via `dart:ffi`.
- **Sub-millisecond Dart reference & quote matching:**
  - `SpokenReferenceParser` normalizes spoken numbers, ordinals, separators,
    and common STT homophones (`"songs 23 verse 1"` → `Psalms 23:1`).
  - `IndirectQuoteMatcher` scores sliding windows of spoken words against a
    Bible corpus using IDF-weighted overlap + bigram phrase bonuses.

## Build & Test

```powershell
# 1. Build & test the Rust native audio pipeline
cd packages/scripture_listener/native
cargo test
cargo build --release

# 2. Run Dart package tests (includes live FFI round-trip against the Rust DLL)
cd ..
dart pub get
dart test
```

## Next Integration Steps
1. Wire live Windows WASAPI mic/loopback capture (`cpal` / `wasapi` crate) into `SpscAudioRingBuffer`.
2. Attach local STT (`sherpa-onnx` or `whisper.cpp`) to consume finalized 16 kHz utterances from `VadUtteranceSegmenter`.
3. Surface `ScriptureSuggestion`s in a non-intrusive Operator Studio tray with 1-click Preview / Go Live.

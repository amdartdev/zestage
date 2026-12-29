import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

class NativeAudioDevice {
  final String name;
  final bool isDefault;
  final bool isLoopback;
  final int sampleRate;
  final int channels;

  const NativeAudioDevice({
    required this.name,
    required this.isDefault,
    required this.isLoopback,
    required this.sampleRate,
    required this.channels,
  });

  factory NativeAudioDevice.fromJson(Map<String, dynamic> json) =>
      NativeAudioDevice(
        name: json['name'] as String? ?? '',
        isDefault: json['isDefault'] as bool? ?? false,
        isLoopback: json['isLoopback'] as bool? ?? false,
        sampleRate: (json['sampleRate'] as num?)?.toInt() ?? 48000,
        channels: (json['channels'] as num?)?.toInt() ?? 1,
      );

  @override
  String toString() =>
      '${isLoopback ? "[LOOPBACK]" : "[MIC]"} $name (${sampleRate}Hz, ${channels}ch)${isDefault ? " *default" : ""}';
}

final class _SlEngineStatsNative extends Struct {
  @Uint64()
  external int totalSamplesPushed;

  @Uint64()
  external int droppedSamples;

  @Uint64()
  external int segmentsEmitted;

  @Uint64()
  external int bufferedSamples;

  @Float()
  external double lastRms;
}

class NativePipelineStats {
  final int totalSamplesPushed;
  final int droppedSamples;
  final int segmentsEmitted;
  final int bufferedSamples;
  final double lastRms;

  const NativePipelineStats({
    required this.totalSamplesPushed,
    required this.droppedSamples,
    required this.segmentsEmitted,
    required this.bufferedSamples,
    this.lastRms = 0.0,
  });
}

typedef _CreateNative = Pointer<Void> Function(Uint32 sampleRate, Uint16 channels);
typedef _CreateDart = Pointer<Void> Function(int sampleRate, int channels);

typedef _DestroyNative = Void Function(Pointer<Void> engine);
typedef _DestroyDart = void Function(Pointer<Void> engine);

typedef _PushPcm16Native = Size Function(
  Pointer<Void> engine,
  Pointer<Int16> samples,
  Size count,
);
typedef _PushPcm16Dart = int Function(
  Pointer<Void> engine,
  Pointer<Int16> samples,
  int count,
);

typedef _PollSegmentNative = Size Function(
  Pointer<Void> engine,
  Pointer<Float> outSamples,
  Size maxSamples,
);
typedef _PollSegmentDart = int Function(
  Pointer<Void> engine,
  Pointer<Float> outSamples,
  int maxSamples,
);

typedef _GetStatsNative = Bool Function(
  Pointer<Void> engine,
  Pointer<_SlEngineStatsNative> outStats,
);
typedef _GetStatsDart = bool Function(
  Pointer<Void> engine,
  Pointer<_SlEngineStatsNative> outStats,
);

typedef _ListDevicesNative = Pointer<Utf8> Function(Bool includeLoopback);
typedef _ListDevicesDart = Pointer<Utf8> Function(bool includeLoopback);

typedef _FreeStringNative = Void Function(Pointer<Utf8> ptr);
typedef _FreeStringDart = void Function(Pointer<Utf8> ptr);

typedef _StartCaptureNative = Bool Function(
  Pointer<Void> engine,
  Pointer<Utf8> deviceName,
  Bool loopback,
);
typedef _StartCaptureDart = bool Function(
  Pointer<Void> engine,
  Pointer<Utf8> deviceName,
  bool loopback,
);

typedef _StopCaptureNative = Void Function(Pointer<Void> engine);
typedef _StopCaptureDart = void Function(Pointer<Void> engine);

/// `dart:ffi` bridge to the Rust `scripture_listener_native` shared library.
///
/// Feeds raw interleaved PCM16 audio into the wait-free SPSC ring buffer and
/// polls clean, VAD-segmented 16 kHz mono float utterances with zero dropped
/// audio frames.
class NativeAudioPipelineBridge {
  final DynamicLibrary _lib;
  late final _CreateDart _create;
  late final _DestroyDart _destroy;
  late final _PushPcm16Dart _pushPcm16;
  late final _PollSegmentDart _pollSegment;
  late final _PollSegmentDart _readAudioChunk;
  late final _GetStatsDart _getStats;
  late final _ListDevicesDart _listDevices;
  late final _FreeStringDart _freeString;
  late final _StartCaptureDart _startCapture;
  late final _StopCaptureDart _stopCapture;

  Pointer<Void> _handle = nullptr;

  NativeAudioPipelineBridge._(this._lib) {
    _create = _lib.lookupFunction<_CreateNative, _CreateDart>('sl_engine_create');
    _destroy = _lib.lookupFunction<_DestroyNative, _DestroyDart>('sl_engine_destroy');
    _pushPcm16 = _lib.lookupFunction<_PushPcm16Native, _PushPcm16Dart>('sl_push_pcm16');
    _pollSegment = _lib.lookupFunction<_PollSegmentNative, _PollSegmentDart>('sl_poll_segment');
    _readAudioChunk = _lib.lookupFunction<_PollSegmentNative, _PollSegmentDart>('sl_read_audio_chunk');
    _getStats = _lib.lookupFunction<_GetStatsNative, _GetStatsDart>('sl_get_stats');
    _listDevices = _lib.lookupFunction<_ListDevicesNative, _ListDevicesDart>('sl_list_audio_devices');
    _freeString = _lib.lookupFunction<_FreeStringNative, _FreeStringDart>('sl_free_string');
    _startCapture = _lib.lookupFunction<_StartCaptureNative, _StartCaptureDart>('sl_start_capture');
    _stopCapture = _lib.lookupFunction<_StopCaptureNative, _StopCaptureDart>('sl_stop_capture');
  }

  /// Opens `scripture_listener_native` from [libraryPath] (or default target path).
  static NativeAudioPipelineBridge open({
    String? libraryPath,
    int inputSampleRate = 48000,
    int inputChannels = 1,
  }) {
    final path = libraryPath ?? _defaultLibraryName();
    final lib = DynamicLibrary.open(path);
    final bridge = NativeAudioPipelineBridge._(lib);
    bridge._handle = bridge._create(inputSampleRate, inputChannels);
    return bridge;
  }

  static String _defaultLibraryName() {
    if (Platform.isWindows) return 'scripture_listener_native.dll';
    if (Platform.isMacOS) return 'libscripture_listener_native.dylib';
    return 'libscripture_listener_native.so';
  }

  /// Pushes interleaved PCM16 audio into the Rust ring buffer.
  int pushPcm16(Int16List samples) {
    if (_handle == nullptr || samples.isEmpty) return 0;
    final ptr = calloc<Int16>(samples.length);
    try {
      ptr.asTypedList(samples.length).setAll(0, samples);
      return _pushPcm16(_handle, ptr, samples.length);
    } finally {
      calloc.free(ptr);
    }
  }

  /// Polls the next VAD-finalized 16 kHz mono float utterance, or `null` if none ready.
  Float32List? pollSegment({int maxSamples = 16000 * 10}) {
    if (_handle == nullptr) return null;
    final ptr = calloc<Float>(maxSamples);
    try {
      final count = _pollSegment(_handle, ptr, maxSamples);
      if (count == 0) return null;
      return Float32List.fromList(ptr.asTypedList(count));
    } finally {
      calloc.free(ptr);
    }
  }

  /// Drains continuous 16 kHz mono float samples directly from the Rust
  /// wait-free ring buffer for incremental streaming ASR (`sherpa-onnx`).
  Float32List readAudioChunk({int maxSamples = 4096}) {
    if (_handle == nullptr) return Float32List(0);
    final ptr = calloc<Float>(maxSamples);
    try {
      final count = _readAudioChunk(_handle, ptr, maxSamples);
      if (count == 0) return Float32List(0);
      return Float32List.fromList(ptr.asTypedList(count));
    } finally {
      calloc.free(ptr);
    }
  }

  NativePipelineStats stats() {
    if (_handle == nullptr) {
      return const NativePipelineStats(
        totalSamplesPushed: 0,
        droppedSamples: 0,
        segmentsEmitted: 0,
        bufferedSamples: 0,
      );
    }
    final ptr = calloc<_SlEngineStatsNative>();
    try {
      _getStats(_handle, ptr);
      return NativePipelineStats(
        totalSamplesPushed: ptr.ref.totalSamplesPushed,
        droppedSamples: ptr.ref.droppedSamples,
        segmentsEmitted: ptr.ref.segmentsEmitted,
        bufferedSamples: ptr.ref.bufferedSamples,
        lastRms: ptr.ref.lastRms,
      );
    } finally {
      calloc.free(ptr);
    }
  }

  /// Lists all available microphone and (optionally) WASAPI loopback devices.
  List<NativeAudioDevice> listDevices({bool includeLoopback = true}) {
    final ptr = _listDevices(includeLoopback);
    if (ptr == nullptr) return const [];
    try {
      final raw = ptr.toDartString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(NativeAudioDevice.fromJson)
          .toList();
    } finally {
      _freeString(ptr);
    }
  }

  /// Starts live OS audio capture directly into the Rust wait-free ring buffer.
  bool startCapture({String? deviceName, bool loopback = false}) {
    if (_handle == nullptr) return false;
    final namePtr = (deviceName != null && deviceName.isNotEmpty)
        ? deviceName.toNativeUtf8()
        : nullptr;
    try {
      return _startCapture(_handle, namePtr, loopback);
    } finally {
      if (namePtr != nullptr) calloc.free(namePtr);
    }
  }

  /// Stops active OS audio capture.
  void stopCapture() {
    if (_handle != nullptr) _stopCapture(_handle);
  }

  void dispose() {
    if (_handle != nullptr) {
      _stopCapture(_handle);
      _destroy(_handle);
      _handle = nullptr;
    }
  }
}

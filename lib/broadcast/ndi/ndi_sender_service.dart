import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import 'ndi_bindings.dart';

/// Output layout mode for NDI video transmission.
enum NdiOutputMode {
  /// Full 16:9 canvas with slide background, lyrics, and scripture formatting.
  fullScreen,

  /// Transparent overlay with alpha channel, designed for OBS Studio/vMix Lower-Third keying.
  transparentLowerThird,
}

/// Operational state of the NDI sender service.
enum NdiSenderStatus {
  /// Stream is stopped and resources are unallocated.
  stopped,

  /// Attempting to initialize native NDI runtime and sender instance.
  initializing,

  /// Stream is actively transmitting frames over the local network.
  running,

  /// Native NDI runtime library (`Processing.NDI.Lib`) was not found on host OS.
  runtimeNotAvailable,

  /// Sender encountered an error during startup or transmission.
  error,
}

/// Video format configuration for NDI stream output.
class NdiVideoConfig {
  final int width;
  final int height;
  final int frameRateNumerator;
  final int frameRateDenominator;
  final NdiOutputMode outputMode;
  final double aspectRatio;

  const NdiVideoConfig({
    this.width = 1920,
    this.height = 1080,
    this.frameRateNumerator = 60,
    this.frameRateDenominator = 1,
    this.outputMode = NdiOutputMode.fullScreen,
    this.aspectRatio = 16 / 9,
  });

  /// 1080p60 Full Screen Preset.
  static const NdiVideoConfig p1080fps60FullScreen = NdiVideoConfig(
    width: 1920,
    height: 1080,
    frameRateNumerator: 60,
    frameRateDenominator: 1,
    outputMode: NdiOutputMode.fullScreen,
  );

  /// 1080p60 Transparent Lower-Third Preset.
  static const NdiVideoConfig p1080fps60LowerThird = NdiVideoConfig(
    width: 1920,
    height: 1080,
    frameRateNumerator: 60,
    frameRateDenominator: 1,
    outputMode: NdiOutputMode.transparentLowerThird,
  );

  /// 720p60 Full Screen Preset.
  static const NdiVideoConfig p720fps60FullScreen = NdiVideoConfig(
    width: 1280,
    height: 720,
    frameRateNumerator: 60,
    frameRateDenominator: 1,
    outputMode: NdiOutputMode.fullScreen,
  );

  /// 720p30 Full Screen Preset.
  static const NdiVideoConfig p720fps30FullScreen = NdiVideoConfig(
    width: 1280,
    height: 720,
    frameRateNumerator: 30,
    frameRateDenominator: 1,
    outputMode: NdiOutputMode.fullScreen,
  );

  int get frameSizeBytes => width * height * 4;
  int get lineStrideInBytes => width * 4;

  NdiVideoConfig copyWith({
    int? width,
    int? height,
    int? frameRateNumerator,
    int? frameRateDenominator,
    NdiOutputMode? outputMode,
    double? aspectRatio,
  }) {
    return NdiVideoConfig(
      width: width ?? this.width,
      height: height ?? this.height,
      frameRateNumerator: frameRateNumerator ?? this.frameRateNumerator,
      frameRateDenominator: frameRateDenominator ?? this.frameRateDenominator,
      outputMode: outputMode ?? this.outputMode,
      aspectRatio: aspectRatio ?? this.aspectRatio,
    );
  }
}

/// Service managing the live native NDI broadcast pipeline.
///
/// Implements zero-jank dirty-frame capture, native double-buffering via
/// `NDIlib_send_send_video_async_v2`, and keep-alive transmission to prevent
/// receiver disconnection during static slides.
class NdiSenderService extends ChangeNotifier {
  final NdiNativeAdapter _adapter;

  NdiSenderStatus _status = NdiSenderStatus.stopped;
  NdiVideoConfig _config;
  String _sourceName;
  String? _lastError;
  int _totalFramesSent = 0;
  DateTime? _lastFrameTime;

  // Native sender instance & double buffers
  ffi.Pointer<ffi.Void>? _senderInstance;
  ffi.Pointer<ffi.Uint8>? _nativeBufferA;
  ffi.Pointer<ffi.Uint8>? _nativeBufferB;
  ffi.Pointer<NDIlibVideoFrameV2>? _videoFrameStruct;
  int _activeBufferIndex = 0; // 0 for A, 1 for B
  bool _hasInitialFrame = false;

  Timer? _keepAliveTimer;
  final Duration _keepAliveInterval;

  NdiSenderService({
    NdiNativeAdapter? adapter,
    this._config = NdiVideoConfig.p1080fps60FullScreen,
    this._sourceName = 'Zestage (Live Output)',
    this._keepAliveInterval = const Duration(milliseconds: 500),
  }) : _adapter = adapter ?? NdiBindings.instance;

  // Getters
  NdiSenderStatus get status => _status;
  bool get isRunning => _status == NdiSenderStatus.running;
  bool get isAvailable => _adapter.isAvailable;
  NdiVideoConfig get config => _config;
  String get sourceName => _sourceName;
  String? get lastError => _lastError ?? _adapter.loadError;
  int get totalFramesSent => _totalFramesSent;
  DateTime? get lastFrameTime => _lastFrameTime;
  NdiNativeAdapter get adapter => _adapter;

  /// Starts the NDI stream with the given [sourceName] and [config].
  Future<bool> start({
    String? sourceName,
    NdiVideoConfig? config,
  }) async {
    if (isRunning) {
      if (sourceName == _sourceName && config == _config) return true;
      await stop();
    }

    if (sourceName != null) _sourceName = sourceName;
    if (config != null) _config = config;

    _status = NdiSenderStatus.initializing;
    _lastError = null;
    notifyListeners();

    if (!_adapter.isAvailable) {
      _status = NdiSenderStatus.runtimeNotAvailable;
      _lastError = _adapter.loadError ?? 'NDI runtime library not found.';
      notifyListeners();
      return false;
    }

    try {
      final initialized = _adapter.initialize();
      if (!initialized) {
        _status = NdiSenderStatus.error;
        _lastError = 'NDIlib_initialize failed.';
        notifyListeners();
        return false;
      }

      final instance = _adapter.sendCreate(
        sourceName: _sourceName,
        clockVideo: true,
        clockAudio: false,
      );

      if (instance == ffi.nullptr) {
        _status = NdiSenderStatus.error;
        _lastError = 'NDIlib_send_create failed to create sender instance.';
        notifyListeners();
        return false;
      }

      _senderInstance = instance;
      _allocateDoubleBuffers();

      _status = NdiSenderStatus.running;
      _totalFramesSent = 0;
      _hasInitialFrame = false;
      _startKeepAliveTimer();

      notifyListeners();
      return true;
    } catch (e, st) {
      debugPrint('[NdiSenderService] Error starting NDI sender: $e\n$st');
      _status = NdiSenderStatus.error;
      _lastError = e.toString();
      _cleanupBuffers();
      notifyListeners();
      return false;
    }
  }

  void _allocateDoubleBuffers() {
    _cleanupBuffers();
    final size = _config.frameSizeBytes;
    _nativeBufferA = calloc<ffi.Uint8>(size);
    _nativeBufferB = calloc<ffi.Uint8>(size);
    _videoFrameStruct = calloc<NDIlibVideoFrameV2>();
    _activeBufferIndex = 0;
  }

  void _cleanupBuffers() {
    if (_nativeBufferA != null && _nativeBufferA != ffi.nullptr) {
      calloc.free(_nativeBufferA!);
      _nativeBufferA = null;
    }
    if (_nativeBufferB != null && _nativeBufferB != ffi.nullptr) {
      calloc.free(_nativeBufferB!);
      _nativeBufferB = null;
    }
    if (_videoFrameStruct != null && _videoFrameStruct != ffi.nullptr) {
      calloc.free(_videoFrameStruct!);
      _videoFrameStruct = null;
    }
  }

  /// Sends a raw 32-bit RGBA video frame over the NDI stream.
  ///
  /// Uses native double buffering: data is copied into the inactive buffer,
  /// then transmitted asynchronously via `NDIlib_send_send_video_async_v2`.
  bool sendRgbaFrame(Uint8List rgbaBytes, {bool isDirty = true}) {
    if (!isRunning || _senderInstance == null || _videoFrameStruct == null) {
      return false;
    }

    final expectedSize = _config.frameSizeBytes;
    if (rgbaBytes.length != expectedSize) {
      debugPrint(
        '[NdiSenderService] Frame size mismatch: expected $expectedSize, got ${rgbaBytes.length}',
      );
      return false;
    }

    // Determine target buffer (write into the currently inactive buffer)
    final targetBuffer =
        _activeBufferIndex == 0 ? _nativeBufferB! : _nativeBufferA!;

    // Copy frame bytes into the native target buffer
    targetBuffer.asTypedList(expectedSize).setAll(0, rgbaBytes);

    // Populate NDI frame descriptor
    _videoFrameStruct!.ref
      ..xres = _config.width
      ..yres = _config.height
      ..fourCC = NdiFourCC.rgba
      ..frameRateN = _config.frameRateNumerator
      ..frameRateD = _config.frameRateDenominator
      ..pictureAspectRatio = _config.aspectRatio
      ..frameFormatType = NdiFrameFormatType.progressive
      ..timecode = NdiTimecode.synthesize
      ..pData = targetBuffer
      ..lineStrideInBytes = _config.lineStrideInBytes
      ..pMetadata = ffi.nullptr
      ..timestamp = DateTime.now().microsecondsSinceEpoch * 10;

    // Send async via NDI native engine
    _adapter.sendVideoAsyncV2(_senderInstance!, _videoFrameStruct!);

    // Flip active buffer index
    _activeBufferIndex = 1 - _activeBufferIndex;
    _totalFramesSent++;
    _lastFrameTime = DateTime.now();
    _hasInitialFrame = true;

    return true;
  }

  /// Captures an offscreen or onscreen [RenderRepaintBoundary] and transmits
  /// it through the NDI pipeline.
  Future<bool> captureRepaintBoundary(
    RenderRepaintBoundary boundary, {
    double pixelRatio = 1.0,
  }) async {
    if (!isRunning) return false;
    try {
      final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) return false;

      final bytes = byteData.buffer.asUint8List();
      return sendRgbaFrame(bytes);
    } catch (e) {
      debugPrint('[NdiSenderService] Error capturing boundary: $e');
      return false;
    }
  }

  /// Sends a solid or transparent color frame (e.g. for Stage Blackout or Lower-Third baseline).
  bool sendSolidFrame({int colorArgb = 0x00000000}) {
    if (!isRunning) return false;
    final pixelCount = _config.width * _config.height;
    final bytes = Uint8List(pixelCount * 4);

    final a = (colorArgb >> 24) & 0xFF;
    final r = (colorArgb >> 16) & 0xFF;
    final g = (colorArgb >> 8) & 0xFF;
    final b = colorArgb & 0xFF;

    for (var i = 0; i < bytes.length; i += 4) {
      bytes[i] = r;
      bytes[i + 1] = g;
      bytes[i + 2] = b;
      bytes[i + 3] = a;
    }

    return sendRgbaFrame(bytes);
  }

  void _startKeepAliveTimer() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = Timer.periodic(_keepAliveInterval, (_) {
      if (!isRunning || !_hasInitialFrame || _senderInstance == null) return;

      // Only emit keep-alive frame if no frame has been sent recently
      final last = _lastFrameTime;
      if (last != null &&
          DateTime.now().difference(last) >= _keepAliveInterval) {
        // Re-submit the last frame pointer at low cadence to keep receivers alive
        if (_videoFrameStruct != null) {
          _videoFrameStruct!.ref.timecode = NdiTimecode.synthesize;
          _videoFrameStruct!.ref.timestamp =
              DateTime.now().microsecondsSinceEpoch * 10;
          _adapter.sendVideoAsyncV2(_senderInstance!, _videoFrameStruct!);
          _totalFramesSent++;
        }
      }
    });
  }

  /// Stops the active NDI transmission and releases native memory buffers.
  Future<void> stop() async {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;

    if (_senderInstance != null && _senderInstance != ffi.nullptr) {
      _adapter.sendDestroy(_senderInstance!);
      _senderInstance = null;
    }

    _cleanupBuffers();
    _status = NdiSenderStatus.stopped;
    _hasInitialFrame = false;
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

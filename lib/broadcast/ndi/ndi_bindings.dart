import 'dart:ffi' as ffi;
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Native C struct layout matching `NDIlib_video_frame_v2_t` from `Processing.NDI.Lib.h`.
///
/// Used by `NdiSenderService` to transmit raw RGBA (`0x41424752`) frames with
/// full alpha-channel transparency to OBS, vMix, and broadcast switchers.
final class NDIlibVideoFrameV2 extends ffi.Struct {
  @ffi.Int32()
  external int xres;

  @ffi.Int32()
  external int yres;

  /// `NDIlib_FourCC_type_RGBA` = `0x41424752`
  @ffi.Int32()
  external int fourCC;

  @ffi.Int32()
  external int frameRateN;

  @ffi.Int32()
  external int frameRateD;

  @ffi.Float()
  external double pictureAspectRatio;

  /// Progressive = 1
  @ffi.Int32()
  external int frameFormatType;

  @ffi.Int64()
  external int timecode;

  external ffi.Pointer<ffi.Uint8> pData;

  @ffi.Int32()
  external int lineStrideInBytes;

  external ffi.Pointer<ffi.Char> pMetadata;

  @ffi.Int64()
  external int timestamp;
}

/// Native C struct layout matching `NDIlib_send_create_t` from `Processing.NDI.Lib.h`.
final class NDIlibSendCreateV2 extends ffi.Struct {
  external ffi.Pointer<Utf8> pNdiName;
  external ffi.Pointer<Utf8> pGroups;

  @ffi.Bool()
  external bool clockVideo;

  @ffi.Bool()
  external bool clockAudio;
}

/// FourCC constants for NDI video frames with Alpha channel support.
abstract final class NdiFourCC {
  /// 'RGBA' in little-endian = 0x41424752
  static const int rgba = 0x41424752;

  /// 'BGRA' in little-endian = 0x41524742
  static const int bgra = 0x41524742;

  /// 'UYVY' in little-endian = 0x59565955
  static const int uyvy = 0x59565955;
}

/// NDI frame formatting modes.
abstract final class NdiFrameFormatType {
  static const int progressive = 1;
  static const int interleaveField1 = 2;
  static const int field0 = 3;
  static const int field1 = 4;
}

/// Special NDI timecode constants.
abstract final class NdiTimecode {
  /// Special constant: NDI automatically synthesizes the timecode based on clock.
  static const int synthesize = 0x7fffffffffffffff; // INT64_MAX
}

// Native C function typedefs
typedef _NativeNdiInitialize = ffi.Bool Function();
typedef _DartNdiInitialize = bool Function();

typedef _NativeNdiDestroy = ffi.Void Function();
typedef _DartNdiDestroy = void Function();

typedef _NativeNdiVersion = ffi.Pointer<Utf8> Function();
typedef _DartNdiVersion = ffi.Pointer<Utf8> Function();

typedef _NativeNdiSendCreate = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<NDIlibSendCreateV2>,
);
typedef _DartNdiSendCreate = ffi.Pointer<ffi.Void> Function(
  ffi.Pointer<NDIlibSendCreateV2>,
);

typedef _NativeNdiSendDestroy = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _DartNdiSendDestroy = void Function(ffi.Pointer<ffi.Void>);

typedef _NativeNdiSendSendVideo = ffi.Void Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<NDIlibVideoFrameV2>,
);
typedef _DartNdiSendSendVideo = void Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<NDIlibVideoFrameV2>,
);

/// Interface abstracting native NDI FFI calls, enabling 100% testability with mocks
/// and graceful fallback when runtime DLLs are missing.
abstract class NdiNativeAdapter {
  bool get isAvailable;
  String? get resolvedPath;
  String? get loadError;

  bool initialize();
  void destroy();
  String? getVersion();

  ffi.Pointer<ffi.Void> sendCreate({
    required String sourceName,
    String? groups,
    bool clockVideo = true,
    bool clockAudio = false,
  });

  void sendDestroy(ffi.Pointer<ffi.Void> instance);

  void sendVideoV2(
    ffi.Pointer<ffi.Void> instance,
    ffi.Pointer<NDIlibVideoFrameV2> frame,
  );

  void sendVideoAsyncV2(
    ffi.Pointer<ffi.Void> instance,
    ffi.Pointer<NDIlibVideoFrameV2> frame,
  );
}

/// Production implementation of [NdiNativeAdapter] dynamically loading
/// `Processing.NDI.Lib` across Windows, macOS, and Linux.
class RealNdiNativeAdapter implements NdiNativeAdapter {
  ffi.DynamicLibrary? _dylib;
  String? _resolvedPath;
  String? _loadError;

  _DartNdiInitialize? _ndiInitialize;
  _DartNdiDestroy? _ndiDestroy;
  _DartNdiVersion? _ndiVersion;
  _DartNdiSendCreate? _ndiSendCreate;
  _DartNdiSendDestroy? _ndiSendDestroy;
  _DartNdiSendSendVideo? _ndiSendSendVideoV2;
  _DartNdiSendSendVideo? _ndiSendSendVideoAsyncV2;

  RealNdiNativeAdapter({String? customLibraryPath}) {
    _load(customLibraryPath: customLibraryPath);
  }

  void _load({String? customLibraryPath}) {
    final candidatePaths = customLibraryPath != null
        ? [customLibraryPath]
        : resolveCandidatePaths();

    for (final path in candidatePaths) {
      try {
        final lib = ffi.DynamicLibrary.open(path);
        _bindSymbols(lib);
        _dylib = lib;
        _resolvedPath = path;
        _loadError = null;
        debugPrint('[NDI] Successfully loaded native library from: $path');
        return;
      } catch (e) {
        _loadError = e.toString();
      }
    }
    debugPrint(
      '[NDI] Native library not found. Operating in fallback mode. Error: $_loadError',
    );
  }

  @visibleForTesting
  static List<String> resolveCandidatePaths() {
    final paths = <String>[];
    if (Platform.isWindows) {
      final redist = Platform.environment['NDILIB_REDIST_FOLDER'];
      if (redist != null && redist.isNotEmpty) {
        paths.add(p.join(redist, 'Processing.NDI.Lib.x64.dll'));
      }
      // NDI Tools runtime paths (where NDI Tools / NDI Video installer places the runtime DLL)
      paths.add(
        r'C:\Program Files\NDI\NDI 6 Tools\Runtime\Processing.NDI.Lib.x64.dll',
      );
      paths.add(
        r'C:\Program Files\NDI\NDI 5 Tools\Runtime\Processing.NDI.Lib.x64.dll',
      );
      paths.add(
        r'C:\Program Files\NDI\NDI Tools\Runtime\Processing.NDI.Lib.x64.dll',
      );

      // NDI standalone runtime paths
      paths.add(
        r'C:\Program Files\NDI\NDI 6 Runtime\v6\Processing.NDI.Lib.x64.dll',
      );
      paths.add(
        r'C:\Program Files\NDI\NDI 5 Runtime\v5\Processing.NDI.Lib.x64.dll',
      );
      paths.add(
        r'C:\Program Files\NDI\NDI 4 Runtime\v4\Processing.NDI.Lib.x64.dll',
      );
      paths.add(
        r'C:\Program Files\NDI\NDI Runtime\Processing.NDI.Lib.x64.dll',
      );

      // Dynamic discovery: search for Processing.NDI.Lib.x64.dll under C:\Program Files\NDI
      try {
        final ndiBase = Directory(r'C:\Program Files\NDI');
        if (ndiBase.existsSync()) {
          for (final entity in ndiBase.listSync(recursive: true, followLinks: false)) {
            if (entity is File &&
                p.basename(entity.path).toLowerCase() ==
                    'processing.ndi.lib.x64.dll') {
              if (!paths.contains(entity.path)) {
                paths.add(entity.path);
              }
            }
          }
        }
      } catch (_) {}

      paths.add('Processing.NDI.Lib.x64.dll');
    } else if (Platform.isMacOS) {
      paths.add('/Library/NDI SDK for Apple/lib/macOS/libndi.dylib');
      paths.add('/usr/local/lib/libndi.dylib');
      paths.add('libndi.dylib');
    } else if (Platform.isLinux) {
      paths.add('/usr/lib/libndi.so');
      paths.add('/usr/local/lib/libndi.so');
      paths.add('libndi.so');
      paths.add('libndi.so.5');
      paths.add('libndi.so.6');
    }
    return paths;
  }

  void _bindSymbols(ffi.DynamicLibrary lib) {
    _ndiInitialize = lib
        .lookup<ffi.NativeFunction<_NativeNdiInitialize>>('NDIlib_initialize')
        .asFunction<_DartNdiInitialize>();

    _ndiDestroy = lib
        .lookup<ffi.NativeFunction<_NativeNdiDestroy>>('NDIlib_destroy')
        .asFunction<_DartNdiDestroy>();

    _ndiVersion = lib
        .lookup<ffi.NativeFunction<_NativeNdiVersion>>('NDIlib_version')
        .asFunction<_DartNdiVersion>();

    _ndiSendCreate = lib
        .lookup<ffi.NativeFunction<_NativeNdiSendCreate>>('NDIlib_send_create')
        .asFunction<_DartNdiSendCreate>();

    _ndiSendDestroy = lib
        .lookup<ffi.NativeFunction<_NativeNdiSendDestroy>>('NDIlib_send_destroy')
        .asFunction<_DartNdiSendDestroy>();

    _ndiSendSendVideoV2 = lib
        .lookup<ffi.NativeFunction<_NativeNdiSendSendVideo>>(
          'NDIlib_send_send_video_v2',
        )
        .asFunction<_DartNdiSendSendVideo>();

    _ndiSendSendVideoAsyncV2 = lib
        .lookup<ffi.NativeFunction<_NativeNdiSendSendVideo>>(
          'NDIlib_send_send_video_async_v2',
        )
        .asFunction<_DartNdiSendSendVideo>();
  }

  @override
  bool get isAvailable => _dylib != null && _ndiInitialize != null;

  @override
  String? get resolvedPath => _resolvedPath;

  @override
  String? get loadError => _loadError;

  @override
  bool initialize() {
    if (!isAvailable) return false;
    try {
      return _ndiInitialize!();
    } catch (e) {
      debugPrint('[NDI] NDIlib_initialize error: $e');
      return false;
    }
  }

  @override
  void destroy() {
    if (!isAvailable) return;
    try {
      _ndiDestroy!();
    } catch (e) {
      debugPrint('[NDI] NDIlib_destroy error: $e');
    }
  }

  @override
  String? getVersion() {
    if (!isAvailable) return null;
    try {
      final ptr = _ndiVersion!();
      if (ptr == ffi.nullptr) return null;
      return ptr.toDartString();
    } catch (e) {
      return null;
    }
  }

  @override
  ffi.Pointer<ffi.Void> sendCreate({
    required String sourceName,
    String? groups,
    bool clockVideo = true,
    bool clockAudio = false,
  }) {
    if (!isAvailable) return ffi.nullptr;

    final pSettings = calloc<NDIlibSendCreateV2>();
    final pName = sourceName.toNativeUtf8();
    final pGrp = groups != null ? groups.toNativeUtf8() : ffi.nullptr;

    pSettings.ref.pNdiName = pName;
    pSettings.ref.pGroups = pGrp.cast<Utf8>();
    pSettings.ref.clockVideo = clockVideo;
    pSettings.ref.clockAudio = clockAudio;

    try {
      final instance = _ndiSendCreate!(pSettings);
      return instance;
    } finally {
      calloc.free(pName);
      if (pGrp != ffi.nullptr) calloc.free(pGrp);
      calloc.free(pSettings);
    }
  }

  @override
  void sendDestroy(ffi.Pointer<ffi.Void> instance) {
    if (!isAvailable || instance == ffi.nullptr) return;
    try {
      _ndiSendDestroy!(instance);
    } catch (e) {
      debugPrint('[NDI] NDIlib_send_destroy error: $e');
    }
  }

  @override
  void sendVideoV2(
    ffi.Pointer<ffi.Void> instance,
    ffi.Pointer<NDIlibVideoFrameV2> frame,
  ) {
    if (!isAvailable || instance == ffi.nullptr || frame == ffi.nullptr) return;
    _ndiSendSendVideoV2!(instance, frame);
  }

  @override
  void sendVideoAsyncV2(
    ffi.Pointer<ffi.Void> instance,
    ffi.Pointer<NDIlibVideoFrameV2> frame,
  ) {
    if (!isAvailable || instance == ffi.nullptr || frame == ffi.nullptr) return;
    _ndiSendSendVideoAsyncV2!(instance, frame);
  }
}

/// Simulated mock implementation of [NdiNativeAdapter] for tests and headless verification.
class MockNdiNativeAdapter implements NdiNativeAdapter {
  bool available;
  String? mockVersion;
  int initializeCount = 0;
  int destroyCount = 0;
  int sendCreateCount = 0;
  int sendDestroyCount = 0;
  int sendVideoCount = 0;
  int sendVideoAsyncCount = 0;

  final List<NDIlibVideoFrameV2Snapshot> sentFrames = [];
  String? lastCreatedSourceName;

  MockNdiNativeAdapter({
    this.available = true,
    this.mockVersion = 'NDI 6.0.1 (Mock)',
  });

  @override
  bool get isAvailable => available;

  @override
  String? get resolvedPath => available ? 'mock_ndi.dll' : null;

  @override
  String? get loadError => available ? null : 'Simulated missing NDI runtime';

  @override
  bool initialize() {
    initializeCount++;
    return available;
  }

  @override
  void destroy() {
    destroyCount++;
  }

  @override
  String? getVersion() => available ? mockVersion : null;

  @override
  ffi.Pointer<ffi.Void> sendCreate({
    required String sourceName,
    String? groups,
    bool clockVideo = true,
    bool clockAudio = false,
  }) {
    sendCreateCount++;
    lastCreatedSourceName = sourceName;
    if (!available) return ffi.nullptr;
    // Return a dummy non-null pointer address for mock identity
    return ffi.Pointer<ffi.Void>.fromAddress(0xDEADBEEF);
  }

  @override
  void sendDestroy(ffi.Pointer<ffi.Void> instance) {
    sendDestroyCount++;
  }

  @override
  void sendVideoV2(
    ffi.Pointer<ffi.Void> instance,
    ffi.Pointer<NDIlibVideoFrameV2> frame,
  ) {
    sendVideoCount++;
    if (frame != ffi.nullptr) {
      sentFrames.add(NDIlibVideoFrameV2Snapshot.fromStruct(frame.ref));
    }
  }

  @override
  void sendVideoAsyncV2(
    ffi.Pointer<ffi.Void> instance,
    ffi.Pointer<NDIlibVideoFrameV2> frame,
  ) {
    sendVideoAsyncCount++;
    if (frame != ffi.nullptr) {
      sentFrames.add(NDIlibVideoFrameV2Snapshot.fromStruct(frame.ref));
    }
  }
}

/// In-memory snapshot of a captured NDI video frame for assertions in tests.
class NDIlibVideoFrameV2Snapshot {
  final int xres;
  final int yres;
  final int fourCC;
  final int frameRateN;
  final int frameRateD;
  final double pictureAspectRatio;
  final int frameFormatType;
  final int timecode;
  final int lineStrideInBytes;
  final int bufferAddress;

  const NDIlibVideoFrameV2Snapshot({
    required this.xres,
    required this.yres,
    required this.fourCC,
    required this.frameRateN,
    required this.frameRateD,
    required this.pictureAspectRatio,
    required this.frameFormatType,
    required this.timecode,
    required this.lineStrideInBytes,
    required this.bufferAddress,
  });

  factory NDIlibVideoFrameV2Snapshot.fromStruct(NDIlibVideoFrameV2 ref) {
    return NDIlibVideoFrameV2Snapshot(
      xres: ref.xres,
      yres: ref.yres,
      fourCC: ref.fourCC,
      frameRateN: ref.frameRateN,
      frameRateD: ref.frameRateD,
      pictureAspectRatio: ref.pictureAspectRatio,
      frameFormatType: ref.frameFormatType,
      timecode: ref.timecode,
      lineStrideInBytes: ref.lineStrideInBytes,
      bufferAddress: ref.pData.address,
    );
  }
}

/// Global gateway providing access to the system's [NdiNativeAdapter].
class NdiBindings {
  static NdiNativeAdapter? _overrideAdapter;

  /// Sets a test double adapter for test suites.
  static void setMockAdapter(NdiNativeAdapter? adapter) {
    _overrideAdapter = adapter;
  }

  static NdiNativeAdapter? _instance;

  /// Returns the active [NdiNativeAdapter], creating a real one if no mock is supplied.
  static NdiNativeAdapter get instance {
    if (_overrideAdapter != null) return _overrideAdapter!;
    _instance ??= RealNdiNativeAdapter();
    return _instance!;
  }
}

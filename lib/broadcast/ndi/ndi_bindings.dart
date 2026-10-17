import 'dart:ffi' as ffi;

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

/// FourCC constants for NDI video frames with Alpha channel support.
abstract final class NdiFourCC {
  static const int rgba = 0x41424752; // 'RGBA'
  static const int bgra = 0x41524742; // 'BGRA'
}

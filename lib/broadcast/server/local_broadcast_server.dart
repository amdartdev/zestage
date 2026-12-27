import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../data/services/media_storage_service.dart';
import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/verse_annotation.dart';
import '../../rendering/shaders/procedural_shader_manager.dart';
import '../broadcast_hub.dart';
import '../models/broadcast_packet.dart';
import 'web_templates/overlay_template.dart';
import 'web_templates/stage_template.dart';

/// Embedded local HTTP & WebSocket broadcast server running on port 7777.
/// Serves OBS Browser Source lower-thirds (/overlay), Stage Confidence Monitor (/stage),
/// and broadcasts real-time slide state and annotation deltas over WebSockets (/ws/live).
class LocalBroadcastServer {
  static const markdownPath = '/overlay.md';

  LocalBroadcastServer({Future<Directory> Function()? mediaDirectoryProvider})
    : _mediaDirectoryProvider =
          mediaDirectoryProvider ??
          MediaStorageService.getMediaStorageDirectory;

  final Future<Directory> Function() _mediaDirectoryProvider;

  bool _markdownEnabled = false;
  bool get isMarkdownEnabled => _markdownEnabled;
  String? _markdownSnapshot;

  bool configureMarkdown(bool enabled) {
    if (_markdownEnabled == enabled) return false;
    _markdownEnabled = enabled;
    _markdownSnapshot = null;
    return true;
  }

  void publishMarkdown(String? snapshot) {
    if (_markdownEnabled && snapshot != null) _markdownSnapshot = snapshot;
  }

  HttpServer? _server;
  final Set<WebSocketChannel> _clients = {};
  final Set<WebSocketChannel> _stageClients = {};
  LiveBroadcastPacket? _lastStageSlide;
  LiveBroadcastPacket? _lastStageTimer;
  LiveBroadcastPacket? _lastStageAlert;
  int _sequence = 0;
  LiveBroadcastPacket? _lastPacket;
  int _port = 7777;

  bool get isRunning => _server != null;
  int get port => _server?.port ?? _port;
  int get clientCount => _clients.length + _stageClients.length;
  int get stageClientCount => _stageClients.length;
  LiveBroadcastPacket? get lastPacket => _lastPacket;
  LiveBroadcastPacket? get lastStageSlide => _lastStageSlide;

  /// Starts the embedded broadcast server on the specified [port] and [address].
  Future<bool> start({int port = 7777, InternetAddress? address}) async {
    if (_server != null) return true;
    _port = port;

    final router = Router();

    // 1. WebSocket Live Stream
    void mountSocket(
      String path,
      Set<WebSocketChannel> clients,
      Iterable<LiveBroadcastPacket?> Function() initialPackets,
    ) {
      router.get(
        path,
        webSocketHandler((WebSocketChannel channel, [String? protocol]) {
          clients.add(channel);
          for (final packet in initialPackets().nonNulls) {
            channel.sink.add(packet.toJsonString());
          }
          channel.stream.listen(
            (_) {},
            onDone: () => clients.remove(channel),
            onError: (_) => clients.remove(channel),
            cancelOnError: true,
          );
        }),
      );
    }

    mountSocket('/ws/live', _clients, () => [_lastPacket]);
    mountSocket(
      '/ws/stage',
      _stageClients,
      () => [_lastStageSlide, _lastStageTimer, _lastStageAlert],
    );

    // 2. OBS Studio Lower-Third Overlay
    router.get('/overlay', (Request request) {
      return Response.ok(
        OverlayWebTemplate.html,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    });

    // 2b. Managed plate background images for the OBS overlay. Only serves
    // image files directly inside the managed media directory.
    router.get('/media/plate/<name>', (Request request, String name) async {
      try {
        final decoded = Uri.decodeComponent(name);
        if (!_isSafePlateFileName(decoded)) {
          return Response.notFound('Not found');
        }
        final contentType = _plateImageContentType(decoded);
        if (contentType == null) {
          return Response.notFound('Not found');
        }
        final directory = await _mediaDirectoryProvider();
        final root = p.normalize(directory.absolute.path);
        final candidate = p.normalize(p.join(root, decoded));
        if (!p.isWithin(root, candidate)) {
          return Response.notFound('Not found');
        }
        final file = File(candidate);
        if (!file.existsSync()) {
          return Response.notFound('Not found');
        }
        return Response.ok(
          file.openRead(),
          headers: {
            'content-type': contentType,
            'cache-control': 'no-cache',
            'content-length': '${await file.length()}',
          },
        );
      } catch (_) {
        return Response.notFound('Not found');
      }
    });

    // 2c. Bundled procedural GLSL fragment shaders converted to WebGL 1 for
    // OBS Browser Source lower-third plate backgrounds (strict preset allowlist).
    router.get('/media/shader/<presetId>', (
      Request request,
      String presetId,
    ) async {
      ShaderPreset? preset;
      for (final candidate in ShaderPreset.values) {
        if (candidate.id == presetId) {
          preset = candidate;
          break;
        }
      }
      if (preset == null) return Response.notFound('Not found');

      try {
        String rawSource;
        try {
          rawSource = await rootBundle.loadString(preset.assetPath);
        } catch (_) {
          final file = File(preset.assetPath);
          if (!file.existsSync()) return Response.notFound('Not found');
          rawSource = await file.readAsString();
        }
        final webGlSource = convertFlutterFragToWebGl(rawSource);
        return Response.ok(
          webGlSource,
          headers: {
            'content-type': 'text/plain; charset=utf-8',
            'cache-control': 'public, max-age=3600',
          },
        );
      } catch (_) {
        return Response.notFound('Not found');
      }
    });

    router.get(markdownPath, (Request request) {
      const headers = {'cache-control': 'no-store'};
      if (!_markdownEnabled) return Response(503, headers: headers);
      final snapshot = _markdownSnapshot;
      if (snapshot == null) return Response(204, headers: headers);
      return Response.ok(
        snapshot,
        headers: {...headers, 'content-type': 'text/markdown; charset=utf-8'},
      );
    });

    // 3. Stage Confidence Monitor
    router.get('/stage', (Request request) {
      return Response.ok(
        StageWebTemplate.html,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    });

    // 4. REST Status API
    router.get('/api/status', (Request request) {
      final statusMap = {
        'status': 'online',
        'server': 'Zestage Broadcast Hub',
        'port': this.port,
        'clientsConnected': clientCount,
        'sequence': _sequence,
        'currentSlide': _lastPacket?.slide?.id,
        'screenState': _lastPacket?.screenState.name ?? 'displayed',
      };
      return Response.ok(
        jsonEncode(statusMap),
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    // 5. Landing Dashboard
    router.get('/', (Request request) {
      const landingHtml = '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="UTF-8">
  <title>Zestage Broadcast Server</title>
  <style>
    body { font-family: sans-serif; background: #0B0F17; color: #F8FAFC; display: flex; flex-direction: column; align-items: center; justify-content: center; height: 100vh; margin: 0; }
    h1 { color: #4BE277; font-size: 28px; margin-bottom: 8px; }
    p { color: #94A3B8; margin-bottom: 24px; }
    .links { display: flex; gap: 16px; }
    a { padding: 12px 24px; background: #131B2A; color: #4BE277; border: 1px solid #1E293B; border-radius: 8px; text-decoration: none; font-weight: bold; transition: all 0.2s; }
    a:hover { background: #4BE277; color: #0B0F17; }
  </style>
</head>
<body>
  <h1>Zestage Broadcast Server</h1>
  <p>Local broadcast endpoints running on port 7777</p>
  <div class="links">
    <a href="/overlay" target="_blank">OBS Overlay (Transparent)</a>
    <a href="/overlay?preview=1" target="_blank">Overlay Preview (Browser Test)</a>
    <a href="/stage" target="_blank">Stage Confidence Display</a>
    <a href="/api/status" target="_blank">Status API</a>
  </div>
</body>
</html>
''';
      return Response.ok(
        landingHtml,
        headers: {'content-type': 'text/html; charset=utf-8'},
      );
    });

    final loggedHandler = logRequests()(router.call);
    FutureOr<Response> handler(Request request) =>
        request.requestedUri.path == markdownPath
        ? router.call(request)
        : loggedHandler(request);

    try {
      final bindAddress = address ?? InternetAddress.anyIPv4;
      _server = await shelf_io.serve(handler, bindAddress, port);
      _port = _server!.port;
      return true;
    } catch (e) {
      _server = null;
      return false;
    }
  }

  /// Broadcasts a full slide update packet to all connected clients.
  void broadcastSlide(
    ProjectionSlide slide,
    ScreenDisplayState state, {
    ProjectionSlide? nextSlide,
    BroadcastTypographySpec? typography,
    OutputLayoutConfig? layout,
    Map<String, dynamic>? plateShader,
    StageTimerState? timer,
    ProjectionSlide? stageSlide,
  }) {
    _sequence++;
    final packet = LiveBroadcastPacket.slideUpdate(
      sequence: _sequence,
      slide: slide.copyWith(speakerNotes: ''),
      screenState: state,
      nextSlide: nextSlide?.copyWith(speakerNotes: ''),
      typography: typography,
      layout: layout,
      plateShader: plateShader,
      timer: timer,
    );
    _lastPacket = packet;
    _sendToAll(packet.toJsonString());
    final stagePacket = LiveBroadcastPacket.slideUpdate(
      sequence: _sequence,
      slide: stageSlide ?? slide,
      screenState: ScreenDisplayState.displayed,
      nextSlide: nextSlide,
      typography: typography,
      timer: timer,
    );
    _lastStageSlide = stagePacket;
    if (timer != null) _lastStageTimer = null;
    _sendToAll(stagePacket.toJsonString(), clients: _stageClients);
  }

  /// Broadcasts an updated slide exclusively to `/ws/stage` clients (e.g.
  /// live private speaker note edits) without touching audience `/ws/live` feeds.
  void broadcastStageSlideOnly(
    ProjectionSlide stageSlide, {
    ProjectionSlide? nextSlide,
    BroadcastTypographySpec? typography,
    StageTimerState? timer,
  }) {
    _sequence++;
    final stagePacket = LiveBroadcastPacket.slideUpdate(
      sequence: _sequence,
      slide: stageSlide,
      screenState: ScreenDisplayState.displayed,
      nextSlide: nextSlide,
      typography: typography,
      timer: timer,
    );
    _lastStageSlide = stagePacket;
    _sendToAll(stagePacket.toJsonString(), clients: _stageClients);
  }

  /// Broadcasts a typography update packet to all connected clients.
  void broadcastTypography(BroadcastTypographySpec typography) {
    _sequence++;
    final packet = LiveBroadcastPacket.typographyUpdate(
      sequence: _sequence,
      typography: typography,
      screenState: _lastPacket?.screenState ?? ScreenDisplayState.displayed,
    );
    _sendToAll(packet.toJsonString());
  }

  /// Broadcasts a layout update packet to all connected clients.
  void broadcastLayout(
    OutputLayoutConfig layout, {
    Map<String, dynamic>? plateShader,
  }) {
    _sequence++;
    final packet = LiveBroadcastPacket.layoutUpdate(
      sequence: _sequence,
      layout: layout,
      plateShader: plateShader,
      screenState: _lastPacket?.screenState ?? ScreenDisplayState.displayed,
    );
    if (_lastPacket?.slide != null) {
      _lastPacket = LiveBroadcastPacket.slideUpdate(
        sequence: _sequence,
        slide: _lastPacket!.slide!,
        screenState: _lastPacket!.screenState,
        nextSlide: _lastPacket!.nextSlide,
        typography: _lastPacket!.typography,
        layout: layout,
        plateShader: plateShader,
        timer: _lastPacket!.timer,
      );
    }
    _sendToAll(packet.toJsonString());
  }

  /// Converts a Flutter Impeller `.frag` shader into a WebGL 1 fragment shader.
  static String convertFlutterFragToWebGl(String source) {
    var out = source.replaceAll('\r\n', '\n');
    out = out.replaceFirst(
      '#include <flutter/runtime_effect.glsl>',
      'precision highp float;',
    );
    out = out.replaceFirst(
      'out vec4 fragColor;',
      'vec2 FlutterFragCoord() { return vec2(gl_FragCoord.x, uResolution.y - gl_FragCoord.y); }',
    );
    out = out.replaceAll('fragColor', 'gl_FragColor');
    return out;
  }

  /// Broadcasts an ultra-compact annotation delta packet to all connected clients.
  void broadcastAnnotationDelta(
    List<VerseAnnotation> annotations,
    ScreenDisplayState state,
  ) {
    _sequence++;
    final packet = LiveBroadcastPacket.annotationDelta(
      sequence: _sequence,
      annotations: annotations,
      screenState: state,
    );
    _sendToAll(packet.toJsonString());
  }

  void broadcastStageAnnotations(List<VerseAnnotation> annotations) {
    final packet = LiveBroadcastPacket.annotationDelta(
      sequence: ++_sequence,
      annotations: annotations,
      screenState: ScreenDisplayState.displayed,
    );
    _sendToAll(packet.toJsonString(), clients: _stageClients);
  }

  /// Broadcasts a stage alert message (e.g. "Pastor: 5 mins remaining").
  void broadcastAlert(String alertMessage, ScreenDisplayState state) {
    _sequence++;
    final packet = LiveBroadcastPacket.alert(
      sequence: _sequence,
      message: alertMessage,
      screenState: state,
    );
    _lastStageAlert = packet;
    _sendToAll(packet.toJsonString(), clients: _stageClients);
  }

  /// Broadcasts a segment countdown timer update to all connected stage displays.
  void broadcastTimer(StageTimerState timer) {
    _sequence++;
    final packet = LiveBroadcastPacket.timerUpdate(
      sequence: _sequence,
      timer: timer,
      screenState: _lastPacket?.screenState ?? ScreenDisplayState.displayed,
    );
    _lastStageTimer = packet;
    _sendToAll(packet.toJsonString(), clients: _stageClients);
  }

  /// Gracefully stops the broadcast server and closes all active client channels.
  Future<void> stop() async {
    final clientList = [..._clients, ..._stageClients];
    _clients.clear();
    _stageClients.clear();
    _lastPacket = null;
    _lastStageSlide = null;
    _lastStageTimer = null;
    _lastStageAlert = null;
    for (final client in clientList) {
      try {
        await client.sink.close();
      } catch (_) {}
    }
    await _server?.close(force: true);
    _server = null;
  }

  static bool _isSafePlateFileName(String name) {
    if (name.isEmpty || name == '.' || name == '..') return false;
    if (name.contains('/') ||
        name.contains('\\') ||
        name.contains('\u0000') ||
        name.contains('..')) {
      return false;
    }
    if (p.basename(name) != name) return false;
    final lower = name.toLowerCase();
    return MediaStorageService.supportedImageExtensions.any(
      (extension) => lower.endsWith(extension),
    );
  }

  static String? _plateImageContentType(String name) {
    final extension = p.extension(name).toLowerCase();
    return switch (extension) {
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.webp' => 'image/webp',
      '.bmp' => 'image/bmp',
      '.gif' => 'image/gif',
      _ => null,
    };
  }

  void _sendToAll(String message, {Set<WebSocketChannel>? clients}) {
    final targets = clients ?? _clients;
    final deadClients = <WebSocketChannel>[];
    for (final client in List<WebSocketChannel>.from(targets)) {
      try {
        client.sink.add(message);
      } catch (_) {
        deadClients.add(client);
      }
    }
    for (final dead in deadClients) {
      targets.remove(dead);
    }
  }
}

import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/models/output_layout_config.dart';
import '../../domain/models/projection_slide.dart';
import '../../domain/models/verse_annotation.dart';
import '../broadcast_hub.dart';
import '../models/broadcast_packet.dart';
import 'web_templates/overlay_template.dart';
import 'web_templates/stage_template.dart';

/// Embedded local HTTP & WebSocket broadcast server running on port 7777.
/// Serves OBS Browser Source lower-thirds (/overlay), Stage Confidence Monitor (/stage),
/// and broadcasts real-time slide state and annotation deltas over WebSockets (/ws/live).
class LocalBroadcastServer {
  HttpServer? _server;
  final Set<WebSocketChannel> _clients = {};
  int _sequence = 0;
  LiveBroadcastPacket? _lastPacket;
  int _port = 7777;

  bool get isRunning => _server != null;
  int get port => _server?.port ?? _port;
  int get clientCount => _clients.length;
  LiveBroadcastPacket? get lastPacket => _lastPacket;

  /// Starts the embedded broadcast server on the specified [port] and [address].
  Future<bool> start({int port = 7777, InternetAddress? address}) async {
    if (_server != null) return true;
    _port = port;

    final router = Router();

    // 1. WebSocket Live Stream
    final wsHandler = webSocketHandler((WebSocketChannel channel, [String? protocol]) {
      _clients.add(channel);

      // Send immediate sync packet on connection
      if (_lastPacket != null) {
        try {
          channel.sink.add(_lastPacket!.toJsonString());
        } catch (_) {}
      }

      channel.stream.listen(
        (_) {},
        onDone: () => _clients.remove(channel),
        onError: (_) => _clients.remove(channel),
        cancelOnError: true,
      );
    });
    router.get('/ws/live', wsHandler);

    // 2. OBS Studio Lower-Third Overlay
    router.get('/overlay', (Request request) {
      return Response.ok(
        OverlayWebTemplate.html,
        headers: {'content-type': 'text/html; charset=utf-8'},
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
        'clientsConnected': _clients.length,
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

    final handler = const Pipeline()
        .addMiddleware(logRequests())
        .addHandler(router.call);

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
    StageTimerState? timer,
  }) {
    _sequence++;
    final packet = LiveBroadcastPacket.slideUpdate(
      sequence: _sequence,
      slide: slide,
      screenState: state,
      nextSlide: nextSlide,
      typography: typography,
      layout: layout,
      timer: timer,
    );
    _lastPacket = packet;
    _sendToAll(packet.toJsonString());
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
  void broadcastLayout(OutputLayoutConfig layout) {
    _sequence++;
    final packet = LiveBroadcastPacket.layoutUpdate(
      sequence: _sequence,
      layout: layout,
      screenState: _lastPacket?.screenState ?? ScreenDisplayState.displayed,
    );
    _sendToAll(packet.toJsonString());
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

  /// Broadcasts a stage alert message (e.g. "Pastor: 5 mins remaining").
  void broadcastAlert(String alertMessage, ScreenDisplayState state) {
    _sequence++;
    final packet = LiveBroadcastPacket.alert(
      sequence: _sequence,
      message: alertMessage,
      screenState: state,
    );
    _sendToAll(packet.toJsonString());
  }

  /// Broadcasts a segment countdown timer update to all connected stage displays.
  void broadcastTimer(StageTimerState timer) {
    _sequence++;
    final packet = LiveBroadcastPacket.timerUpdate(
      sequence: _sequence,
      timer: timer,
      screenState: _lastPacket?.screenState ?? ScreenDisplayState.displayed,
    );
    _lastPacket = packet;
    _sendToAll(packet.toJsonString());
  }

  /// Gracefully stops the broadcast server and closes all active client channels.
  Future<void> stop() async {
    final clientList = List<WebSocketChannel>.from(_clients);
    _clients.clear();
    for (final client in clientList) {
      try {
        await client.sink.close();
      } catch (_) {}
    }
    await _server?.close(force: true);
    _server = null;
  }

  void _sendToAll(String message) {
    final deadClients = <WebSocketChannel>[];
    for (final client in List<WebSocketChannel>.from(_clients)) {
      try {
        client.sink.add(message);
      } catch (_) {
        deadClients.add(client);
      }
    }
    for (final dead in deadClients) {
      _clients.remove(dead);
    }
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api_service.dart';
import 'token_storage.dart';

/// Nhận `gps_updated` và sự kiện sự vụ/tuyến thay thế từ kênh giám sát Admin.
class RouteMonitorSocket {
  final String baseUrl;
  final Duration reconnectDelay;
  final Future<String?> Function() readToken;
  final void Function(Map<String, dynamic> event) onEvent;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  bool _started = false;
  bool _connecting = false;
  int _generation = 0;
  bool _daTungKetNoi = false;

  RouteMonitorSocket({
    required this.onEvent,
    String? baseUrl,
    Future<String?> Function()? readToken,
    this.reconnectDelay = const Duration(seconds: 3),
  }) : baseUrl = baseUrl ?? ApiService.baseUrl,
       readToken = readToken ?? TokenStorage().read;

  void start() {
    if (_started) return;
    _started = true;
    unawaited(_connect());
  }

  Future<void> _connect() async {
    if (!_started || _connecting) return;
    _connecting = true;
    final generation = ++_generation;
    try {
      final token = await readToken();
      if (!_started || generation != _generation) {
        _connecting = false;
        return;
      }
      if (token == null || token.isEmpty) {
        _connecting = false;
        return;
      }
      final socket = await WebSocket.connect(
        _socketUri().toString(),
        headers: {HttpHeaders.authorizationHeader: 'Bearer $token'},
      );
      if (!_started || generation != _generation) {
        await socket.close();
        _connecting = false;
        return;
      }
      _socket = socket;
      _connecting = false;
      if (_daTungKetNoi) {
        onEvent(const {'type': 'reconnected'});
      }
      _daTungKetNoi = true;
      _subscription = socket.listen(
        _handleMessage,
        onDone: () => _handleSocketEnd(generation, socket),
        onError: (Object _) => _handleSocketEnd(generation, socket),
        cancelOnError: true,
      );
    } catch (_) {
      _connecting = false;
      _scheduleReconnect(generation);
    }
  }

  Uri _socketUri() {
    final base = Uri.parse(baseUrl);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '/api/quan-ly/giam-sat/ws',
    );
  }

  void _handleMessage(dynamic raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is Map) {
        onEvent(Map<String, dynamic>.from(decoded));
      }
    } on FormatException {
      // Bỏ qua khung lỗi, giữ kết nối xác thực.
    }
  }

  void _handleSocketEnd(int generation, WebSocket socket) {
    if (!_started || generation != _generation) return;
    if (socket.closeCode == 4001) {
      _started = false;
      _generation++;
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      _socket = null;
      _subscription = null;
      ApiService.onSessionExpired?.call();
      return;
    }
    _scheduleReconnect(generation);
  }

  void _scheduleReconnect(int generation) {
    if (!_started || generation != _generation || _reconnectTimer != null) {
      return;
    }
    _socket = null;
    _subscription = null;
    _reconnectTimer = Timer(reconnectDelay, () {
      _reconnectTimer = null;
      unawaited(_connect());
    });
  }

  Future<void> dispose() async {
    _started = false;
    _daTungKetNoi = false;
    _generation++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    await _socket?.close();
    _socket = null;
  }
}

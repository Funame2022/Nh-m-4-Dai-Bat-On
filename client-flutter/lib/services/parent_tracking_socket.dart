import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api_service.dart';
import 'token_storage.dart';

class ParentTrackingSocket {
  final int hocSinhId;
  final String baseUrl;
  final Duration reconnectDelay;
  final Future<String?> Function() readToken;
  final void Function(Map<String, dynamic> message) onMessage;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _reconnectTimer;
  bool _started = false;
  bool _connecting = false;
  int _generation = 0;

  ParentTrackingSocket({
    required this.hocSinhId,
    required this.onMessage,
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
      path: '/api/phu-huynh/theo-doi/ws',
      queryParameters: {'hocSinhId': '$hocSinhId'},
    );
  }

  void _handleMessage(dynamic raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is Map<String, dynamic>) onMessage(decoded);
    } on FormatException {
      // Ignore malformed frames and keep the authenticated connection alive.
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
    _generation++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    await _socket?.close();
    _socket = null;
  }
}

List<dynamic> mergeGpsUpdate(
  List<dynamic> tracking,
  Map<String, dynamic> update,
) {
  final tripId = int.tryParse(update['chuyen_di_id']?.toString() ?? '');
  final latitude = double.tryParse(update['vi_do']?.toString() ?? '');
  final longitude = double.tryParse(update['kinh_do']?.toString() ?? '');
  if (tripId == null ||
      latitude == null ||
      latitude < -90 ||
      latitude > 90 ||
      longitude == null ||
      longitude < -180 ||
      longitude > 180) {
    return tracking;
  }

  final index = tracking.indexWhere((item) {
    if (item is! Map) return false;
    return int.tryParse(item['chuyen_di_id']?.toString() ?? '') == tripId &&
        item['da_xuong_xe'] != true;
  });
  if (index < 0) return tracking;

  final next = List<dynamic>.from(tracking);
  final current = Map<String, dynamic>.from(tracking[index] as Map);
  next[index] = {
    ...current,
    'vi_do': latitude,
    'kinh_do': longitude,
    'cap_nhat_luc': update['thoi_diem'] ?? current['cap_nhat_luc'],
    'do_chinh_xac': update['do_chinh_xac'] ?? current['do_chinh_xac'],
  };
  return next;
}

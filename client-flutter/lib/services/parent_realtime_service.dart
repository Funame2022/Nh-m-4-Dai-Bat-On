import 'dart:async';
import 'dart:convert';

import 'parent_realtime_connection.dart';
import 'parent_realtime_connector.dart' as socket_connector;

export 'parent_realtime_connection.dart'
    show ParentRealtimeConnection, ParentRealtimeConnector;

class ParentRealtimeEvent {
  const ParentRealtimeEvent(this.type, this.data);

  final String type;
  final Map<String, dynamic> data;
}

class ParentRealtimeService {
  ParentRealtimeService({
    required this.hocSinhId,
    required this.baseUrl,
    required this.tokenProvider,
    ParentRealtimeConnector? connector,
    this.retryDelays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 16),
      Duration(seconds: 30),
    ],
  }) : _connector = connector ?? socket_connector.connectParentRealtimeSocket;

  final int hocSinhId;
  final String baseUrl;
  final Future<String?> Function() tokenProvider;
  final ParentRealtimeConnector _connector;
  final List<Duration> retryDelays;
  final StreamController<ParentRealtimeEvent> _events =
      StreamController<ParentRealtimeEvent>.broadcast();

  ParentRealtimeConnection? _connection;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retryTimer;
  int _soLanThuLai = 0;
  bool _dangKetNoi = false;
  bool _daDong = false;
  Future<void>? _closing;

  Stream<ParentRealtimeEvent> get events => _events.stream;

  Uri get _uri {
    final base = Uri.parse(baseUrl);
    final scheme = switch (base.scheme) {
      'http' => 'ws',
      'https' => 'wss',
      _ => throw const FormatException('Địa chỉ máy chủ không hợp lệ.'),
    };
    return base.replace(
      scheme: scheme,
      path: '/api/phu-huynh/theo-doi/ws',
      queryParameters: {'hocSinhId': '$hocSinhId'},
      fragment: '',
    );
  }

  void connect() {
    if (_daDong || _dangKetNoi || _connection != null) return;
    unawaited(_ketNoi());
  }

  Future<void> reconnect() async {
    if (_daDong) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _soLanThuLai = 0;
    final oldConnection = _connection;
    _connection = null;
    final oldSubscription = _subscription;
    _subscription = null;
    await oldSubscription?.cancel();
    await oldConnection?.close();
    connect();
  }

  Future<void> _ketNoi() async {
    if (_daDong || _dangKetNoi || _connection != null) return;
    _dangKetNoi = true;
    try {
      final token = await tokenProvider();
      if (token == null || token.trim().isEmpty) {
        throw StateError('Phiên đăng nhập không hợp lệ.');
      }
      final connection = await _connector(_uri, {
        'Authorization': 'Bearer $token',
      });
      if (_daDong) {
        await connection.close();
        return;
      }
      _connection = connection;
      _soLanThuLai = 0;
      _subscription = connection.messages.listen(
        _nhanTin,
        onError: (_, _) => _matKetNoi(connection),
        onDone: () => _matKetNoi(connection),
        cancelOnError: true,
      );
    } catch (_) {
      _datLichThuLai();
    } finally {
      _dangKetNoi = false;
    }
  }

  void _nhanTin(dynamic raw) {
    if (raw is! String) return;
    try {
      final message = jsonDecode(raw);
      if (message is! Map<String, dynamic> || message['type'] is! String) {
        return;
      }
      final rawData = message['data'];
      _events.add(
        ParentRealtimeEvent(
          message['type'] as String,
          rawData is Map<String, dynamic> ? rawData : const {},
        ),
      );
    } on FormatException {
      return;
    }
  }

  void _matKetNoi(ParentRealtimeConnection connection) {
    if (_daDong || !identical(_connection, connection)) return;
    _connection = null;
    _subscription = null;
    _datLichThuLai();
  }

  void _datLichThuLai() {
    if (_daDong || _retryTimer != null || retryDelays.isEmpty) return;
    final index = _soLanThuLai.clamp(0, retryDelays.length - 1);
    final delay = retryDelays[index];
    _soLanThuLai++;
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      connect();
    });
  }

  Future<void> close() {
    final closing = _closing;
    if (closing != null) return closing;
    if (_daDong) return Future<void>.value();
    _daDong = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    final subscription = _subscription;
    _subscription = null;
    final connection = _connection;
    _connection = null;
    return _closing = _closeResources(subscription, connection);
  }

  Future<void> _closeResources(
    StreamSubscription<dynamic>? subscription,
    ParentRealtimeConnection? connection,
  ) async {
    await subscription?.cancel();
    await connection?.close();
    await _events.close();
  }
}

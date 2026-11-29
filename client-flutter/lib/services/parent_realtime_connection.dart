import 'dart:async';

abstract interface class ParentRealtimeConnection {
  Stream<dynamic> get messages;
  Future<void> close();
}

typedef ParentRealtimeConnector = Future<ParentRealtimeConnection> Function(
  Uri uri,
  Map<String, String> headers,
);

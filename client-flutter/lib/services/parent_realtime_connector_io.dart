import 'package:web_socket_channel/io.dart';

import 'parent_realtime_connection.dart';

class _IoParentRealtimeConnection implements ParentRealtimeConnection {
  const _IoParentRealtimeConnection(this._channel);

  final IOWebSocketChannel _channel;

  @override
  Stream<dynamic> get messages => _channel.stream;

  @override
  Future<void> close() => _channel.sink.close();
}

Future<ParentRealtimeConnection> connectParentRealtimeSocket(
  Uri uri,
  Map<String, String> headers,
) async {
  final channel = IOWebSocketChannel.connect(uri, headers: headers);
  await channel.ready;
  return _IoParentRealtimeConnection(channel);
}

import 'parent_realtime_connection.dart';

Future<ParentRealtimeConnection> connectParentRealtimeSocket(
  Uri uri,
  Map<String, String> headers,
) => Future.error(
  UnsupportedError('Kết nối thời gian thực chưa hỗ trợ trên nền tảng này.'),
);

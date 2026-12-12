import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/screens/route_detail_screen.dart';

void main() {
  testWidgets('shows assigned route when no trip has been created',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RouteDetailScreen(
          hocSinhId: 11,
          hoTen: 'Phạm Gia Bảo',
          trackingList: [
            {
              'chuyen_di_id': null,
              'co_chuyen_hom_nay': false,
              'chieu': 'DON_SANG',
              'ten_tuyen': 'Tuyến 01',
              'ten_diem_dung': 'Cổng trường',
              'gio_du_kien': '07:10:00',
            },
          ],
        ),
      ),
    );

    expect(find.text('Tuyến 01'), findsOneWidget);
    expect(find.text('Cổng trường'), findsOneWidget);
    expect(find.text('Giờ đón dự kiến: 07:10:00'), findsOneWidget);
    expect(find.text('Chưa khởi tạo'), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:sound_detection/app.dart';
import 'package:sound_detection/services/audio/mock_sound_sensor_service.dart';
import 'package:sound_detection/services/database/mock_sound_repository.dart';
import 'package:sound_detection/state/app_controller.dart';

void main() {
  AppController createTestController() {
    final DateTime fixedNow = DateTime(2026, 12, 8, 10, 0);
    return AppController(
      sensorService: MockSoundSensorService(enablePeriodicAnimation: false),
      repository: MockSoundRepository(referenceNow: fixedNow),
      nowProvider: () => fixedNow,
    );
  }

  testWidgets('Hiển thị 5 màn hình chính, chỉ báo Demo và đủ 7 trạng thái tương tác', (
    WidgetTester tester,
  ) async {
    final AppController controller = createTestController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(SoundDetectionApp(controller: controller));
    await tester.pumpAndSettle();

    // --- Màn hình 1: Nhận diện âm thanh (Đang lắng nghe + chỉ báo Demo) ---
    expect(find.text('Nhận diện âm thanh'), findsOneWidget);
    expect(find.text('Demo'), findsWidgets);
    expect(find.text('ĐANG LẮNG NGHE'), findsOneWidget);
    expect(find.text('04'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);

    // Trạng thái 1: Đã tạm dừng
    await tester.tap(find.text('Tạm dừng nhận diện'));
    await tester.pumpAndSettle();
    expect(find.text('ĐÃ TẠM DỪNG'), findsOneWidget);
    expect(find.text('Tiếp tục nhận diện'), findsOneWidget);

    // Tiếp tục lắng nghe trở lại
    await tester.tap(find.text('Tiếp tục nhận diện'));
    await tester.pumpAndSettle();
    expect(find.text('ĐANG LẮNG NGHE'), findsOneWidget);

    // --- Màn hình 2: Loại âm thanh ---
    await tester.tap(find.text('Âm thanh'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn âm thanh bạn muốn theo dõi.'), findsOneWidget);
    expect(find.text('Kính vỡ'), findsOneWidget);

    // Trạng thái 2: Đang theo dõi (ẩn Kính vỡ)
    await tester.tap(find.text('Đang theo dõi'));
    await tester.pumpAndSettle();
    expect(find.text('Kính vỡ'), findsNothing);
    expect(find.text('Còi báo động'), findsOneWidget);

    // --- Màn hình 3: Cảnh báo ---
    await tester.tap(find.text('Cảnh báo'));
    await tester.pumpAndSettle();
    expect(find.text('Phát hiện mới'), findsOneWidget);
    expect(find.text('Thông báo đẩy và rung'), findsOneWidget);

    // Điều hướng chéo: bấm "Mở lịch sử sự kiện" -> chuyển sang tab Lịch sử
    await tester.tap(find.text('Mở lịch sử sự kiện'));
    await tester.pumpAndSettle();
    expect(find.text('Xem lại âm thanh đã phát hiện.'), findsOneWidget);
    expect(find.text('Trẻ khóc'), findsWidgets);

    // Trạng thái 3: Lịch sử - 7 ngày (hiện thêm nhóm Hôm qua)
    await tester.tap(find.text('7 ngày'));
    await tester.pumpAndSettle();
    expect(find.text('Hôm qua'), findsOneWidget);
    expect(find.text('18:52 · Đã gửi cảnh báo'), findsOneWidget);

    // Trạng thái 5: Lịch sử - 7 ngày · Chuông cửa (chọn qua Bottom Sheet)
    await tester.tap(find.text('Tất cả loại'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn loại âm thanh'), findsOneWidget);

    await tester.tap(find.text('Tiếng chuông hoặc gõ cửa'));
    await tester.pumpAndSettle();
    expect(find.text('Hôm qua'), findsOneWidget);
    expect(find.text('09:38 · Đã gửi cảnh báo'), findsOneWidget);
    expect(find.text('09:12 · Đã gửi cảnh báo'), findsNothing);

    // Trạng thái 4: Lịch sử - Hôm nay + Chuông cửa
    await tester.tap(find.text('Hôm nay').first);
    await tester.pumpAndSettle();
    expect(find.text('Hôm qua'), findsNothing);
    expect(find.text('09:38 · Đã gửi cảnh báo'), findsOneWidget);

    // --- Màn hình 5: Cài đặt ---
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.text('Độ nhạy nhận diện'), findsOneWidget);
    expect(find.text('Trung bình'), findsOneWidget);

    // Trạng thái 6 & 7: Độ nhạy thấp & cao thông qua Slider
    final Finder sliderFinder = find.byType(Slider);
    expect(sliderFinder, findsOneWidget);

    await controller.setSensitivityFromSlider(0);
    await tester.pumpAndSettle();
    expect(find.text('Thấp'), findsNWidgets(2));

    await controller.setSensitivityFromSlider(2);
    await tester.pumpAndSettle();
    expect(find.text('Cao'), findsNWidgets(2));
  });
}

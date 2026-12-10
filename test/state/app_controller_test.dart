import 'package:flutter_test/flutter_test.dart';
import 'package:sound_detection/models/detection_settings.dart';
import 'package:sound_detection/models/history_filter.dart';
import 'package:sound_detection/models/listening_status.dart';
import 'package:sound_detection/models/sound_event.dart';
import 'package:sound_detection/services/audio/mock_sound_sensor_service.dart';
import 'package:sound_detection/services/database/mock_sound_repository.dart';
import 'package:sound_detection/state/app_controller.dart';

void main() {
  final DateTime fixedNow = DateTime(2026, 12, 8, 10, 0);

  late MockSoundSensorService sensorService;
  late MockSoundRepository repository;
  late AppController controller;

  setUp(() async {
    sensorService = MockSoundSensorService(enablePeriodicAnimation: false);
    repository = MockSoundRepository(referenceNow: fixedNow);
    controller = AppController(
      sensorService: sensorService,
      repository: repository,
      nowProvider: () => fixedNow,
    );
    await controller.initialize();
  });

  tearDown(() {
    controller.dispose();
  });

  group('AppController - Khởi tạo & dữ liệu mẫu Figma', () {
    test('khởi tạo đúng 3 chỉ số màn hình Nghe và đánh dấu nguồn Mock', () {
      expect(controller.isInitialized, isTrue);
      expect(controller.isUsingMockData, isTrue);
      expect(controller.listeningStatus, ListeningStatus.listening);

      // Khớp Màn hình 1 Figma: 04 Loại theo dõi, 02 Phát hiện gần đây, 01 Cảnh báo mới
      expect(controller.followedCategoryCount, 4);
      expect(controller.recentEventCount, 2);
      expect(controller.recentEvents.map((e) => e.title).toList(), <String>[
        'Chuông cửa',
        'Chó sủa',
      ]);
      expect(controller.unreadAlertCount, 1);

      // Khớp Màn hình 3 Figma: Cảnh báo mới nhất là Chuông cửa 09:38
      expect(controller.latestAlertEvent?.title, 'Chuông cửa');
      expect(controller.alertMethodSummary, 'Thông báo đẩy và rung');
    });
  });

  group('AppController - Trạng thái 1: Tạm dừng & tiếp tục lắng nghe', () {
    test('chuyển đổi giữa Đang lắng nghe và Đã tạm dừng đồng bộ với cảm biến', () async {
      expect(controller.isListening, isTrue);
      expect(sensorService.status, ListeningStatus.listening);

      await controller.toggleListening();
      expect(controller.listeningStatus, ListeningStatus.paused);
      expect(controller.listeningStatus.badgeLabel, 'ĐÃ TẠM DỪNG');
      expect(controller.listeningStatus.actionButtonLabel, 'Tiếp tục nhận diện');
      expect(sensorService.status, ListeningStatus.paused);

      await controller.toggleListening();
      expect(controller.listeningStatus, ListeningStatus.listening);
      expect(controller.listeningStatus.badgeLabel, 'ĐANG LẮNG NGHE');
      expect(controller.listeningStatus.actionButtonLabel, 'Tạm dừng nhận diện');
      expect(sensorService.status, ListeningStatus.listening);
    });
  });

  group('AppController - Trạng thái 2: Bật/tắt loại âm thanh & lọc Đang theo dõi', () {
    test('lọc Tất cả / Đang theo dõi và đồng bộ số Loại theo dõi sang màn Nghe', () async {
      // Mặc định: Tất cả có 5 loại
      expect(controller.categoryFilter, SoundCategoryFilter.all);
      expect(controller.filteredCategories.length, 5);

      // Chuyển sang lọc "Đang theo dõi": còn 4 loại (ẩn Kính vỡ)
      controller.setCategoryFilter(SoundCategoryFilter.followingOnly);
      expect(controller.filteredCategories.length, 4);
      expect(
        controller.filteredCategories.any(
          (c) => c.id == MockSoundRepository.glassBreakId,
        ),
        isFalse,
      );

      // Bật thêm "Kính vỡ" -> tự đồng bộ cả Màn 1, Màn 2 và SensorService
      await controller.toggleCategory(MockSoundRepository.glassBreakId);
      expect(controller.followedCategoryCount, 5);
      expect(controller.filteredCategories.length, 5);
      expect(
        sensorService.trackedCategoryIds.contains(
          MockSoundRepository.glassBreakId,
        ),
        isTrue,
      );

      // Tắt "Chó sủa" -> giảm còn 4
      await controller.setCategoryEnabled(MockSoundRepository.dogBarkId, false);
      expect(controller.followedCategoryCount, 4);
      expect(controller.filteredCategories.length, 4);
      expect(
        sensorService.trackedCategoryIds.contains(
          MockSoundRepository.dogBarkId,
        ),
        isFalse,
      );
    });
  });

  group('AppController - Trạng thái 3, 4, 5: Lọc lịch sử theo thời gian & loại âm thanh', () {
    test('Hôm nay + Tất cả loại: hiển thị 3 sự kiện nhóm Hôm nay', () {
      expect(controller.historyFilter.timeRange, HistoryTimeRange.today);
      expect(controller.selectedHistoryCategoryLabel, 'Tất cả loại');
      expect(controller.filteredHistoryEvents.length, 3);
      expect(controller.groupedHistorySections.length, 1);
      expect(controller.groupedHistorySections.first.title, 'Hôm nay');
      expect(controller.groupedHistorySections.first.events.length, 3);
    });

    test('7 ngày + Tất cả loại: hiển thị cả nhóm Hôm nay (3) và Hôm qua (1)', () {
      controller.setHistoryTimeRange(HistoryTimeRange.sevenDays);

      expect(controller.filteredHistoryEvents.length, 4);
      expect(controller.groupedHistorySections.length, 2);
      expect(controller.groupedHistorySections[0].title, 'Hôm nay');
      expect(controller.groupedHistorySections[0].events.length, 3);
      expect(controller.groupedHistorySections[1].title, 'Hôm qua');
      expect(controller.groupedHistorySections[1].events.length, 1);
      expect(
        controller.groupedHistorySections[1].events.first.title,
        'Chuông cửa',
      );
    });

    test('Hôm nay + Chuông cửa: chỉ hiển thị 1 sự kiện Chuông cửa hôm nay', () {
      controller.setHistoryCategory(MockSoundRepository.doorbellId);

      expect(controller.selectedHistoryCategoryLabel, 'Chuông cửa');
      expect(controller.filteredHistoryEvents.length, 1);
      expect(controller.groupedHistorySections.length, 1);
      expect(controller.groupedHistorySections.first.title, 'Hôm nay');
      expect(
        controller.groupedHistorySections.first.events.first.detectedAt.hour,
        9,
      );
      expect(
        controller.groupedHistorySections.first.events.first.detectedAt.minute,
        38,
      );
    });

    test('7 ngày · Chuông cửa: hiển thị Chuông cửa ở cả Hôm nay và Hôm qua', () {
      controller.setHistoryTimeRange(HistoryTimeRange.sevenDays);
      controller.setHistoryCategory(MockSoundRepository.doorbellId);

      expect(controller.selectedHistoryCategoryLabel, 'Chuông cửa');
      expect(controller.filteredHistoryEvents.length, 2);
      expect(controller.groupedHistorySections.length, 2);
      expect(controller.groupedHistorySections[0].title, 'Hôm nay');
      expect(controller.groupedHistorySections[0].events.length, 1);
      expect(controller.groupedHistorySections[1].title, 'Hôm qua');
      expect(controller.groupedHistorySections[1].events.length, 1);

      // Xóa lọc loại từ Bottom Sheet -> quay về "Tất cả loại"
      controller.clearHistoryCategoryFilter();
      expect(controller.selectedHistoryCategoryLabel, 'Tất cả loại');
      expect(controller.filteredHistoryEvents.length, 4);
    });
  });

  group('AppController - Trạng thái 6 & 7: Cài đặt độ nhạy & cảnh báo', () {
    test('điều chỉnh 3 mức độ nhạy Thấp / Trung bình / Cao qua enum và slider', () async {
      expect(controller.settings.sensitivity, SensitivityLevel.medium);

      await controller.setSensitivityFromSlider(0);
      expect(controller.settings.sensitivity, SensitivityLevel.low);
      expect(controller.settings.sensitivity.label, 'Thấp');
      expect(sensorService.sensitivity, SensitivityLevel.low);

      await controller.setSensitivityFromSlider(2);
      expect(controller.settings.sensitivity, SensitivityLevel.high);
      expect(controller.settings.sensitivity.label, 'Cao');
      expect(sensorService.sensitivity, SensitivityLevel.high);

      await controller.setSensitivity(SensitivityLevel.medium);
      expect(controller.settings.sensitivity, SensitivityLevel.medium);
      expect(sensorService.sensitivity, SensitivityLevel.medium);
    });

    test('bật/tắt thông báo đẩy, rung, lắng nghe nền và đồng bộ sang màn Cảnh báo', () async {
      expect(controller.alertMethodSummary, 'Thông báo đẩy và rung');

      await controller.setVibrationEnabled(false);
      expect(controller.settings.vibrationEnabled, isFalse);
      expect(controller.alertMethodSummary, 'Chỉ thông báo đẩy');

      await controller.setPushNotificationEnabled(false);
      expect(controller.alertMethodSummary, 'Đã tắt thông báo và rung');

      await controller.setVibrationEnabled(true);
      expect(controller.alertMethodSummary, 'Chỉ rung');

      await controller.setBackgroundListeningEnabled(true);
      expect(controller.settings.backgroundListeningEnabled, isTrue);
      expect(sensorService.backgroundListeningEnabled, isTrue);
    });
  });

  group('AppController - Đồng bộ 5 màn hình & luồng sự kiện từ cảm biến', () {
    test('điều hướng tab chuẩn xác giữa 5 màn hình', () {
      expect(controller.currentTabIndex, AppController.tabListen);

      controller.openHistoryTab();
      expect(controller.currentTabIndex, AppController.tabHistory);

      controller.openSettingsTab();
      expect(controller.currentTabIndex, AppController.tabSettings);

      controller.openSoundTypesTab();
      expect(controller.currentTabIndex, AppController.tabSoundTypes);

      controller.setCurrentTab(AppController.tabAlerts);
      expect(controller.currentTabIndex, AppController.tabAlerts);
    });

    test('nhận sự kiện mới từ SoundSensorService khi đang lắng nghe và tự lưu vào repository', () async {
      final SoundEvent newSirenEvent = SoundEvent(
        id: 'evt_live_siren',
        categoryId: MockSoundRepository.sirenId,
        title: 'Còi báo động',
        detectedAt: DateTime(2026, 12, 8, 9, 55),
        alertSent: true,
        isUnreadAlert: true,
        accentColorValue: 0xFFD64550,
      );

      sensorService.emitMockEventForTesting(newSirenEvent);
      await Future<void>.delayed(Duration.zero);

      expect(controller.unreadAlertCount, 2);
      expect(controller.latestAlertEvent?.id, 'evt_live_siren');
      expect(controller.recentEvents.first.id, 'evt_live_siren');
      expect(controller.filteredHistoryEvents.length, 4);

      final persisted = await repository.getEvents();
      expect(persisted.first.id, 'evt_live_siren');
    });

    test('bỏ qua sự kiện đến khi đang tạm dừng hoặc khi loại âm thanh đang tắt', () async {
      // Loại "Kính vỡ" đang tắt -> bỏ qua
      sensorService.emitMockEventForTesting(
        SoundEvent(
          id: 'evt_disabled_glass',
          categoryId: MockSoundRepository.glassBreakId,
          title: 'Kính vỡ',
          detectedAt: DateTime(2026, 12, 8, 9, 56),
          alertSent: true,
          isUnreadAlert: true,
          accentColorValue: 0xFF1E8E5A,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.unreadAlertCount, 1);

      // Tạm dừng lắng nghe -> bỏ qua cả sự kiện của loại đang bật
      await controller.pauseListening();
      sensorService.emitMockEventForTesting(
        SoundEvent(
          id: 'evt_while_paused',
          categoryId: MockSoundRepository.doorbellId,
          title: 'Chuông cửa',
          detectedAt: DateTime(2026, 12, 8, 9, 57),
          alertSent: true,
          isUnreadAlert: true,
          accentColorValue: 0xFF2563EB,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.unreadAlertCount, 1);
    });
  });
}

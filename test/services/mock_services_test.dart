import 'package:flutter_test/flutter_test.dart';
import 'package:sound_detection/models/detection_settings.dart';
import 'package:sound_detection/models/listening_status.dart';
import 'package:sound_detection/models/sound_event.dart';
import 'package:sound_detection/services/audio/mock_sound_sensor_service.dart';
import 'package:sound_detection/services/database/mock_sound_repository.dart';

void main() {
  group('MockSoundRepository', () {
    final DateTime fixedNow = DateTime(2026, 12, 8, 10, 0);

    test('được đánh dấu rõ là dữ liệu Mock và khởi tạo đúng mẫu Figma', () async {
      final MockSoundRepository repository = MockSoundRepository(
        referenceNow: fixedNow,
      );

      expect(repository.isMock, isTrue);

      final categories = await repository.getCategories();
      expect(categories.length, 5);
      expect(categories.where((c) => c.isEnabled).length, 4);
      expect(
        categories.firstWhere((c) => c.id == MockSoundRepository.glassBreakId).isEnabled,
        isFalse,
      );

      final events = await repository.getEvents();
      expect(events.length, 4);
      expect(events.first.title, 'Chuông cửa');
      expect(events.first.detectedAt.hour, 9);
      expect(events.first.detectedAt.minute, 38);
      expect(events.first.isUnreadAlert, isTrue);
      expect(events.last.title, 'Chuông cửa');
      expect(events.last.detectedAt.day, 7);
      expect(events.last.detectedAt.hour, 18);
      expect(events.last.detectedAt.minute, 52);

      final settings = await repository.getSettings();
      expect(settings.sensitivity, SensitivityLevel.medium);
      expect(settings.pushNotificationEnabled, isTrue);
      expect(settings.vibrationEnabled, isTrue);
      expect(settings.backgroundListeningEnabled, isFalse);
    });

    test('cập nhật trạng thái loại âm thanh, sự kiện và cài đặt trong bộ nhớ', () async {
      final MockSoundRepository repository = MockSoundRepository(
        referenceNow: fixedNow,
      );

      await repository.updateCategoryEnabled(
        MockSoundRepository.glassBreakId,
        true,
      );
      final categories = await repository.getCategories();
      expect(categories.where((c) => c.isEnabled).length, 5);

      await repository.markAllAlertsAsRead();
      final readEvents = await repository.getEvents();
      expect(readEvents.where((e) => e.isUnreadAlert), isEmpty);

      await repository.saveSettings(
        const DetectionSettings(
          sensitivity: SensitivityLevel.high,
          pushNotificationEnabled: false,
          vibrationEnabled: true,
          backgroundListeningEnabled: true,
        ),
      );
      final updatedSettings = await repository.getSettings();
      expect(updatedSettings.sensitivity, SensitivityLevel.high);
      expect(updatedSettings.pushNotificationEnabled, isFalse);
      expect(updatedSettings.backgroundListeningEnabled, isTrue);
    });
  });

  group('MockSoundSensorService', () {
    test('phân biệt rõ isMock và chuyển đổi trạng thái start/pause', () async {
      final MockSoundSensorService service = MockSoundSensorService(
        enablePeriodicAnimation: false,
      );
      addTearDown(service.dispose);

      expect(service.isMock, isTrue);
      expect(service.status, ListeningStatus.paused);

      final Future<List<double>> nextWaveform = service.waveformStream.first;
      await service.startListening();

      expect(service.status, ListeningStatus.listening);
      final List<double> samples = await nextWaveform;
      expect(samples.length, service.barCount);
      expect(samples.every((v) => v >= 0.0 && v <= 1.0), isTrue);

      await service.pauseListening();
      expect(service.status, ListeningStatus.paused);
    });

    test('cập nhật cấu hình cảm biến và phát sự kiện kiểm thử qua eventStream', () async {
      final MockSoundSensorService service = MockSoundSensorService(
        enablePeriodicAnimation: false,
      );
      addTearDown(service.dispose);

      await service.updateSensitivity(SensitivityLevel.low);
      await service.updateBackgroundListening(true);
      await service.updateTrackedCategories(<String>{'doorbell', 'siren'});

      expect(service.sensitivity, SensitivityLevel.low);
      expect(service.backgroundListeningEnabled, isTrue);
      expect(service.trackedCategoryIds, <String>{'doorbell', 'siren'});

      final SoundEvent testEvent = SoundEvent(
        id: 'test_evt',
        categoryId: 'doorbell',
        title: 'Chuông cửa',
        detectedAt: DateTime(2026, 12, 8, 10, 5),
        alertSent: true,
        isUnreadAlert: true,
        accentColorValue: 0xFF2563EB,
      );

      final Future<SoundEvent> received = service.eventStream.first;
      service.emitMockEventForTesting(testEvent);

      expect((await received).id, 'test_evt');
    });
  });
}

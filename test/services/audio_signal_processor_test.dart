import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sound_detection/models/detection_settings.dart';
import 'package:sound_detection/models/listening_status.dart';
import 'package:sound_detection/models/sound_event.dart';
import 'package:sound_detection/services/alerts/alert_feedback_service.dart';
import 'package:sound_detection/services/audio/android_sound_sensor_service.dart';
import 'package:sound_detection/services/audio/audio_signal_processor.dart';
import 'package:sound_detection/services/audio/threshold_sound_event_detector.dart';
import 'package:sound_detection/services/database/local_sound_repository.dart';
import 'package:sound_detection/services/database/mock_sound_repository.dart';
import 'package:sound_detection/state/app_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _buildPcm16SineWave({
  required double amplitudeRatio,
  int sampleCount = 320,
}) {
  final ByteData byteData = ByteData(sampleCount * 2);
  for (int i = 0; i < sampleCount; i++) {
    final double sample =
        amplitudeRatio * math.sin(2 * math.pi * 440 * i / 16000);
    final int int16Value = (sample * 32767).round().clamp(-32768, 32767);
    byteData.setInt16(i * 2, int16Value, Endian.little);
  }
  return byteData.buffer.asUint8List();
}

class _RecordingAlertFeedbackService implements AlertFeedbackService {
  int vibrateCount = 0;
  int notificationCount = 0;
  SoundEvent? lastEvent;

  @override
  Future<bool> requestNotificationPermissionIfNeeded() async => true;

  @override
  Future<void> triggerAlert({
    required SoundEvent event,
    required bool vibrate,
    required bool showNotification,
  }) async {
    lastEvent = event;
    if (vibrate) {
      vibrateCount++;
    }
    if (showNotification) {
      notificationCount++;
    }
  }
}

void main() {
  sqfliteFfiInit();

  group('AudioSignalProcessor', () {
    test('xử lý khung im lặng trả về RMS 0, dBFS -90 và biên độ chuẩn hóa 0.0', () {
      final Uint8List silence = Uint8List(320);
      final AudioSignalMetrics metrics = AudioSignalProcessor.analyzePcm16Bytes(
        silence,
        SensitivityLevel.medium,
      );

      expect(metrics.rms, 0.0);
      expect(metrics.dbfs, AudioSignalProcessor.minDbfs);
      expect(metrics.normalizedLevel, 0.0);
      expect(metrics.exceedsSensitivityThreshold, isFalse);
    });

    test('tính dBFS và chuẩn hóa biên độ 0.0-1.0 phản ánh đúng 3 mức độ nhạy', () {
      final Uint8List midSignal = _buildPcm16SineWave(amplitudeRatio: 0.03);

      final lowMetrics = AudioSignalProcessor.analyzePcm16Bytes(
        midSignal,
        SensitivityLevel.low,
      );
      final mediumMetrics = AudioSignalProcessor.analyzePcm16Bytes(
        midSignal,
        SensitivityLevel.medium,
      );
      final highMetrics = AudioSignalProcessor.analyzePcm16Bytes(
        midSignal,
        SensitivityLevel.high,
      );

      expect(lowMetrics.dbfs, lessThan(0.0));
      expect(lowMetrics.dbfs, greaterThan(AudioSignalProcessor.minDbfs));
      expect(highMetrics.normalizedLevel, greaterThan(mediumMetrics.normalizedLevel));
      expect(mediumMetrics.normalizedLevel, greaterThan(lowMetrics.normalizedLevel));
    });

    test('WaveformRollingBuffer giữ đúng số thanh và chuẩn hóa trong 0.0..1.0', () {
      final WaveformRollingBuffer buffer = WaveformRollingBuffer(
        barCount: 29,
        smoothingFactor: 0.0,
      );

      expect(buffer.snapshot.length, 29);
      final List<double> updated = buffer.push(1.5);
      expect(updated.last, 1.0);
      expect(updated.every((v) => v >= 0.0 && v <= 1.0), isTrue);

      buffer.clear();
      expect(buffer.snapshot.every((v) => v == 0.0), isTrue);
    });
  });

  group('ThresholdSoundEventDetector (Debounce & Cooldown)', () {
    test('chỉ phát sự kiện loud_sound khi vượt ngưỡng đủ debounce và tuân thủ cooldown', () {
      final ThresholdSoundEventDetector detector = ThresholdSoundEventDetector(
        debounceDuration: const Duration(milliseconds: 120),
        cooldownDuration: const Duration(seconds: 4),
      );
      final Uint8List loudPcm = _buildPcm16SineWave(amplitudeRatio: 0.7);
      final AudioSignalMetrics loudMetrics =
          AudioSignalProcessor.analyzePcm16Bytes(
            loudPcm,
            SensitivityLevel.medium,
          );
      final DateTime t0 = DateTime(2026, 12, 10, 21, 0, 0);
      const Set<String> tracked = <String>{
        LocalSoundRepository.loudSoundCategoryId,
      };

      // Khung đầu (0ms): chưa đủ debounce -> null
      expect(
        detector.processFrame(
          pcmBytes: loudPcm,
          metrics: loudMetrics,
          waveformSnapshot: const <double>[0.8],
          sensitivity: SensitivityLevel.medium,
          trackedCategoryIds: tracked,
          timestamp: t0,
        ),
        isNull,
      );

      // Sau 150ms liên tục vượt ngưỡng -> phát sự kiện loud_sound ("Âm thanh lớn")
      final SoundEvent? firstEvent = detector.processFrame(
        pcmBytes: loudPcm,
        metrics: loudMetrics,
        waveformSnapshot: const <double>[0.8],
        sensitivity: SensitivityLevel.medium,
        trackedCategoryIds: tracked,
        timestamp: t0.add(const Duration(milliseconds: 150)),
      );
      expect(firstEvent, isNotNull);
      expect(firstEvent!.categoryId, LocalSoundRepository.loudSoundCategoryId);
      expect(firstEvent.title, 'Âm thanh lớn');
      expect(firstEvent.decibelLevel, loudMetrics.dbfs);
      expect(firstEvent.confidence, isNull);

      // Trong thời gian cooldown (2s sau) -> bị chặn chống spam
      expect(
        detector.processFrame(
          pcmBytes: loudPcm,
          metrics: loudMetrics,
          waveformSnapshot: const <double>[0.8],
          sensitivity: SensitivityLevel.medium,
          trackedCategoryIds: tracked,
          timestamp: t0.add(const Duration(seconds: 2)),
        ),
        isNull,
      );

      // Sau khi hết cooldown (>4s) + đủ debounce -> phát sự kiện thứ 2
      expect(
        detector.processFrame(
          pcmBytes: loudPcm,
          metrics: loudMetrics,
          waveformSnapshot: const <double>[0.9],
          sensitivity: SensitivityLevel.medium,
          trackedCategoryIds: tracked,
          timestamp: t0.add(const Duration(seconds: 5)),
        ),
        isNull,
      );
      final SoundEvent? secondEvent = detector.processFrame(
        pcmBytes: loudPcm,
        metrics: loudMetrics,
        waveformSnapshot: const <double>[0.9],
        sensitivity: SensitivityLevel.medium,
        trackedCategoryIds: tracked,
        timestamp: t0.add(const Duration(seconds: 5, milliseconds: 150)),
      );
      expect(secondEvent, isNotNull);
      expect(secondEvent!.categoryId, LocalSoundRepository.loudSoundCategoryId);
    });
  });

  group('AndroidSoundSensorService & Tích hợp Phương án A', () {
    test('xử lý an toàn khi người dùng từ chối quyền micrô (denied)', () async {
      final AndroidSoundSensorService service = AndroidSoundSensorService(
        requestPermission: () async => PermissionStatus.denied,
      );
      addTearDown(service.dispose);

      expect(service.isMock, isFalse);

      await service.startListening();

      expect(service.status, ListeningStatus.paused);
      expect(service.permissionState, MicrophonePermissionState.denied);
      expect(service.lastErrorMessage, isNotNull);
    });

    test('xử lý quyền bị từ chối vĩnh viễn và hỗ trợ mở cài đặt ứng dụng', () async {
      bool openedSettings = false;
      final AndroidSoundSensorService service = AndroidSoundSensorService(
        requestPermission: () async => PermissionStatus.permanentlyDenied,
        openSettings: () async {
          openedSettings = true;
          return true;
        },
      );
      final AppController controller = AppController(
        sensorService: service,
        repository: MockSoundRepository(),
      );
      addTearDown(controller.dispose);

      await controller.initialize();

      expect(controller.listeningStatus, ListeningStatus.paused);
      expect(controller.isMicrophonePermissionPermanentlyDenied, isTrue);
      expect(controller.sensorErrorMessage, isNotNull);

      final bool result = await controller.openAppPermissionSettings();
      expect(result, isTrue);
      expect(openedSettings, isTrue);
    });

    test('phát hiện âm thanh lớn từ PCM16, lưu SQLite và rung/thông báo theo cài đặt', () async {
      final StreamController<Uint8List> fakeMicStream =
          StreamController<Uint8List>();
      DateTime fakeClock = DateTime(2026, 12, 10, 21, 5, 0);
      bool stopped = false;

      final AndroidSoundSensorService sensor = AndroidSoundSensorService(
        uiEmitInterval: Duration.zero,
        requestPermission: () async => PermissionStatus.granted,
        startPcmStream: (_) async => fakeMicStream.stream,
        stopPcmStream: () async {
          stopped = true;
        },
        nowProvider: () => fakeClock,
      );
      final LocalSoundRepository repository = LocalSoundRepository(
        databaseFactory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      final _RecordingAlertFeedbackService alerts =
          _RecordingAlertFeedbackService();

      final AppController controller = AppController(
        sensorService: sensor,
        repository: repository,
        alertFeedbackService: alerts,
        nowProvider: () => fakeClock,
      );
      addTearDown(() async {
        controller.dispose();
        await fakeMicStream.close();
      });

      await controller.initialize();

      // Chỉ 1 loại đang hỗ trợ và bật là loud_sound
      expect(controller.followedCategoryCount, 1);
      // Không cho bật loại chờ AI cuối kỳ
      await controller.setCategoryEnabled('doorbell', true);
      expect(controller.followedCategoryCount, 1);

      // Đẩy 2 khung PCM16 âm thanh lớn cách nhau 150ms (đủ debounce 120ms)
      fakeMicStream.add(_buildPcm16SineWave(amplitudeRatio: 0.75));
      await Future<void>.delayed(Duration.zero);

      fakeClock = fakeClock.add(const Duration(milliseconds: 150));
      fakeMicStream.add(_buildPcm16SineWave(amplitudeRatio: 0.75));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Phải lưu vào SQLite, tăng cảnh báo & kích hoạt cả rung và thông báo
      expect(controller.recentEventCount, 1);
      expect(controller.unreadAlertCount, 1);
      expect(controller.latestAlertEvent?.categoryId, 'loud_sound');
      expect(controller.latestAlertEvent?.title, 'Âm thanh lớn');
      expect(alerts.vibrateCount, 1);
      expect(alerts.notificationCount, 1);

      // Tắt Rung -> sau cooldown phát sự kiện thứ 2 chỉ hiện thông báo, KHÔNG rung
      await controller.setVibrationEnabled(false);
      fakeClock = fakeClock.add(const Duration(seconds: 5));
      fakeMicStream.add(_buildPcm16SineWave(amplitudeRatio: 0.75));
      await Future<void>.delayed(Duration.zero);

      fakeClock = fakeClock.add(const Duration(milliseconds: 150));
      fakeMicStream.add(_buildPcm16SineWave(amplitudeRatio: 0.75));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.recentEventCount, 2);
      expect(alerts.vibrateCount, 1);
      expect(alerts.notificationCount, 2);

      // Kiểm tra dữ liệu đã ghi thật vào SQLite
      final persistedEvents = await repository.getEvents();
      expect(persistedEvents.length, 2);

      await controller.pauseListening();
      expect(stopped, isTrue);
    });
  });
}

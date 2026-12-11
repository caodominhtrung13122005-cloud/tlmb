import 'dart:async';
import 'dart:math' as math;

import '../../models/detection_settings.dart';
import '../../models/listening_status.dart';
import '../../models/sound_event.dart';
import 'sound_sensor_service.dart';

/// Bản giả lập cảm biến âm thanh CHỈ PHỤC VỤ PHÁT TRIỂN VÀ KIỂM THỬ GIAO DIỆN.
///
/// Lưu ý quan trọng:
/// - Không thu âm từ micrô thật.
/// - Không chạy xử lý tín hiệu hay mô hình AI nhận diện âm thanh thật.
/// - Chỉ sinh dải sóng âm hình họa mượt để kiểm thử trạng thái
///   "Đang lắng nghe" / "Đã tạm dừng" trên UI.
class MockSoundSensorService implements SoundSensorService {
  MockSoundSensorService({
    this.barCount = 29,
    this.tickDuration = const Duration(milliseconds: 160),
    this.enablePeriodicAnimation = true,
  }) : _currentWaveform = List<double>.unmodifiable(defaultFigmaWaveform);

  /// Mẫu sóng âm chuẩn theo hình dáng Figma (29 thanh dọc cân đối).
  static const List<double> defaultFigmaWaveform = <double>[
    0.18,
    0.34,
    0.24,
    0.48,
    0.30,
    0.62,
    0.42,
    0.78,
    0.50,
    0.36,
    0.86,
    0.58,
    0.94,
    0.66,
    1.00,
    0.72,
    0.90,
    0.52,
    0.80,
    0.44,
    0.66,
    0.32,
    0.74,
    0.48,
    0.58,
    0.36,
    0.44,
    0.26,
    0.18,
  ];

  final int barCount;
  final Duration tickDuration;

  /// Cho phép tắt timer định kỳ trong unit test nếu muốn kiểm soát chặt hơn.
  final bool enablePeriodicAnimation;

  final StreamController<List<double>> _waveformController =
      StreamController<List<double>>.broadcast();
  final StreamController<SoundEvent> _eventController =
      StreamController<SoundEvent>.broadcast();

  Timer? _timer;
  int _phase = 0;
  bool _isDisposed = false;

  ListeningStatus _status = ListeningStatus.paused;
  SensitivityLevel _sensitivity = SensitivityLevel.medium;
  bool _backgroundListeningEnabled = false;
  Set<String> _trackedCategoryIds = <String>{};
  List<double> _currentWaveform;

  @override
  bool get isMock => true;

  @override
  ListeningStatus get status => _status;

  @override
  SensitivityLevel get sensitivity => _sensitivity;

  @override
  bool get backgroundListeningEnabled => _backgroundListeningEnabled;

  @override
  Set<String> get trackedCategoryIds =>
      Set<String>.unmodifiable(_trackedCategoryIds);

  @override
  Stream<List<double>> get waveformStream => _waveformController.stream;

  @override
  Stream<SoundEvent> get eventStream => _eventController.stream;

  @override
  List<double> get currentWaveform => _currentWaveform;

  @override
  Future<void> startListening() async {
    if (_isDisposed) {
      return;
    }
    _status = ListeningStatus.listening;
    _emitMockWaveformFrame();

    if (enablePeriodicAnimation && _timer == null) {
      _timer = Timer.periodic(tickDuration, (_) {
        if (_status.isListening && !_isDisposed) {
          _emitMockWaveformFrame();
        }
      });
    }
  }

  @override
  Future<void> pauseListening() async {
    if (_isDisposed) {
      return;
    }
    _status = ListeningStatus.paused;
    _timer?.cancel();
    _timer = null;
  }

  @override
  Future<void> updateSensitivity(SensitivityLevel level) async {
    _sensitivity = level;
  }

  @override
  Future<void> updateTrackedCategories(Set<String> categoryIds) async {
    _trackedCategoryIds = Set<String>.from(categoryIds);
  }

  @override
  Future<void> updateBackgroundListening(bool enabled) async {
    _backgroundListeningEnabled = enabled;
  }

  /// Hàm hỗ trợ kiểm thử (chỉ dùng trong unit test hoặc demo UI):
  /// đẩy thử một sự kiện giả lập vào `eventStream` để kiểm tra luồng đồng bộ.
  void emitMockEventForTesting(SoundEvent event) {
    if (_isDisposed || _eventController.isClosed) {
      return;
    }
    _eventController.add(event);
  }

  void _emitMockWaveformFrame() {
    if (_isDisposed || _waveformController.isClosed) {
      return;
    }

    _phase++;
    final double sensitivityScale = switch (_sensitivity) {
      SensitivityLevel.low => 0.72,
      SensitivityLevel.medium => 0.88,
      SensitivityLevel.high => 1.0,
    };

    final List<double> frame = List<double>.generate(barCount, (int index) {
      final double base =
          defaultFigmaWaveform[index % defaultFigmaWaveform.length];
      final double wave = 0.75 + 0.25 * math.sin((_phase * 0.45) + index * 0.6);
      return (base * wave * sensitivityScale).clamp(0.14, 1.0);
    }, growable: false);

    _currentWaveform = List<double>.unmodifiable(frame);
    _waveformController.add(_currentWaveform);
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    _timer?.cancel();
    _timer = null;
    await _waveformController.close();
    await _eventController.close();
  }
}

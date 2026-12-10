import 'dart:typed_data';

import '../../models/detection_settings.dart';
import '../../models/sound_event.dart';
import '../database/local_sound_repository.dart';
import 'audio_signal_processor.dart';
import 'sound_event_detector.dart';

/// Bộ phát hiện sự kiện âm thanh vượt ngưỡng thật cho giai đoạn giữa kỳ.
///
/// Nguyên tắc trung thực:
/// - Chỉ phát sự kiện với `categoryId = 'loud_sound'` ("Âm thanh lớn") khi
///   mức tín hiệu **dBFS** vượt ngưỡng theo 3 mức độ nhạy (`Thấp`/`Trung bình`/`Cao`).
/// - Tuyệt đối KHÔNG gán nhãn giả (Chuông cửa, Trẻ khóc, Chó sủa, Còi báo động,
///   Kính vỡ) chỉ dựa trên độ lớn âm lượng.
/// - Có cơ chế **debounce** (loại bỏ xung nhiễu thoáng qua) và **cooldown**
///   (chống cảnh báo dồn dập liên tục).
class ThresholdSoundEventDetector implements SoundEventDetector {
  ThresholdSoundEventDetector({
    this.debounceDuration = const Duration(milliseconds: 120),
    this.cooldownDuration = const Duration(seconds: 4),
    this.accentColorValue = 0xFF684F9B,
  });

  final Duration debounceDuration;
  final Duration cooldownDuration;
  final int accentColorValue;

  DateTime? _exceededSince;
  DateTime? _lastTriggeredAt;

  @override
  SoundEvent? processFrame({
    required Uint8List pcmBytes,
    required AudioSignalMetrics metrics,
    required List<double> waveformSnapshot,
    required SensitivityLevel sensitivity,
    required Set<String> trackedCategoryIds,
    required DateTime timestamp,
  }) {
    if (!trackedCategoryIds.contains(
      LocalSoundRepository.loudSoundCategoryId,
    )) {
      _exceededSince = null;
      return null;
    }

    if (!metrics.exceedsSensitivityThreshold) {
      _exceededSince = null;
      return null;
    }

    // Kiểm tra cooldown chống cảnh báo lặp liên tục.
    if (_lastTriggeredAt != null &&
        timestamp.difference(_lastTriggeredAt!) < cooldownDuration) {
      return null;
    }

    // Kiểm tra debounce: tín hiệu phải duy trì vượt ngưỡng đủ lâu.
    _exceededSince ??= timestamp;
    if (timestamp.difference(_exceededSince!) < debounceDuration) {
      return null;
    }

    _lastTriggeredAt = timestamp;
    _exceededSince = null;

    return SoundEvent(
      id: 'evt_${timestamp.millisecondsSinceEpoch}',
      categoryId: LocalSoundRepository.loudSoundCategoryId,
      title: 'Âm thanh lớn',
      detectedAt: timestamp,
      alertSent: true,
      isUnreadAlert: true,
      accentColorValue: accentColorValue,
      waveformSnapshot: List<double>.unmodifiable(waveformSnapshot),
      decibelLevel: metrics.dbfs,
      confidence: null,
    );
  }

  @override
  void reset() {
    _exceededSince = null;
  }
}

import 'dart:typed_data';

import '../../models/detection_settings.dart';
import '../../models/sound_event.dart';
import 'audio_signal_processor.dart';

/// Hợp đồng bộ phát hiện / phân loại sự kiện âm thanh từ luồng PCM 16-bit (16 kHz, mono).
///
/// Thiết kế tách lớp để dễ nâng cấp:
/// - Giai đoạn giữa kỳ: dùng `ThresholdSoundEventDetector` phát hiện thật
///   `loud_sound` ("Âm thanh lớn") dựa trên dBFS + debounce + cooldown.
/// - Giai đoạn cuối kỳ: thay thế hoặc kết hợp bằng `YamnetSoundEventDetector`
///   (TFLite) nhận cùng đầu vào `pcmBytes` mà không cần sửa UI, `AppController`
///   hay `LocalSoundRepository`.
abstract class SoundEventDetector {
  /// Xử lý một khung âm thanh PCM 16-bit và trả về `SoundEvent` nếu phát hiện
  /// sự kiện hợp lệ, hoặc `null` nếu chưa đủ điều kiện.
  SoundEvent? processFrame({
    required Uint8List pcmBytes,
    required AudioSignalMetrics metrics,
    required List<double> waveformSnapshot,
    required SensitivityLevel sensitivity,
    required Set<String> trackedCategoryIds,
    required DateTime timestamp,
  });

  /// Đặt lại trạng thái debounce nội bộ (khi tạm dừng, tiếp tục hoặc đổi độ nhạy).
  void reset();
}

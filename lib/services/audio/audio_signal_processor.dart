import 'dart:math' as math;
import 'dart:typed_data';

import '../../models/detection_settings.dart';

/// Kết quả phân tích một khung tín hiệu âm thanh PCM 16-bit.
///
/// Lưu ý kỹ thuật:
/// - [dbfs] là mức tín hiệu số theo thang **dBFS** (decibels relative to full scale,
///   từ `-90.0` đến `0.0` dBFS), KHÔNG phải dB SPL (áp suất âm thanh vật lý),
///   vì micrô điện thoại chưa được hiệu chuẩn bằng máy đo chuẩn.
class AudioSignalMetrics {
  const AudioSignalMetrics({
    required this.rms,
    required this.dbfs,
    required this.normalizedLevel,
    required this.exceedsSensitivityThreshold,
  });

  /// Giá trị hiệu dụng RMS đã chuẩn hóa về khoảng `0.0` .. `1.0`.
  final double rms;

  /// Mức tín hiệu số tính theo **dBFS** (`-90.0` .. `0.0` dBFS).
  final double dbfs;

  /// Biên độ chuẩn hóa (`0.0` .. `1.0`) phục vụ hiển thị thanh sóng âm trực tiếp.
  final double normalizedLevel;

  /// Cho biết mức tín hiệu hiện tại có vượt ngưỡng theo độ nhạy đang chọn hay không.
  /// Chỉ phản ánh năng lượng tín hiệu, KHÔNG dùng để gán nhãn loại âm thanh.
  final bool exceedsSensitivityThreshold;
}

/// Bộ xử lý tín hiệu âm thanh PCM 16-bit (little-endian, mono) thuần Dart.
///
/// Tách riêng khỏi lớp phần cứng Android để dễ kiểm thử bằng unit test
/// và dễ ghép nối thêm bộ phân loại AI ở giai đoạn cuối kỳ.
class AudioSignalProcessor {
  AudioSignalProcessor._();

  /// Ngưỡng sàn dBFS khi tín hiệu gần như im lặng hoàn toàn.
  static const double minDbfs = -90.0;

  /// Mức trần tham chiếu dBFS tương ứng biên độ hiển thị tối đa (1.0).
  static const double ceilingDbfs = -6.0;

  /// Ngưỡng sàn dBFS hiển thị tương ứng với 3 mức độ nhạy:
  /// - Thấp: lọc tiếng nền mạnh hơn (chỉ nổi rõ khi âm thanh khá lớn).
  /// - Trung bình: cân bằng cho môi trường sinh hoạt.
  /// - Cao: nhạy hơn với âm thanh nhỏ xung quanh.
  static double floorDbfsFor(SensitivityLevel sensitivity) {
    return switch (sensitivity) {
      SensitivityLevel.low => -52.0,
      SensitivityLevel.medium => -64.0,
      SensitivityLevel.high => -76.0,
    };
  }

  /// Ngưỡng dBFS tham chiếu để đánh dấu tín hiệu vượt mức theo từng độ nhạy.
  static double thresholdDbfsFor(SensitivityLevel sensitivity) {
    return switch (sensitivity) {
      SensitivityLevel.low => -24.0,
      SensitivityLevel.medium => -36.0,
      SensitivityLevel.high => -48.0,
    };
  }

  /// Phân tích một khung byte PCM 16-bit (signed, little-endian) thành
  /// RMS, dBFS và biên độ chuẩn hóa `0.0` .. `1.0`.
  static AudioSignalMetrics analyzePcm16Bytes(
    Uint8List pcmBytes,
    SensitivityLevel sensitivity,
  ) {
    final int sampleCount = pcmBytes.length ~/ 2;
    if (sampleCount <= 0) {
      return const AudioSignalMetrics(
        rms: 0.0,
        dbfs: minDbfs,
        normalizedLevel: 0.0,
        exceedsSensitivityThreshold: false,
      );
    }

    final ByteData data = ByteData.sublistView(pcmBytes);
    double sumSquares = 0.0;

    for (int i = 0; i < sampleCount; i++) {
      final int rawSample = data.getInt16(i * 2, Endian.little);
      final double normalizedSample = rawSample / 32768.0;
      sumSquares += normalizedSample * normalizedSample;
    }

    final double rms = math.sqrt(sumSquares / sampleCount).clamp(0.0, 1.0);
    final double dbfs = rmsToDbfs(rms);
    final double normalizedLevel = normalizeDbfs(dbfs, sensitivity);
    final bool exceeds = dbfs >= thresholdDbfsFor(sensitivity);

    return AudioSignalMetrics(
      rms: rms,
      dbfs: dbfs,
      normalizedLevel: normalizedLevel,
      exceedsSensitivityThreshold: exceeds,
    );
  }

  /// Quy đổi giá trị RMS (`0.0` .. `1.0`) sang **dBFS** (`-90.0` .. `0.0`).
  static double rmsToDbfs(double rms) {
    if (rms <= 1e-6) {
      return minDbfs;
    }
    final double rawDbfs = 20.0 * (math.log(rms) / math.ln10);
    return rawDbfs.clamp(minDbfs, 0.0);
  }

  /// Chuẩn hóa mức **dBFS** về khoảng `0.0` .. `1.0` dựa theo độ nhạy đang chọn.
  static double normalizeDbfs(double dbfs, SensitivityLevel sensitivity) {
    final double floor = floorDbfsFor(sensitivity);
    if (dbfs <= floor) {
      return 0.0;
    }
    if (dbfs >= ceilingDbfs) {
      return 1.0;
    }
    final double linear = (dbfs - floor) / (ceilingDbfs - floor);
    return math.pow(linear, 0.85).toDouble().clamp(0.0, 1.0);
  }
}

/// Bộ đệm trượt (rolling buffer) lưu dải thanh sóng âm chuẩn hóa (`0.0` .. `1.0`)
/// theo thời gian thực để vẽ lên `WaveformVisualizer`.
class WaveformRollingBuffer {
  WaveformRollingBuffer({this.barCount = 29, this.smoothingFactor = 0.35})
    : assert(barCount > 0),
      _bars = List<double>.filled(barCount, 0.0, growable: false);

  final int barCount;
  final double smoothingFactor;
  final List<double> _bars;
  double _smoothedValue = 0.0;

  List<double> get snapshot => List<double>.unmodifiable(_bars);

  /// Đẩy một mẫu biên độ mới (`0.0` .. `1.0`) vào cuối dải sóng và dịch trái.
  List<double> push(double rawNormalizedLevel) {
    final double clamped = rawNormalizedLevel.clamp(0.0, 1.0);
    _smoothedValue =
        (_smoothedValue * smoothingFactor) +
        (clamped * (1.0 - smoothingFactor));

    for (int i = 0; i < barCount - 1; i++) {
      _bars[i] = _bars[i + 1];
    }
    _bars[barCount - 1] = _smoothedValue.clamp(0.0, 1.0);
    return snapshot;
  }

  /// Đưa toàn bộ thanh sóng âm về mức nền 0.0.
  void clear() {
    _smoothedValue = 0.0;
    for (int i = 0; i < barCount; i++) {
      _bars[i] = 0.0;
    }
  }
}

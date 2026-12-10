/// Model đại diện cho một sự kiện âm thanh được ghi nhận.
/// Dùng chung giữa UI (màn Nghe, Cảnh báo, Lịch sử) và lớp cảm biến / database của Đạt.
class SoundEvent {
  const SoundEvent({
    required this.id,
    required this.categoryId,
    required this.title,
    required this.detectedAt,
    required this.alertSent,
    required this.accentColorValue,
    this.isUnreadAlert = false,
    this.waveformSnapshot = const <double>[],
    this.decibelLevel,
    this.confidence,
  });

  final String id;
  final String categoryId;
  final String title;
  final DateTime detectedAt;
  final bool alertSent;
  final int accentColorValue;
  final bool isUnreadAlert;

  /// Mẫu biên độ sóng âm (0.0 -> 1.0) hiển thị trên thẻ Cảnh báo.
  final List<double> waveformSnapshot;

  /// Chừa sẵn cho phần cảm biến âm thanh thật (dB) của Đạt.
  final double? decibelLevel;

  /// Chừa sẵn cho độ tin cậy mô hình nhận diện ở giai đoạn cuối kỳ (0.0 -> 1.0).
  final double? confidence;

  SoundEvent copyWith({
    String? id,
    String? categoryId,
    String? title,
    DateTime? detectedAt,
    bool? alertSent,
    int? accentColorValue,
    bool? isUnreadAlert,
    List<double>? waveformSnapshot,
    double? decibelLevel,
    double? confidence,
  }) {
    return SoundEvent(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      title: title ?? this.title,
      detectedAt: detectedAt ?? this.detectedAt,
      alertSent: alertSent ?? this.alertSent,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      isUnreadAlert: isUnreadAlert ?? this.isUnreadAlert,
      waveformSnapshot: waveformSnapshot ?? this.waveformSnapshot,
      decibelLevel: decibelLevel ?? this.decibelLevel,
      confidence: confidence ?? this.confidence,
    );
  }
}

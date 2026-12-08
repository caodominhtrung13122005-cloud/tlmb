/// 3 mức độ nhạy nhận diện theo thiết kế Figma (Thấp / Trung bình / Cao).
enum SensitivityLevel {
  low,
  medium,
  high;

  String get label => switch (this) {
    SensitivityLevel.low => 'Thấp',
    SensitivityLevel.medium => 'Trung bình',
    SensitivityLevel.high => 'Cao',
  };

  double get sliderValue => switch (this) {
    SensitivityLevel.low => 0,
    SensitivityLevel.medium => 1,
    SensitivityLevel.high => 2,
  };

  static SensitivityLevel fromSliderValue(double value) {
    final int rounded = value.round().clamp(0, 2);
    return SensitivityLevel.values[rounded];
  }
}

/// Model cấu hình của màn hình Cài đặt.
class DetectionSettings {
  const DetectionSettings({
    this.sensitivity = SensitivityLevel.medium,
    this.pushNotificationEnabled = true,
    this.vibrationEnabled = true,
    this.backgroundListeningEnabled = false,
  });

  final SensitivityLevel sensitivity;
  final bool pushNotificationEnabled;
  final bool vibrationEnabled;
  final bool backgroundListeningEnabled;

  /// Mô tả cách nhận cảnh báo hiển thị đồng bộ trên màn hình Cảnh báo.
  String get alertMethodSummary {
    if (pushNotificationEnabled && vibrationEnabled) {
      return 'Thông báo đẩy và rung';
    }
    if (pushNotificationEnabled) {
      return 'Chỉ thông báo đẩy';
    }
    if (vibrationEnabled) {
      return 'Chỉ rung';
    }
    return 'Đã tắt thông báo và rung';
  }

  DetectionSettings copyWith({
    SensitivityLevel? sensitivity,
    bool? pushNotificationEnabled,
    bool? vibrationEnabled,
    bool? backgroundListeningEnabled,
  }) {
    return DetectionSettings(
      sensitivity: sensitivity ?? this.sensitivity,
      pushNotificationEnabled:
          pushNotificationEnabled ?? this.pushNotificationEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      backgroundListeningEnabled:
          backgroundListeningEnabled ?? this.backgroundListeningEnabled,
    );
  }
}

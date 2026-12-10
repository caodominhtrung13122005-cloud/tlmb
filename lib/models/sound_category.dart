/// Model đại diện cho một loại âm thanh trong danh sách theo dõi (màn hình Loại âm thanh).
class SoundCategory {
  const SoundCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.isEnabled,
    required this.accentColorValue,
    this.isSupported = true,
  });

  final String id;
  final String name;
  final String description;
  final bool isEnabled;

  /// Mã màu ARGB (ví dụ 0xFF2563EB) dùng để phân biệt nhóm âm thanh trên UI
  /// và dễ dàng lưu trữ trong database.
  final int accentColorValue;

  /// Cho biết loại âm thanh này đã được bộ phát hiện hiện tại hỗ trợ hay chưa.
  /// - `true`: Đang được nhận diện thật (giai đoạn giữa kỳ: `loud_sound`).
  /// - `false`: Giữ sẵn cho mô hình AI (YAMNet/TFLite) ở giai đoạn cuối kỳ.
  final bool isSupported;

  SoundCategory copyWith({
    String? id,
    String? name,
    String? description,
    bool? isEnabled,
    int? accentColorValue,
    bool? isSupported,
  }) {
    return SoundCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      isEnabled: isEnabled ?? this.isEnabled,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      isSupported: isSupported ?? this.isSupported,
    );
  }
}

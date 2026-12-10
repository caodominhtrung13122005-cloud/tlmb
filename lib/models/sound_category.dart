/// Model đại diện cho một loại âm thanh cần theo dõi (màn hình Loại âm thanh).
class SoundCategory {
  const SoundCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.isEnabled,
    required this.accentColorValue,
  });

  final String id;
  final String name;
  final String description;
  final bool isEnabled;

  /// Mã màu ARGB (ví dụ 0xFF2563EB) dùng để phân biệt nhóm âm thanh trên UI
  /// và dễ dàng lưu trữ trong database sau này.
  final int accentColorValue;

  SoundCategory copyWith({
    String? id,
    String? name,
    String? description,
    bool? isEnabled,
    int? accentColorValue,
  }) {
    return SoundCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      isEnabled: isEnabled ?? this.isEnabled,
      accentColorValue: accentColorValue ?? this.accentColorValue,
    );
  }
}

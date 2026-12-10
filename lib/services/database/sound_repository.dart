import '../../models/detection_settings.dart';
import '../../models/sound_category.dart';
import '../../models/sound_event.dart';

/// Hợp đồng (interface) cho lớp lưu trữ dữ liệu (Database).
///
/// Thành viên Đạt sẽ triển khai class thật (ví dụ `SqliteSoundRepository`,
/// `DriftSoundRepository` hoặc `HiveSoundRepository`) implement interface này
/// để lưu bền vững danh mục âm thanh, lịch sử sự kiện và cài đặt trên Android.
abstract class SoundRepository {
  /// Phân biệt rõ kho dữ liệu giả lập (Mock) với database thật.
  /// - `true`: Dữ liệu mẫu trong bộ nhớ RAM để phát triển & kiểm thử UI.
  /// - `false`: Dữ liệu đọc/ghi từ database thật.
  bool get isMock;

  /// Lấy danh sách các loại âm thanh hỗ trợ theo dõi.
  Future<List<SoundCategory>> getCategories();

  /// Cập nhật trạng thái bật/tắt theo dõi của một loại âm thanh.
  Future<void> updateCategoryEnabled(String categoryId, bool isEnabled);

  /// Lấy danh sách lịch sử sự kiện âm thanh (sắp xếp mới nhất trước).
  Future<List<SoundEvent>> getEvents();

  /// Lưu một sự kiện âm thanh mới vào database.
  Future<void> saveEvent(SoundEvent event);

  /// Đánh dấu một cảnh báo đã được xem.
  Future<void> markAlertAsRead(String eventId);

  /// Đánh dấu toàn bộ cảnh báo là đã xem.
  Future<void> markAllAlertsAsRead();

  /// Xóa toàn bộ lịch sử sự kiện (hỗ trợ quản lý dữ liệu khi cần).
  Future<void> clearEvents();

  /// Đọc cấu hình hiện tại của ứng dụng (độ nhạy, thông báo, rung, lắng nghe nền).
  Future<DetectionSettings> getSettings();

  /// Lưu cấu hình ứng dụng.
  Future<void> saveSettings(DetectionSettings settings);
}

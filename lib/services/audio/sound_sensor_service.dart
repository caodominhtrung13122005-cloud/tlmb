import '../../models/detection_settings.dart';
import '../../models/listening_status.dart';
import '../../models/sound_event.dart';

/// Hợp đồng (interface) cho lớp cảm biến âm thanh & xử lý tín hiệu.
///
/// Thành viên Đạt sẽ triển khai class thật (ví dụ `AndroidSoundSensorService`)
/// kế thừa/implement interface này để đọc micrô Android, tính mức âm thanh (dB),
/// trích xuất biên độ sóng âm và phát sự kiện âm thanh khi phát hiện.
///
/// Toàn bộ UI và `AppController` chỉ phụ thuộc vào interface này,
/// không phụ thuộc trực tiếp vào bản Mock hay thư viện phần cứng cụ thể.
abstract class SoundSensorService {
  /// Phân biệt rõ dữ liệu giả lập (Mock) với cảm biến âm thanh thật.
  /// - `true`: Chỉ dùng cho phát triển & kiểm thử UI (không phải nhận diện thật).
  /// - `false`: Dữ liệu từ cảm biến micrô / bộ xử lý tín hiệu thật.
  bool get isMock;

  /// Trạng thái lắng nghe hiện tại (`listening` hoặc `paused`).
  ListeningStatus get status;

  /// Độ nhạy nhận diện đang áp dụng cho cảm biến.
  SensitivityLevel get sensitivity;

  /// Có đang bật lắng nghe nền hay không.
  bool get backgroundListeningEnabled;

  /// Danh sách mã loại âm thanh đang được người dùng bật theo dõi.
  Set<String> get trackedCategoryIds;

  /// Luồng biên độ sóng âm chuẩn hóa (mỗi phần tử từ `0.0` đến `1.0`)
  /// để UI vẽ thanh sóng âm trực tiếp trên màn hình Nghe.
  Stream<List<double>> get waveformStream;

  /// Luồng sự kiện âm thanh được phát hiện.
  /// Khi Đạt nối bộ xử lý tín hiệu thật, mỗi lần phát hiện âm thanh đạt ngưỡng
  /// chỉ cần đẩy `SoundEvent` vào stream này để `AppController` tự lưu và cập nhật UI.
  Stream<SoundEvent> get eventStream;

  /// Khung sóng âm hiện tại (dùng để hiển thị ngay khi mở màn hình hoặc khi tạm dừng).
  List<double> get currentWaveform;

  /// Bắt đầu (hoặc tiếp tục) thu âm và theo dõi âm thanh.
  Future<void> startListening();

  /// Tạm dừng thu âm (giữ trạng thái tạm dừng, không phát sóng âm mới).
  Future<void> pauseListening();

  /// Cập nhật độ nhạy nhận diện (`Thấp` / `Trung bình` / `Cao`).
  Future<void> updateSensitivity(SensitivityLevel level);

  /// Cập nhật danh sách loại âm thanh đang được bật theo dõi.
  Future<void> updateTrackedCategories(Set<String> categoryIds);

  /// Cập nhật chế độ lắng nghe nền (khi người dùng thoát màn hình).
  Future<void> updateBackgroundListening(bool enabled);

  /// Giải phóng tài nguyên (micrô, timer, stream) khi đóng ứng dụng.
  Future<void> dispose();
}

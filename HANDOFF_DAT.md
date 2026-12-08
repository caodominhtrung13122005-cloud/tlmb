# Hướng dẫn tích hợp Cảm biến âm thanh & Database (Dành cho Đạt)

Tài liệu này mô tả các điểm nối (**interface / contract**) đã được chuẩn bị sẵn trong project `sound_detection` để thành viên **Đạt** triển khai phần **cảm biến âm thanh (micrô + xử lý tín hiệu)** và **database** độc lập, không cần chỉnh sửa code giao diện (`screens/`, `widgets/`) hay lớp điều phối (`AppController`).

---

## 1. Tổng quan kiến trúc tách lớp

```text
UI (5 màn hình + widgets)
        │
        ▼
AppController (lib/state/app_controller.dart)  ← ChangeNotifier
        │
        ├──► SoundSensorService (interface)
        │       ├── MockSoundSensorService       [Giữa kỳ: dữ liệu mẫu cho UI/test]
        │       └── AndroidSoundSensorService    [Đạt triển khai: cảm biến thật]
        │
        └──► SoundRepository (interface)
                ├── MockSoundRepository          [Giữa kỳ: dữ liệu mẫu RAM]
                └── LocalSoundRepository         [Đạt triển khai: database thật]
```

### Quy ước phân biệt dữ liệu Mock và dữ liệu thật
- Cả 2 interface đều có thuộc tính `bool get isMock;`.
- Bản giả lập (`MockSoundSensorService`, `MockSoundRepository`) luôn trả `isMock => true` và **chỉ dùng để phát triển/kiểm thử UI**, không phải kết quả nhận diện âm thanh thật.
- Khi Đạt triển khai bản cảm biến thật và database thật, đặt `isMock => false`.

---

## 2. Quy ước ID loại âm thanh & Models dùng chung

Tất cả model nằm trong `lib/models/` (thuần Dart, không phụ thuộc widget Flutter để dễ map sang SQLite/JSON/Hive):

| Model | File | Mục đích |
|---|---|---|
| `ListeningStatus` | `lib/models/listening_status.dart` | Trạng thái `listening` / `paused` |
| `SoundCategory` | `lib/models/sound_category.dart` | Loại âm thanh theo dõi (`id`, `name`, `description`, `isEnabled`, `accentColorValue`) |
| `SoundEvent` | `lib/models/sound_event.dart` | Sự kiện phát hiện (`id`, `categoryId`, `title`, `detectedAt`, `alertSent`, `isUnreadAlert`, `accentColorValue`, `waveformSnapshot`, `decibelLevel`, `confidence`) |
| `DetectionSettings` | `lib/models/detection_settings.dart` | Cài đặt (`sensitivity`: `low`/`medium`/`high`, `pushNotificationEnabled`, `vibrationEnabled`, `backgroundListeningEnabled`) |
| `HistoryFilter` | `lib/models/history_filter.dart` | Bộ lọc màn hình Loại âm thanh và Lịch sử |

### 5 mã `categoryId` chuẩn dùng chung giữa UI – Cảm biến – Database
| `categoryId` | Tên hiển thị | Màu nhấn (`accentColorValue`) |
|---|---|---|
| `doorbell` | Chuông cửa | `0xFF2563EB` |
| `baby_cry` | Trẻ khóc | `0xFF684F9B` |
| `dog_bark` | Chó sủa | `0xFFC97A2B` |
| `siren` | Còi báo động | `0xFFD64550` |
| `glass_break` | Kính vỡ | `0xFF1E8E5A` |

---

## 3. Phần A — Tích hợp Cảm biến âm thanh (`SoundSensorService`)

### Bước 1: Tạo class triển khai mới
Tạo file mới tại: `lib/services/audio/android_sound_sensor_service.dart` và `implements SoundSensorService` (xem contract ở `lib/services/audio/sound_sensor_service.dart`).

### Bước 2: Quy định đầu vào / đầu ra cần đáp ứng
- `bool get isMock => false;`
- `startListening()`:
  - Kiểm tra & xin quyền micrô Android (`RECORD_AUDIO`).
  - Bắt đầu mở luồng thu âm / đọc biên độ âm thanh.
  - Cập nhật `status` thành `ListeningStatus.listening`.
- `pauseListening()`:
  - Dừng thu âm / giải phóng phiên đọc micrô tạm thời.
  - Cập nhật `status` thành `ListeningStatus.paused`.
- `waveformStream` (`Stream<List<double>>`):
  - Phát danh sách biên độ chuẩn hóa trong khoảng `0.0` đến `1.0` (nên gửi khoảng 25–30 phần tử/khung, tần suất ~6–10 khung/giây) để UI vẽ sóng âm trực tiếp mượt mà.
- `eventStream` (`Stream<SoundEvent>`):
  - Khi bộ xử lý tín hiệu (hoặc mô hình AI cuối kỳ) phát hiện một sự kiện âm thanh thuộc `trackedCategoryIds`, tạo `SoundEvent` (kèm `decibelLevel`, `waveformSnapshot`, `isUnreadAlert: true`, `alertSent`) rồi đẩy vào `eventStream`.
  - `AppController` đã tự lắng nghe stream này, tự gọi `SoundRepository.saveEvent(event)` và tự cập nhật cả 3 màn hình: **Nghe**, **Cảnh báo**, **Lịch sử**.
- `updateSensitivity(SensitivityLevel level)`:
  - Điều chỉnh ngưỡng dB / độ nhạy tương ứng với 3 mức `low` (Thấp), `medium` (Trung bình), `high` (Cao).
- `updateTrackedCategories(Set<String> categoryIds)`:
  - Cập nhật danh sách loại âm thanh đang được người dùng bật theo dõi.
- `updateBackgroundListening(bool enabled)`:
  - Bật/tắt chế độ lắng nghe nền (nếu cần Foreground Service trên Android).
- `dispose()`:
  - Đóng micrô, hủy timer và đóng các `StreamController`.

### Bước 3: Quyền Android cần bổ sung khi triển khai thật
Khi Đạt thêm thư viện thu âm/cảm biến, bổ sung vào `android/app/src/main/AndroidManifest.xml`:
- `android.permission.RECORD_AUDIO` (bắt buộc để đọc micrô).
- `android.permission.VIBRATE` (khi bật rung cảnh báo).
- `android.permission.POST_NOTIFICATIONS` (Android 13+ cho thông báo đẩy).
- `android.permission.FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_MICROPHONE` (nếu bật lắng nghe nền).

---

## 4. Phần B — Tích hợp Database (`SoundRepository`)

### Bước 1: Tạo class triển khai mới
Tạo file mới tại: `lib/services/database/local_sound_repository.dart` và `implements SoundRepository` (xem contract ở `lib/services/database/sound_repository.dart`).

### Bước 2: Các phương thức cần triển khai
- `bool get isMock => false;`
- **Danh mục loại âm thanh:**
  - `getCategories()`: Trả về danh sách 5 loại âm thanh từ DB (nếu DB mới tạo lần đầu, seed sẵn 5 loại chuẩn ở bảng mục 2).
  - `updateCategoryEnabled(categoryId, isEnabled)`: Cập nhật cột `is_enabled`.
- **Lịch sử sự kiện:**
  - `getEvents()`: Trả về danh sách `SoundEvent` sắp xếp theo `detected_at DESC` (mới nhất trước).
  - `saveEvent(event)`: Ghi thêm 1 bản ghi sự kiện mới.
  - `markAlertAsRead(eventId)` & `markAllAlertsAsRead()`: Cập nhật cột `is_unread_alert = 0`.
  - `clearEvents()`: Xóa toàn bộ lịch sử nếu cần.
- **Cài đặt ứng dụng:**
  - `getSettings()` & `saveSettings(settings)`: Lưu 4 trường (`sensitivity`, `pushNotificationEnabled`, `vibrationEnabled`, `backgroundListeningEnabled`) vào bảng `settings` hoặc `SharedPreferences`.

### Gợi ý cấu trúc bảng SQLite (nếu dùng `sqflite`)
1. `sound_categories(id TEXT PRIMARY KEY, name TEXT, description TEXT, is_enabled INTEGER, accent_color INTEGER)`
2. `sound_events(id TEXT PRIMARY KEY, category_id TEXT, title TEXT, detected_at INTEGER, alert_sent INTEGER, is_unread_alert INTEGER, accent_color INTEGER, waveform_json TEXT, decibel_level REAL, confidence REAL)`
3. `detection_settings(id INTEGER PRIMARY KEY, sensitivity TEXT, push_enabled INTEGER, vibration_enabled INTEGER, background_listening INTEGER)`

---

## 5. Cách cắm bản thật vào ứng dụng (Không sửa code UI)

Sau khi Đạt hoàn thiện `AndroidSoundSensorService` và `LocalSoundRepository`, chỉ cần thay 2 dòng khởi tạo service truyền vào `AppController` (ở điểm khởi chạy app):

```dart
// Giai đoạn giữa kỳ (Mock để phát triển & kiểm thử UI):
final controller = AppController(
  sensorService: MockSoundSensorService(),
  repository: MockSoundRepository(),
);

// Sau khi Đạt hoàn thiện tích hợp thật:
final controller = AppController(
  sensorService: AndroidSoundSensorService(),
  repository: LocalSoundRepository(),
);
```

Toàn bộ 5 màn hình, 7 trạng thái tương tác và bộ lọc lịch sử sẽ hoạt động trực tiếp với cảm biến và database thật mà không cần sửa code UI.

---

## 6. Checklist kiểm tra trước khi ghép nhánh

- [ ] `AndroidSoundSensorService.isMock == false` và `LocalSoundRepository.isMock == false`.
- [ ] `flutter analyze` không có lỗi hoặc cảnh báo mới.
- [ ] `flutter test` vượt qua toàn bộ unit test hiện có.
- [ ] Đã kiểm tra đóng/mở ứng dụng vẫn giữ lại cấu hình độ nhạy, trạng thái bật/tắt loại âm thanh và lịch sử sự kiện từ database thật.
- [ ] Đã kiểm tra nút **Tạm dừng nhận diện** / **Tiếp tục nhận diện** dừng và mở lại micrô đúng trạng thái.

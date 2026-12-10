import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/detection_settings.dart';
import '../models/history_filter.dart';
import '../models/listening_status.dart';
import '../models/sound_category.dart';
import '../models/sound_event.dart';
import '../services/alerts/alert_feedback_service.dart';
import '../services/audio/android_sound_sensor_service.dart';
import '../services/audio/sound_sensor_service.dart';
import '../services/database/local_sound_repository.dart';
import '../services/database/sound_repository.dart';

/// Nhóm sự kiện theo ngày cho màn hình Lịch sử (ví dụ: "Hôm nay", "Hôm qua").
class HistorySection {
  const HistorySection({required this.title, required this.events});

  final String title;
  final List<SoundEvent> events;
}

/// Controller trung tâm sử dụng `ChangeNotifier` để đồng bộ trạng thái
/// giữa 5 màn hình chính và 7 trạng thái tương tác.
///
/// Controller chỉ giao tiếp qua 2 interface:
/// - `SoundSensorService` (cảm biến âm thanh / xử lý tín hiệu của Đạt)
/// - `SoundRepository` (database của Đạt)
class AppController extends ChangeNotifier {
  AppController({
    required this.sensorService,
    required this.repository,
    this.alertFeedbackService = const NoopAlertFeedbackService(),
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now,
       _waveformSamples = List<double>.unmodifiable(
         sensorService.currentWaveform,
       );

  static const int tabListen = 0;
  static const int tabSoundTypes = 1;
  static const int tabAlerts = 2;
  static const int tabHistory = 3;
  static const int tabSettings = 4;

  final SoundSensorService sensorService;
  final SoundRepository repository;
  final AlertFeedbackService alertFeedbackService;
  final DateTime Function() _nowProvider;

  StreamSubscription<List<double>>? _waveformSubscription;
  StreamSubscription<SoundEvent>? _eventSubscription;

  bool _isInitialized = false;
  bool _isDisposed = false;

  int _currentTabIndex = tabListen;
  ListeningStatus _listeningStatus = ListeningStatus.listening;
  List<double> _waveformSamples;

  List<SoundCategory> _categories = <SoundCategory>[];
  List<SoundEvent> _events = <SoundEvent>[];
  DetectionSettings _settings = const DetectionSettings();

  SoundCategoryFilter _categoryFilter = SoundCategoryFilter.all;
  HistoryFilter _historyFilter = const HistoryFilter();

  // --- Thông tin nguồn dữ liệu (phân biệt rõ Mock vs thật) ---

  bool get isInitialized => _isInitialized;
  bool get isUsingMockSensor => sensorService.isMock;
  bool get isUsingMockDatabase => repository.isMock;
  bool get isUsingMockData => isUsingMockSensor || isUsingMockDatabase;

  /// Mức tín hiệu tức thời tính theo **dBFS** từ micrô thật (`null` ở chế độ Mock
  /// hoặc khi micrô đang tạm dừng). Không phải dB SPL.
  double? get currentSignalDbfs {
    final SoundSensorService service = sensorService;
    if (service is AndroidSoundSensorService) {
      return service.currentSignalDbfs;
    }
    return null;
  }

  /// Thông báo lỗi/quyền micrô từ cảm biến thật (nếu người dùng từ chối quyền
  /// hoặc thiết bị không mở được micrô).
  String? get sensorErrorMessage {
    final SoundSensorService service = sensorService;
    if (service is AndroidSoundSensorService) {
      return service.lastErrorMessage;
    }
    return null;
  }

  bool get isMicrophonePermissionPermanentlyDenied {
    final SoundSensorService service = sensorService;
    if (service is AndroidSoundSensorService) {
      return service.permissionState ==
          MicrophonePermissionState.permanentlyDenied;
    }
    return false;
  }

  Future<bool> openAppPermissionSettings() async {
    final SoundSensorService service = sensorService;
    if (service is AndroidSoundSensorService) {
      return service.openAppPermissionSettings();
    }
    return false;
  }

  // --- Điều hướng 5 tab ---

  int get currentTabIndex => _currentTabIndex;

  void setCurrentTab(int index) {
    final int clamped = index.clamp(tabListen, tabSettings);
    if (_currentTabIndex == clamped) {
      return;
    }
    _currentTabIndex = clamped;
    notifyListeners();
  }

  void openHistoryTab() => setCurrentTab(tabHistory);
  void openSettingsTab() => setCurrentTab(tabSettings);
  void openSoundTypesTab() => setCurrentTab(tabSoundTypes);

  // --- Khởi tạo ---

  /// Tải dữ liệu ban đầu từ `SoundRepository`, đồng bộ cấu hình sang
  /// `SoundSensorService` và đăng ký lắng nghe các stream.
  Future<void> initialize({bool startListeningImmediately = true}) async {
    if (_isInitialized || _isDisposed) {
      return;
    }

    _categories = List<SoundCategory>.from(await repository.getCategories());
    _events = List<SoundEvent>.from(await repository.getEvents());
    _settings = await repository.getSettings();

    await sensorService.updateSensitivity(_settings.sensitivity);
    await sensorService.updateBackgroundListening(
      _settings.backgroundListeningEnabled,
    );
    await sensorService.updateTrackedCategories(_enabledCategoryIds);

    _waveformSubscription = sensorService.waveformStream.listen((samples) {
      if (_isDisposed || !_listeningStatus.isListening) {
        return;
      }
      _waveformSamples = List<double>.unmodifiable(samples);
      notifyListeners();
    });

    _eventSubscription = sensorService.eventStream.listen((event) {
      unawaited(_handleIncomingEvent(event));
    });

    if (startListeningImmediately) {
      await sensorService.startListening();
      _listeningStatus = sensorService.status;
    } else {
      await sensorService.pauseListening();
      _listeningStatus = ListeningStatus.paused;
    }

    if (!isUsingMockSensor && _settings.pushNotificationEnabled) {
      unawaited(alertFeedbackService.requestNotificationPermissionIfNeeded());
    }

    _waveformSamples = List<double>.unmodifiable(
      sensorService.currentWaveform,
    );
    _isInitialized = true;
    notifyListeners();
  }

  // --- Màn hình 1: Nhận diện âm thanh (Nghe) ---

  ListeningStatus get listeningStatus => _listeningStatus;
  bool get isListening => _listeningStatus.isListening;
  List<double> get waveformSamples => _waveformSamples;

  /// Số loại âm thanh đang được hỗ trợ và bật theo dõi (đồng bộ trực tiếp với Màn hình 2).
  int get followedCategoryCount => _categories
      .where((category) => category.isSupported && category.isEnabled)
      .length;

  /// Top 2 sự kiện gần đây nhất hiển thị ở phần "Phát hiện gần đây".
  List<SoundEvent> get recentEvents =>
      List<SoundEvent>.unmodifiable(_events.take(2));

  int get recentEventCount => recentEvents.length;

  /// Số cảnh báo mới chưa xem.
  int get unreadAlertCount =>
      _events.where((event) => event.isUnreadAlert).length;

  Future<void> pauseListening() async {
    if (_listeningStatus == ListeningStatus.paused) {
      return;
    }
    await sensorService.pauseListening();
    _listeningStatus = ListeningStatus.paused;
    notifyListeners();
  }

  Future<void> resumeListening() async {
    if (_listeningStatus == ListeningStatus.listening &&
        sensorService.status == ListeningStatus.listening) {
      return;
    }
    await sensorService.startListening();
    _listeningStatus = sensorService.status;
    notifyListeners();
  }

  Future<void> toggleListening() async {
    if (isListening) {
      await pauseListening();
    } else {
      await resumeListening();
    }
  }

  // --- Màn hình 2: Loại âm thanh ---

  List<SoundCategory> get categories =>
      List<SoundCategory>.unmodifiable(_categories);

  SoundCategoryFilter get categoryFilter => _categoryFilter;

  List<SoundCategory> get filteredCategories {
    if (_categoryFilter == SoundCategoryFilter.followingOnly) {
      return List<SoundCategory>.unmodifiable(
        _categories.where(
          (category) => category.isSupported && category.isEnabled,
        ),
      );
    }
    return categories;
  }

  void setCategoryFilter(SoundCategoryFilter filter) {
    if (_categoryFilter == filter) {
      return;
    }
    _categoryFilter = filter;
    notifyListeners();
  }

  Future<void> setCategoryEnabled(String categoryId, bool isEnabled) async {
    final int index = _categories.indexWhere((c) => c.id == categoryId);
    if (index == -1) {
      return;
    }
    if (!_categories[index].isSupported) {
      return;
    }
    if (_categories[index].isEnabled == isEnabled) {
      return;
    }

    await repository.updateCategoryEnabled(categoryId, isEnabled);
    _categories[index] = _categories[index].copyWith(isEnabled: isEnabled);
    await sensorService.updateTrackedCategories(_enabledCategoryIds);
    notifyListeners();
  }

  Future<void> toggleCategory(String categoryId) async {
    final int index = _categories.indexWhere((c) => c.id == categoryId);
    if (index == -1) {
      return;
    }
    await setCategoryEnabled(categoryId, !_categories[index].isEnabled);
  }

  Set<String> get _enabledCategoryIds => _categories
      .where((category) => category.isSupported && category.isEnabled)
      .map((category) => category.id)
      .toSet();

  // --- Màn hình 3: Cảnh báo ---

  /// Sự kiện ưu tiên hiển thị trên Hero Card của màn hình Cảnh báo.
  SoundEvent? get latestAlertEvent {
    for (final SoundEvent event in _events) {
      if (event.isUnreadAlert) {
        return event;
      }
    }
    return _events.isEmpty ? null : _events.first;
  }

  /// Tóm tắt cách nhận cảnh báo (tự đồng bộ từ Màn hình 5 - Cài đặt).
  String get alertMethodSummary => _settings.alertMethodSummary;

  Future<void> markAlertAsRead(String eventId) async {
    final int index = _events.indexWhere((e) => e.id == eventId);
    if (index == -1 || !_events[index].isUnreadAlert) {
      return;
    }

    await repository.markAlertAsRead(eventId);
    _events[index] = _events[index].copyWith(isUnreadAlert: false);
    notifyListeners();
  }

  Future<void> markAllAlertsAsRead() async {
    if (unreadAlertCount == 0) {
      return;
    }

    await repository.markAllAlertsAsRead();
    _events = _events
        .map((event) => event.copyWith(isUnreadAlert: false))
        .toList();
    notifyListeners();
  }

  // --- Màn hình 4: Lịch sử ---

  HistoryFilter get historyFilter => _historyFilter;

  String get selectedHistoryCategoryLabel {
    final String? categoryId = _historyFilter.categoryId;
    if (categoryId == null) {
      return 'Tất cả loại';
    }
    for (final SoundCategory category in _categories) {
      if (category.id == categoryId) {
        return category.name;
      }
    }
    return 'Tất cả loại';
  }

  /// Danh sách sự kiện đã lọc theo khoảng thời gian (`Hôm nay` / `7 ngày`)
  /// và loại âm thanh (`Tất cả loại` / chọn từ Bottom Sheet).
  List<SoundEvent> get filteredHistoryEvents {
    final DateTime now = _nowProvider();
    final DateTime todayStart = DateTime(now.year, now.month, now.day);
    final DateTime sevenDaysStart = todayStart.subtract(
      const Duration(days: 6),
    );

    final List<SoundEvent> filtered = _events.where((SoundEvent event) {
      final bool matchesRange = switch (_historyFilter.timeRange) {
        HistoryTimeRange.today => _isSameDay(event.detectedAt, now),
        HistoryTimeRange.sevenDays => !event.detectedAt.isBefore(
          sevenDaysStart,
        ),
      };

      final bool matchesCategory =
          _historyFilter.categoryId == null ||
          event.categoryId == _historyFilter.categoryId;

      return matchesRange && matchesCategory;
    }).toList()..sort((a, b) => b.detectedAt.compareTo(a.detectedAt));

    return List<SoundEvent>.unmodifiable(filtered);
  }

  /// Danh sách lịch sử đã gom nhóm theo ngày ("Hôm nay", "Hôm qua", dd/MM/yyyy).
  List<HistorySection> get groupedHistorySections {
    final DateTime now = _nowProvider();
    final Map<String, List<SoundEvent>> grouped = <String, List<SoundEvent>>{};

    for (final SoundEvent event in filteredHistoryEvents) {
      final String label = _formatDayGroupTitle(event.detectedAt, now);
      grouped.putIfAbsent(label, () => <SoundEvent>[]).add(event);
    }

    return List<HistorySection>.unmodifiable(
      grouped.entries.map(
        (entry) => HistorySection(
          title: entry.key,
          events: List<SoundEvent>.unmodifiable(entry.value),
        ),
      ),
    );
  }

  void setHistoryTimeRange(HistoryTimeRange timeRange) {
    if (_historyFilter.timeRange == timeRange) {
      return;
    }
    _historyFilter = _historyFilter.copyWith(timeRange: timeRange);
    notifyListeners();
  }

  /// Đặt bộ lọc loại âm thanh từ Bottom Sheet (`null` = "Tất cả loại").
  void setHistoryCategory(String? categoryId) {
    if (_historyFilter.categoryId == categoryId) {
      return;
    }
    _historyFilter = categoryId == null
        ? _historyFilter.copyWith(clearCategory: true)
        : _historyFilter.copyWith(categoryId: categoryId);
    notifyListeners();
  }

  void clearHistoryCategoryFilter() => setHistoryCategory(null);

  /// Xóa toàn bộ lịch sử sự kiện khỏi database và cập nhật giao diện.
  Future<void> clearHistory() async {
    await repository.clearEvents();
    _events.clear();
    notifyListeners();
  }

  // --- Màn hình 5: Cài đặt ---

  DetectionSettings get settings => _settings;

  Future<void> setSensitivity(SensitivityLevel level) async {
    if (_settings.sensitivity == level) {
      return;
    }
    final DetectionSettings updated = _settings.copyWith(sensitivity: level);
    await repository.saveSettings(updated);
    await sensorService.updateSensitivity(level);
    _settings = updated;
    notifyListeners();
  }

  Future<void> setSensitivityFromSlider(double value) {
    return setSensitivity(SensitivityLevel.fromSliderValue(value));
  }

  Future<void> setPushNotificationEnabled(bool enabled) async {
    if (_settings.pushNotificationEnabled == enabled) {
      return;
    }
    final DetectionSettings updated = _settings.copyWith(
      pushNotificationEnabled: enabled,
    );
    await repository.saveSettings(updated);
    _settings = updated;
    notifyListeners();

    if (enabled && !isUsingMockSensor) {
      unawaited(alertFeedbackService.requestNotificationPermissionIfNeeded());
    }
  }

  Future<void> setVibrationEnabled(bool enabled) async {
    if (_settings.vibrationEnabled == enabled) {
      return;
    }
    final DetectionSettings updated = _settings.copyWith(
      vibrationEnabled: enabled,
    );
    await repository.saveSettings(updated);
    _settings = updated;
    notifyListeners();
  }

  Future<void> setBackgroundListeningEnabled(bool enabled) async {
    if (_settings.backgroundListeningEnabled == enabled) {
      return;
    }
    final DetectionSettings updated = _settings.copyWith(
      backgroundListeningEnabled: enabled,
    );
    await repository.saveSettings(updated);
    await sensorService.updateBackgroundListening(enabled);
    _settings = updated;
    notifyListeners();
  }

  // --- Xử lý sự kiện mới đến từ SoundSensorService (điểm nối cho Đạt) ---

  Future<void> _handleIncomingEvent(SoundEvent event) async {
    if (_isDisposed || !_listeningStatus.isListening) {
      return;
    }

    final bool isTracked =
        _categories.isEmpty || _enabledCategoryIds.contains(event.categoryId);
    if (!isTracked) {
      return;
    }

    final bool shouldNotify = _settings.pushNotificationEnabled;
    final bool shouldVibrate = _settings.vibrationEnabled;
    final bool anyAlertEnabled = shouldNotify || shouldVibrate;

    final SoundEvent persistedEvent = event.copyWith(
      alertSent: anyAlertEnabled,
      isUnreadAlert: true,
    );

    await repository.saveEvent(persistedEvent);
    if (_isDisposed) {
      return;
    }

    _events.insert(0, persistedEvent);
    notifyListeners();

    if (anyAlertEnabled) {
      await alertFeedbackService.triggerAlert(
        event: persistedEvent,
        vibrate: shouldVibrate,
        showNotification: shouldNotify,
      );
    }
  }

  // --- Tiện ích định dạng ngày ---

  static bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  static String _formatDayGroupTitle(DateTime date, DateTime now) {
    if (_isSameDay(date, now)) {
      return 'Hôm nay';
    }
    final DateTime yesterday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 1));
    if (_isSameDay(date, yesterday)) {
      return 'Hôm qua';
    }
    final String day = date.day.toString().padLeft(2, '0');
    final String month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_waveformSubscription?.cancel());
    unawaited(_eventSubscription?.cancel());
    unawaited(sensorService.dispose());
    final SoundRepository repo = repository;
    if (repo is LocalSoundRepository) {
      unawaited(repo.close());
    }
    super.dispose();
  }
}

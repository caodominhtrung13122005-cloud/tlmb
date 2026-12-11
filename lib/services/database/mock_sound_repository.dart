import '../../models/detection_settings.dart';
import '../../models/sound_category.dart';
import '../../models/sound_event.dart';
import '../audio/mock_sound_sensor_service.dart';
import 'sound_repository.dart';

/// Kho dữ liệu mẫu trong bộ nhớ (in-memory) CHỈ PHỤC VỤ PHÁT TRIỂN VÀ KIỂM THỬ UI.
///
/// Toàn bộ dữ liệu ban đầu khớp đúng 5 màn hình chính và 7 trạng thái tương tác
/// trong thiết kế Figma. Không lưu xuống database thật và không đại diện cho
/// kết quả nhận diện âm thanh thực tế.
class MockSoundRepository implements SoundRepository {
  MockSoundRepository({DateTime? referenceNow})
    : _categories = _buildDefaultFigmaCategories(),
      _events = _buildDefaultFigmaEvents(referenceNow ?? DateTime.now()),
      _settings = const DetectionSettings();

  static const String doorbellId = 'doorbell';
  static const String babyCryId = 'baby_cry';
  static const String dogBarkId = 'dog_bark';
  static const String sirenId = 'siren';
  static const String glassBreakId = 'glass_break';

  final List<SoundCategory> _categories;
  final List<SoundEvent> _events;
  DetectionSettings _settings;

  @override
  bool get isMock => true;

  @override
  Future<List<SoundCategory>> getCategories() async {
    return List<SoundCategory>.unmodifiable(_categories);
  }

  @override
  Future<void> updateCategoryEnabled(String categoryId, bool isEnabled) async {
    final int index = _categories.indexWhere((c) => c.id == categoryId);
    if (index == -1) {
      return;
    }
    _categories[index] = _categories[index].copyWith(isEnabled: isEnabled);
  }

  @override
  Future<List<SoundEvent>> getEvents() async {
    final List<SoundEvent> sorted = List<SoundEvent>.from(_events)
      ..sort((a, b) => b.detectedAt.compareTo(a.detectedAt));
    return List<SoundEvent>.unmodifiable(sorted);
  }

  @override
  Future<void> saveEvent(SoundEvent event) async {
    _events.insert(0, event);
  }

  @override
  Future<void> markAlertAsRead(String eventId) async {
    final int index = _events.indexWhere((e) => e.id == eventId);
    if (index == -1) {
      return;
    }
    _events[index] = _events[index].copyWith(isUnreadAlert: false);
  }

  @override
  Future<void> markAllAlertsAsRead() async {
    for (int i = 0; i < _events.length; i++) {
      if (_events[i].isUnreadAlert) {
        _events[i] = _events[i].copyWith(isUnreadAlert: false);
      }
    }
  }

  @override
  Future<void> clearEvents() async {
    _events.clear();
  }

  @override
  Future<DetectionSettings> getSettings() async {
    return _settings;
  }

  @override
  Future<void> saveSettings(DetectionSettings settings) async {
    _settings = settings;
  }

  static List<SoundCategory> _buildDefaultFigmaCategories() {
    return <SoundCategory>[
      const SoundCategory(
        id: doorbellId,
        name: 'Chuông cửa',
        description: 'Tiếng chuông hoặc gõ cửa',
        isEnabled: true,
        accentColorValue: 0xFF2563EB,
      ),
      const SoundCategory(
        id: babyCryId,
        name: 'Trẻ khóc',
        description: 'Tiếng khóc của trẻ nhỏ',
        isEnabled: true,
        accentColorValue: 0xFF684F9B,
      ),
      const SoundCategory(
        id: dogBarkId,
        name: 'Chó sủa',
        description: 'Tiếng chó sủa gần thiết bị',
        isEnabled: true,
        accentColorValue: 0xFFC97A2B,
      ),
      const SoundCategory(
        id: sirenId,
        name: 'Còi báo động',
        description: 'Tiếng còi kéo dài hoặc lặp lại',
        isEnabled: true,
        accentColorValue: 0xFFD64550,
      ),
      const SoundCategory(
        id: glassBreakId,
        name: 'Kính vỡ',
        description: 'Âm thanh va đập và vỡ kính',
        isEnabled: false,
        accentColorValue: 0xFF1E8E5A,
      ),
    ];
  }

  static List<SoundEvent> _buildDefaultFigmaEvents(DateTime now) {
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime yesterday = today.subtract(const Duration(days: 1));

    return <SoundEvent>[
      SoundEvent(
        id: 'mock_event_doorbell_today',
        categoryId: doorbellId,
        title: 'Chuông cửa',
        detectedAt: DateTime(today.year, today.month, today.day, 9, 38),
        alertSent: true,
        isUnreadAlert: true,
        accentColorValue: 0xFF2563EB,
        waveformSnapshot: MockSoundSensorService.defaultFigmaWaveform,
      ),
      SoundEvent(
        id: 'mock_event_dog_bark_today',
        categoryId: dogBarkId,
        title: 'Chó sủa',
        detectedAt: DateTime(today.year, today.month, today.day, 9, 12),
        alertSent: true,
        isUnreadAlert: false,
        accentColorValue: 0xFFC97A2B,
        waveformSnapshot: MockSoundSensorService.defaultFigmaWaveform,
      ),
      SoundEvent(
        id: 'mock_event_baby_cry_today',
        categoryId: babyCryId,
        title: 'Trẻ khóc',
        detectedAt: DateTime(today.year, today.month, today.day, 8, 24),
        alertSent: true,
        isUnreadAlert: false,
        accentColorValue: 0xFF684F9B,
        waveformSnapshot: MockSoundSensorService.defaultFigmaWaveform,
      ),
      SoundEvent(
        id: 'mock_event_doorbell_yesterday',
        categoryId: doorbellId,
        title: 'Chuông cửa',
        detectedAt: DateTime(
          yesterday.year,
          yesterday.month,
          yesterday.day,
          18,
          52,
        ),
        alertSent: true,
        isUnreadAlert: false,
        accentColorValue: 0xFF2563EB,
        waveformSnapshot: MockSoundSensorService.defaultFigmaWaveform,
      ),
    ];
  }
}

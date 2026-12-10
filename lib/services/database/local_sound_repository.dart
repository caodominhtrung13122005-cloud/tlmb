import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../models/detection_settings.dart';
import '../../models/sound_category.dart';
import '../../models/sound_event.dart';
import 'sound_repository.dart';

/// Kho lưu trữ dữ liệu thật trên Android sử dụng SQLite (`sqflite`).
///
/// Quản lý 3 bảng bền vững:
/// - `sound_categories`: `loud_sound` (đang hỗ trợ thật) + 5 loại giữ sẵn cho AI cuối kỳ.
/// - `sound_events`: lịch sử sự kiện âm thanh phát hiện thật (không seed dữ liệu giả).
/// - `detection_settings`: độ nhạy, thông báo đẩy, rung, lắng nghe nền.
class LocalSoundRepository implements SoundRepository {
  LocalSoundRepository({
    this._databaseFactory,
    String? databasePath,
  }) : _customDatabasePath = databasePath;

  static const String databaseFileName = 'sound_detection.db';
  static const String loudSoundCategoryId = 'loud_sound';

  /// Phiên bản schema hiện tại:
  /// - v1: tạo 3 bảng cơ bản + seed 5 loại âm thanh và cấu hình mặc định.
  /// - v2: bổ sung cột `sort_order`, `updated_at` và index tối ưu truy vấn lịch sử.
  /// - v3: bổ sung cột `is_supported`, thêm loại `loud_sound` ("Âm thanh lớn")
  ///       đang hỗ trợ thật và đánh dấu rõ 5 loại chờ AI cuối kỳ.
  static const int currentDatabaseVersion = 3;

  static const String categoriesTable = 'sound_categories';
  static const String eventsTable = 'sound_events';
  static const String settingsTable = 'detection_settings';

  final DatabaseFactory? _databaseFactory;
  final String? _customDatabasePath;

  Database? _database;

  @override
  bool get isMock => false;

  /// Danh sách loại âm thanh chuẩn trong SQLite thật:
  /// - `loud_sound` ("Âm thanh lớn"): đang hỗ trợ phát hiện thật qua micrô + ngưỡng dBFS.
  /// - 5 loại còn lại: giữ sẵn cho nâng cấp AI YAMNet/TFLite cuối kỳ (`isSupported: false`).
  static const List<SoundCategory> defaultCategories = <SoundCategory>[
    SoundCategory(
      id: loudSoundCategoryId,
      name: 'Âm thanh lớn',
      description: 'Âm thanh vượt ngưỡng từ micrô thật',
      isEnabled: true,
      accentColorValue: 0xFF684F9B,
      isSupported: true,
    ),
    SoundCategory(
      id: 'doorbell',
      name: 'Chuông cửa',
      description: 'Tiếng chuông hoặc gõ cửa',
      isEnabled: false,
      accentColorValue: 0xFF2563EB,
      isSupported: false,
    ),
    SoundCategory(
      id: 'baby_cry',
      name: 'Trẻ khóc',
      description: 'Tiếng khóc của trẻ nhỏ',
      isEnabled: false,
      accentColorValue: 0xFF684F9B,
      isSupported: false,
    ),
    SoundCategory(
      id: 'dog_bark',
      name: 'Chó sủa',
      description: 'Tiếng chó sủa gần thiết bị',
      isEnabled: false,
      accentColorValue: 0xFFC97A2B,
      isSupported: false,
    ),
    SoundCategory(
      id: 'siren',
      name: 'Còi báo động',
      description: 'Tiếng còi kéo dài hoặc lặp lại',
      isEnabled: false,
      accentColorValue: 0xFFD64550,
      isSupported: false,
    ),
    SoundCategory(
      id: 'glass_break',
      name: 'Kính vỡ',
      description: 'Âm thanh va đập và vỡ kính',
      isEnabled: false,
      accentColorValue: 0xFF1E8E5A,
      isSupported: false,
    ),
  ];

  Future<Database> _openDb() async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }

    final DatabaseFactory factory = _databaseFactory ?? databaseFactory;
    final String path =
        _customDatabasePath ??
        p.join(await factory.getDatabasesPath(), databaseFileName);

    _database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: currentDatabaseVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return _database!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createV1Schema(db);
    if (version >= 2) {
      await _migrateV1ToV2(db);
    }
    if (version >= 3) {
      await _migrateV2ToV3(db);
    } else {
      await _seedDefaultCategories(db);
      await _seedDefaultSettings(db);
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _migrateV1ToV2(db);
    }
    if (oldVersion < 3) {
      await _migrateV2ToV3(db);
    }
  }

  static Future<void> _createV1Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $categoriesTable (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT NOT NULL,
        is_enabled INTEGER NOT NULL,
        accent_color INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $eventsTable (
        id TEXT PRIMARY KEY,
        category_id TEXT NOT NULL,
        title TEXT NOT NULL,
        detected_at INTEGER NOT NULL,
        alert_sent INTEGER NOT NULL,
        is_unread_alert INTEGER NOT NULL,
        accent_color INTEGER NOT NULL,
        waveform_json TEXT NOT NULL,
        decibel_level REAL,
        confidence REAL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $settingsTable (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        sensitivity TEXT NOT NULL,
        push_enabled INTEGER NOT NULL,
        vibration_enabled INTEGER NOT NULL,
        background_listening INTEGER NOT NULL
      )
    ''');
  }

  static Future<void> _migrateV1ToV2(Database db) async {
    if (!await _hasColumn(db, categoriesTable, 'sort_order')) {
      await db.execute(
        'ALTER TABLE $categoriesTable ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0',
      );
    }

    if (!await _hasColumn(db, settingsTable, 'updated_at')) {
      await db.execute(
        'ALTER TABLE $settingsTable ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
      );
    }

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sound_events_detected_at '
      'ON $eventsTable (detected_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sound_events_category_id '
      'ON $eventsTable (category_id)',
    );

    await _seedDefaultSettings(db);
  }

  static Future<void> _migrateV2ToV3(Database db) async {
    if (!await _hasColumn(db, categoriesTable, 'is_supported')) {
      await db.execute(
        'ALTER TABLE $categoriesTable ADD COLUMN is_supported INTEGER NOT NULL DEFAULT 1',
      );
    }

    await _seedDefaultCategories(db);
    await _seedDefaultSettings(db);

    // Đồng bộ thứ tự hiển thị và đánh dấu chính xác 5 loại chờ AI cuối kỳ.
    for (int i = 0; i < defaultCategories.length; i++) {
      final SoundCategory category = defaultCategories[i];
      await db.update(
        categoriesTable,
        <String, Object?>{
          'sort_order': i,
          'is_supported': category.isSupported ? 1 : 0,
          if (!category.isSupported) 'is_enabled': 0,
        },
        where: 'id = ?',
        whereArgs: <Object?>[category.id],
      );
    }
  }

  static Future<bool> _hasColumn(
    Database db,
    String tableName,
    String columnName,
  ) async {
    final List<Map<String, Object?>> columns = await db.rawQuery(
      'PRAGMA table_info($tableName)',
    );
    return columns.any((col) => col['name'] == columnName);
  }

  static Future<void> _seedDefaultCategories(Database db) async {
    final bool hasSortOrder = await _hasColumn(
      db,
      categoriesTable,
      'sort_order',
    );
    final bool hasIsSupported = await _hasColumn(
      db,
      categoriesTable,
      'is_supported',
    );
    final Batch batch = db.batch();
    for (int i = 0; i < defaultCategories.length; i++) {
      final SoundCategory category = defaultCategories[i];
      final Map<String, Object?> row = <String, Object?>{
        'id': category.id,
        'name': category.name,
        'description': category.description,
        'is_enabled': category.isEnabled ? 1 : 0,
        'accent_color': category.accentColorValue,
        if (hasSortOrder) 'sort_order': i,
        if (hasIsSupported) 'is_supported': category.isSupported ? 1 : 0,
      };
      batch.insert(
        categoriesTable,
        row,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  static Future<void> _seedDefaultSettings(Database db) async {
    final bool hasUpdatedAt = await _hasColumn(db, settingsTable, 'updated_at');
    const DetectionSettings defaults = DetectionSettings();
    await db.insert(
      settingsTable,
      <String, Object?>{
        'id': 1,
        'sensitivity': defaults.sensitivity.name,
        'push_enabled': defaults.pushNotificationEnabled ? 1 : 0,
        'vibration_enabled': defaults.vibrationEnabled ? 1 : 0,
        'background_listening': defaults.backgroundListeningEnabled ? 1 : 0,
        if (hasUpdatedAt) 'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// Lấy phiên bản hiện tại của database (hữu ích cho kiểm thử migration).
  Future<int> getDatabaseVersion() async {
    final Database db = await _openDb();
    return db.getVersion();
  }

  @override
  Future<List<SoundCategory>> getCategories() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      categoriesTable,
      orderBy: 'sort_order ASC, rowid ASC',
    );

    return List<SoundCategory>.unmodifiable(
      rows.map(
        (row) => SoundCategory(
          id: row['id']! as String,
          name: row['name']! as String,
          description: row['description']! as String,
          isEnabled: (row['is_enabled']! as int) == 1,
          accentColorValue: row['accent_color']! as int,
          isSupported: (row['is_supported'] as int? ?? 1) == 1,
        ),
      ),
    );
  }

  @override
  Future<void> updateCategoryEnabled(String categoryId, bool isEnabled) async {
    final Database db = await _openDb();
    await db.update(
      categoriesTable,
      <String, Object?>{'is_enabled': isEnabled ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object?>[categoryId],
    );
  }

  @override
  Future<List<SoundEvent>> getEvents() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      eventsTable,
      orderBy: 'detected_at DESC',
    );

    return List<SoundEvent>.unmodifiable(rows.map(_eventFromRow));
  }

  @override
  Future<void> saveEvent(SoundEvent event) async {
    final Database db = await _openDb();
    await db.insert(
      eventsTable,
      <String, Object?>{
        'id': event.id,
        'category_id': event.categoryId,
        'title': event.title,
        'detected_at': event.detectedAt.millisecondsSinceEpoch,
        'alert_sent': event.alertSent ? 1 : 0,
        'is_unread_alert': event.isUnreadAlert ? 1 : 0,
        'accent_color': event.accentColorValue,
        'waveform_json': jsonEncode(event.waveformSnapshot),
        'decibel_level': event.decibelLevel,
        'confidence': event.confidence,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> markAlertAsRead(String eventId) async {
    final Database db = await _openDb();
    await db.update(
      eventsTable,
      <String, Object?>{'is_unread_alert': 0},
      where: 'id = ?',
      whereArgs: <Object?>[eventId],
    );
  }

  @override
  Future<void> markAllAlertsAsRead() async {
    final Database db = await _openDb();
    await db.update(
      eventsTable,
      <String, Object?>{'is_unread_alert': 0},
      where: 'is_unread_alert = 1',
    );
  }

  @override
  Future<void> clearEvents() async {
    final Database db = await _openDb();
    await db.delete(eventsTable);
  }

  @override
  Future<DetectionSettings> getSettings() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      settingsTable,
      where: 'id = 1',
      limit: 1,
    );

    if (rows.isEmpty) {
      await _seedDefaultSettings(db);
      return const DetectionSettings();
    }

    final Map<String, Object?> row = rows.first;
    final String sensitivityName = (row['sensitivity'] as String?) ?? 'medium';
    final SensitivityLevel sensitivity = SensitivityLevel.values.firstWhere(
      (level) => level.name == sensitivityName,
      orElse: () => SensitivityLevel.medium,
    );

    return DetectionSettings(
      sensitivity: sensitivity,
      pushNotificationEnabled: (row['push_enabled'] as int? ?? 1) == 1,
      vibrationEnabled: (row['vibration_enabled'] as int? ?? 1) == 1,
      backgroundListeningEnabled:
          (row['background_listening'] as int? ?? 0) == 1,
    );
  }

  @override
  Future<void> saveSettings(DetectionSettings settings) async {
    final Database db = await _openDb();
    await db.insert(
      settingsTable,
      <String, Object?>{
        'id': 1,
        'sensitivity': settings.sensitivity.name,
        'push_enabled': settings.pushNotificationEnabled ? 1 : 0,
        'vibration_enabled': settings.vibrationEnabled ? 1 : 0,
        'background_listening': settings.backgroundListeningEnabled ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Đóng kết nối SQLite an toàn (dùng khi dọn tài nguyên hoặc kiểm thử mở lại DB).
  Future<void> close() async {
    final Database? db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  static SoundEvent _eventFromRow(Map<String, Object?> row) {
    final List<double> waveform = _decodeWaveform(
      row['waveform_json'] as String?,
    );
    return SoundEvent(
      id: row['id']! as String,
      categoryId: row['category_id']! as String,
      title: row['title']! as String,
      detectedAt: DateTime.fromMillisecondsSinceEpoch(
        row['detected_at']! as int,
      ),
      alertSent: (row['alert_sent']! as int) == 1,
      isUnreadAlert: (row['is_unread_alert']! as int) == 1,
      accentColorValue: row['accent_color']! as int,
      waveformSnapshot: waveform,
      decibelLevel: (row['decibel_level'] as num?)?.toDouble(),
      confidence: (row['confidence'] as num?)?.toDouble(),
    );
  }

  static List<double> _decodeWaveform(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) {
      return const <double>[];
    }
    try {
      final Object? decoded = jsonDecode(rawJson);
      if (decoded is List) {
        return List<double>.unmodifiable(
          decoded.whereType<num>().map((n) => n.toDouble().clamp(0.0, 1.0)),
        );
      }
    } catch (_) {
      // Nếu dữ liệu waveform cũ lỗi định dạng, trả danh sách rỗng thay vì crash.
    }
    return const <double>[];
  }
}

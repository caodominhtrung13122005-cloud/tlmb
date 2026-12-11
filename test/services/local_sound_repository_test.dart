import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sound_detection/models/detection_settings.dart';
import 'package:sound_detection/models/sound_event.dart';
import 'package:sound_detection/services/database/local_sound_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sound_detection_db_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('LocalSoundRepository (SQLite)', () {
    test('isMock == false, seed loud_sound đang hỗ trợ + 5 loại chờ AI và không seed sự kiện giả', () async {
      final String dbPath = p.join(tempDir.path, 'seed_test.db');
      final LocalSoundRepository repo = LocalSoundRepository(
        databaseFactory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(repo.close);

      expect(repo.isMock, isFalse);
      expect(
        await repo.getDatabaseVersion(),
        LocalSoundRepository.currentDatabaseVersion,
      );

      final categories = await repo.getCategories();
      expect(categories.length, 6);
      expect(categories.map((c) => c.id).toList(), <String>[
        'loud_sound',
        'doorbell',
        'baby_cry',
        'dog_bark',
        'siren',
        'glass_break',
      ]);

      final loudSound = categories.first;
      expect(loudSound.name, 'Âm thanh lớn');
      expect(loudSound.isSupported, isTrue);
      expect(loudSound.isEnabled, isTrue);

      final futureAiCategories = categories.skip(1).toList();
      expect(futureAiCategories.length, 5);
      expect(futureAiCategories.every((c) => !c.isSupported), isTrue);
      expect(futureAiCategories.every((c) => !c.isEnabled), isTrue);

      // Không được seed sự kiện phát hiện giả trong database thật.
      final events = await repo.getEvents();
      expect(events, isEmpty);

      final settings = await repo.getSettings();
      expect(settings.sensitivity, SensitivityLevel.medium);
      expect(settings.pushNotificationEnabled, isTrue);
      expect(settings.vibrationEnabled, isTrue);
      expect(settings.backgroundListeningEnabled, isFalse);
    });

    test('lưu và giữ nguyên dữ liệu sau khi đóng và mở lại database (persistence)', () async {
      final String dbPath = p.join(tempDir.path, 'persistence_test.db');

      // Phiên 1: ghi toàn bộ thay đổi
      final LocalSoundRepository firstSession = LocalSoundRepository(
        databaseFactory: databaseFactoryFfi,
        databasePath: dbPath,
      );

      await firstSession.updateCategoryEnabled(
        LocalSoundRepository.loudSoundCategoryId,
        false,
      );

      await firstSession.saveSettings(
        const DetectionSettings(
          sensitivity: SensitivityLevel.high,
          pushNotificationEnabled: false,
          vibrationEnabled: true,
          backgroundListeningEnabled: true,
        ),
      );

      final SoundEvent olderEvent = SoundEvent(
        id: 'evt_1',
        categoryId: LocalSoundRepository.loudSoundCategoryId,
        title: 'Âm thanh lớn',
        detectedAt: DateTime(2026, 12, 10, 8, 15),
        alertSent: true,
        isUnreadAlert: true,
        accentColorValue: 0xFF684F9B,
        waveformSnapshot: const <double>[0.2, 0.5, 0.8],
        decibelLevel: -18.5,
      );
      final SoundEvent newerEvent = SoundEvent(
        id: 'evt_2',
        categoryId: LocalSoundRepository.loudSoundCategoryId,
        title: 'Âm thanh lớn',
        detectedAt: DateTime(2026, 12, 10, 9, 40),
        alertSent: true,
        isUnreadAlert: true,
        accentColorValue: 0xFF684F9B,
        waveformSnapshot: const <double>[0.4, 0.9],
        decibelLevel: -12.0,
      );

      await firstSession.saveEvent(olderEvent);
      await firstSession.saveEvent(newerEvent);
      await firstSession.markAlertAsRead('evt_1');
      await firstSession.close();

      // Phiên 2: mở lại đúng file SQLite như khi khởi động lại ứng dụng
      final LocalSoundRepository secondSession = LocalSoundRepository(
        databaseFactory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(secondSession.close);

      final categories = await secondSession.getCategories();
      expect(
        categories
            .firstWhere((c) => c.id == LocalSoundRepository.loudSoundCategoryId)
            .isEnabled,
        isFalse,
      );

      final settings = await secondSession.getSettings();
      expect(settings.sensitivity, SensitivityLevel.high);
      expect(settings.pushNotificationEnabled, isFalse);
      expect(settings.vibrationEnabled, isTrue);
      expect(settings.backgroundListeningEnabled, isTrue);

      final events = await secondSession.getEvents();
      expect(events.length, 2);
      expect(events.first.id, 'evt_2');
      expect(events.first.isUnreadAlert, isTrue);
      expect(events.first.decibelLevel, -12.0);
      expect(events.last.id, 'evt_1');
      expect(events.last.isUnreadAlert, isFalse);
      expect(events.last.waveformSnapshot, const <double>[0.2, 0.5, 0.8]);

      // Kiểm tra markAllAlertsAsRead và clearEvents
      await secondSession.markAllAlertsAsRead();
      final afterMarkAll = await secondSession.getEvents();
      expect(afterMarkAll.every((e) => !e.isUnreadAlert), isTrue);

      await secondSession.clearEvents();
      expect(await secondSession.getEvents(), isEmpty);
    });

    test('hỗ trợ migration an toàn từ schema v1 lên v3 mà không mất cài đặt cũ', () async {
      final String dbPath = p.join(tempDir.path, 'migration_v1_to_v3.db');

      // Tạo database phiên bản v1 thủ công (chưa có sort_order, updated_at, is_supported, loud_sound)
      final Database v1Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int version) async {
            await db.execute('''
              CREATE TABLE sound_categories (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                description TEXT NOT NULL,
                is_enabled INTEGER NOT NULL,
                accent_color INTEGER NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE sound_events (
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
              CREATE TABLE detection_settings (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                sensitivity TEXT NOT NULL,
                push_enabled INTEGER NOT NULL,
                vibration_enabled INTEGER NOT NULL,
                background_listening INTEGER NOT NULL
              )
            ''');

            await db.insert('sound_categories', <String, Object?>{
              'id': 'doorbell',
              'name': 'Chuông cửa',
              'description': 'Tiếng chuông hoặc gõ cửa',
              'is_enabled': 1,
              'accent_color': 0xFF2563EB,
            });
            await db.insert('detection_settings', <String, Object?>{
              'id': 1,
              'sensitivity': 'low',
              'push_enabled': 1,
              'vibration_enabled': 0,
              'background_listening': 1,
            });
          },
        ),
      );
      await v1Db.close();

      // Mở lại qua LocalSoundRepository (v3) -> tự chạy onUpgrade v1 -> v2 -> v3
      final LocalSoundRepository upgradedRepo = LocalSoundRepository(
        databaseFactory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      addTearDown(upgradedRepo.close);

      expect(await upgradedRepo.getDatabaseVersion(), 3);

      final categories = await upgradedRepo.getCategories();
      expect(categories.length, 6);
      expect(categories.first.id, LocalSoundRepository.loudSoundCategoryId);
      expect(categories.first.isSupported, isTrue);
      expect(categories.first.isEnabled, isTrue);

      // Các loại chờ AI được đánh dấu isSupported = false và isEnabled = false
      final doorbell = categories.firstWhere((c) => c.id == 'doorbell');
      expect(doorbell.isSupported, isFalse);
      expect(doorbell.isEnabled, isFalse);

      // Cài đặt của người dùng từ v1 vẫn được giữ nguyên
      final settings = await upgradedRepo.getSettings();
      expect(settings.sensitivity, SensitivityLevel.low);
      expect(settings.vibrationEnabled, isFalse);
      expect(settings.backgroundListeningEnabled, isTrue);
    });
  });
}

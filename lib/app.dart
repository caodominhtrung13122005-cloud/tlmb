import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'screens/main_shell.dart';
import 'services/alerts/alert_feedback_service.dart';
import 'services/audio/android_sound_sensor_service.dart';
import 'services/audio/mock_sound_sensor_service.dart';
import 'services/database/local_sound_repository.dart';
import 'services/database/mock_sound_repository.dart';
import 'state/app_controller.dart';

/// Root widget của ứng dụng Sound Detection.
///
/// - Trên Android: mặc định kết nối `AndroidSoundSensorService` (micrô thật)
///   và `LocalSoundRepository` (SQLite thật).
/// - Trên nền tảng không phải Android (Windows/Web) hoặc khi truyền [controller]
///   từ unit/widget test: hỗ trợ tiêm dependency linh hoạt.
class SoundDetectionApp extends StatefulWidget {
  const SoundDetectionApp({super.key, this.controller});

  final AppController? controller;

  @override
  State<SoundDetectionApp> createState() => _SoundDetectionAppState();
}

class _SoundDetectionAppState extends State<SoundDetectionApp>
    with WidgetsBindingObserver {
  late final AppController _controller;
  late final bool _ownsController;
  bool _shouldResumeAfterBackground = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      final bool isAndroid =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      _controller = AppController(
        sensorService: isAndroid
            ? AndroidSoundSensorService()
            : MockSoundSensorService(),
        repository: isAndroid ? LocalSoundRepository() : MockSoundRepository(),
        alertFeedbackService: isAndroid
            ? AndroidAlertFeedbackService()
            : const NoopAlertFeedbackService(),
      );
      _ownsController = true;
    }

    if (!_controller.isInitialized) {
      unawaited(_controller.initialize());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.isInitialized || _controller.isUsingMockSensor) {
      return;
    }
    if (state == AppLifecycleState.paused && _controller.isListening) {
      _shouldResumeAfterBackground = true;
      unawaited(_controller.pauseListening());
    } else if (state == AppLifecycleState.resumed &&
        _shouldResumeAfterBackground) {
      _shouldResumeAfterBackground = false;
      unawaited(_controller.resumeListening());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nhận diện âm thanh',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: MainShell(controller: _controller),
    );
  }
}

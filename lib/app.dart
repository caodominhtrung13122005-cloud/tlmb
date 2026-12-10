import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'screens/main_shell.dart';
import 'services/audio/mock_sound_sensor_service.dart';
import 'services/database/mock_sound_repository.dart';
import 'state/app_controller.dart';

/// Root widget của ứng dụng Sound Detection.
///
/// Cho phép truyền sẵn [controller] (tiện cho kiểm thử hoặc khi Đạt thay
/// service thật). Nếu không truyền, ứng dụng mặc định dùng bản Mock phục vụ
/// giai đoạn giữa kỳ (được hiển thị chỉ báo chế độ "Demo" trên giao diện).
class SoundDetectionApp extends StatefulWidget {
  const SoundDetectionApp({super.key, this.controller});

  final AppController? controller;

  @override
  State<SoundDetectionApp> createState() => _SoundDetectionAppState();
}

class _SoundDetectionAppState extends State<SoundDetectionApp> {
  late final AppController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      // Giai đoạn giữa kỳ dùng Mock; khi Đạt hoàn thiện chỉ cần thay 2 service ở đây.
      _controller = AppController(
        sensorService: MockSoundSensorService(),
        repository: MockSoundRepository(),
      );
      _ownsController = true;
    }

    if (!_controller.isInitialized) {
      unawaited(_controller.initialize());
    }
  }

  @override
  void dispose() {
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

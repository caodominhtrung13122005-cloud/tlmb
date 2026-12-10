import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/sound_event.dart';

/// Hợp đồng phản hồi cảnh báo (rung phần cứng + thông báo cục bộ hệ thống).
abstract class AlertFeedbackService {
  /// Xin quyền thông báo cục bộ nếu nền tảng yêu cầu (Android 13+).
  Future<bool> requestNotificationPermissionIfNeeded();

  /// Kích hoạt rung và/hoặc thông báo cục bộ tuân thủ đúng cài đặt người dùng.
  Future<void> triggerAlert({
    required SoundEvent event,
    required bool vibrate,
    required bool showNotification,
  });
}

/// Triển khai thật trên Android qua `MethodChannel('com.example.sound_detection/alerts')`
/// trong `MainActivity.kt` (sử dụng VibratorManager & NotificationManager native).
class AndroidAlertFeedbackService implements AlertFeedbackService {
  AndroidAlertFeedbackService({
    MethodChannel? channel,
    Future<PermissionStatus> Function()? requestNotificationPermission,
  }) : _channel = channel ?? const MethodChannel(_channelName),
       _requestNotificationPermission =
           requestNotificationPermission ?? _defaultRequestNotificationPermission;

  static const String _channelName = 'com.example.sound_detection/alerts';

  final MethodChannel _channel;
  final Future<PermissionStatus> Function() _requestNotificationPermission;
  bool _hasRequestedNotificationPermission = false;

  @override
  Future<bool> requestNotificationPermissionIfNeeded() async {
    try {
      _hasRequestedNotificationPermission = true;
      final PermissionStatus status = await _requestNotificationPermission();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> triggerAlert({
    required SoundEvent event,
    required bool vibrate,
    required bool showNotification,
  }) async {
    if (vibrate) {
      try {
        await _channel.invokeMethod<bool>('vibrate');
      } catch (_) {
        // Bỏ qua an toàn nếu thiết bị không có phần cứng rung.
      }
    }

    if (showNotification) {
      if (!_hasRequestedNotificationPermission) {
        await requestNotificationPermissionIfNeeded();
      }
      final String timeText = DateFormatters.formatTime(event.detectedAt);
      final String body = event.decibelLevel != null
          ? 'Mức tín hiệu ${event.decibelLevel!.toStringAsFixed(1)} dBFS · $timeText'
          : 'Phát hiện lúc $timeText';

      try {
        await _channel.invokeMethod<bool>(
          'showNotification',
          <String, Object?>{
            'id': event.detectedAt.millisecondsSinceEpoch.remainder(100000),
            'title': 'Phát hiện ${event.title.toLowerCase()}',
            'body': body,
          },
        );
      } catch (_) {
        // Không làm gián đoạn luồng ứng dụng nếu người dùng tắt quyền thông báo.
      }
    }
  }

  static Future<PermissionStatus> _defaultRequestNotificationPermission() async {
    final PermissionStatus current = await Permission.notification.status;
    if (current.isGranted) {
      return current;
    }
    return Permission.notification.request();
  }
}

/// Bản không tác động dùng cho unit test hoặc nền tảng desktop/web.
class NoopAlertFeedbackService implements AlertFeedbackService {
  const NoopAlertFeedbackService();

  @override
  Future<bool> requestNotificationPermissionIfNeeded() async => true;

  @override
  Future<void> triggerAlert({
    required SoundEvent event,
    required bool vibrate,
    required bool showNotification,
  }) async {}
}

import 'dart:async';
import 'dart:typed_data';

import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../models/detection_settings.dart';
import '../../models/listening_status.dart';
import '../../models/sound_event.dart';
import 'audio_signal_processor.dart';
import 'sound_event_detector.dart';
import 'sound_sensor_service.dart';
import 'threshold_sound_event_detector.dart';

/// Trạng thái quyền truy cập micrô (`RECORD_AUDIO`) trên Android.
enum MicrophonePermissionState {
  unknown,
  granted,
  denied,
  permanentlyDenied,
  unavailable,
}

typedef MicrophonePermissionRequester = Future<PermissionStatus> Function();
typedef AppSettingsOpener = Future<bool> Function();
typedef PcmAudioStreamStarter =
    Future<Stream<Uint8List>> Function(RecordConfig config);
typedef PcmAudioStreamStopper = Future<void> Function();

/// Cảm biến âm thanh thật trên Android triển khai theo contract [SoundSensorService].
///
/// Chức năng thực tế ở giai đoạn giữa kỳ (Phương án A):
/// - Xin và kiểm tra quyền `RECORD_AUDIO`.
/// - Đọc luồng âm thanh PCM 16-bit (16 kHz, mono) trực tiếp từ micrô thiết bị.
/// - Tính mức tín hiệu **dBFS** (không gọi là dB SPL khi chưa hiệu chuẩn) và
///   chuẩn hóa sóng âm trong khoảng `0.0`–`1.0` theo 3 mức độ nhạy.
/// - Đưa từng khung PCM16 qua [SoundEventDetector] (mặc định là
///   [ThresholdSoundEventDetector] phát hiện thật `loud_sound` — "Âm thanh lớn"
///   có debounce + cooldown; cuối kỳ chỉ cần thay bằng YAMNet/TFLite detector).
/// - Hỗ trợ tạm dừng, tiếp tục và giải phóng micrô đúng vòng đời.
class AndroidSoundSensorService implements SoundSensorService {
  AndroidSoundSensorService({
    this.barCount = 29,
    this.sampleRate = 16000,
    this.uiEmitInterval = const Duration(milliseconds: 90),
    this._recorder,
    MicrophonePermissionRequester? requestPermission,
    AppSettingsOpener? openSettings,
    this._startPcmStream,
    this._stopPcmStream,
    SoundEventDetector? eventDetector,
    DateTime Function()? nowProvider,
  }) : _requestPermission = requestPermission ?? _defaultRequestPermission,
       _openSettings = openSettings ?? openAppSettings,
       _eventDetector = eventDetector ?? ThresholdSoundEventDetector(),
       _nowProvider = nowProvider ?? DateTime.now,
       _waveformBuffer = WaveformRollingBuffer(barCount: barCount);

  final int barCount;
  final int sampleRate;
  final Duration uiEmitInterval;

  AudioRecorder? _recorder;
  final MicrophonePermissionRequester _requestPermission;
  final AppSettingsOpener _openSettings;
  final PcmAudioStreamStarter? _startPcmStream;
  final PcmAudioStreamStopper? _stopPcmStream;
  final SoundEventDetector _eventDetector;
  final DateTime Function() _nowProvider;
  final WaveformRollingBuffer _waveformBuffer;

  final StreamController<List<double>> _waveformController =
      StreamController<List<double>>.broadcast();
  final StreamController<SoundEvent> _eventController =
      StreamController<SoundEvent>.broadcast();
  final StreamController<double?> _dbfsController =
      StreamController<double?>.broadcast();

  StreamSubscription<Uint8List>? _audioSubscription;
  DateTime? _lastEmitTime;
  double _pendingMaxNormalized = 0.0;
  double? _pendingPeakDbfs;

  bool _isDisposed = false;
  ListeningStatus _status = ListeningStatus.paused;
  SensitivityLevel _sensitivity = SensitivityLevel.medium;
  bool _backgroundListeningEnabled = false;
  Set<String> _trackedCategoryIds = <String>{};

  MicrophonePermissionState _permissionState =
      MicrophonePermissionState.unknown;
  String? _lastErrorMessage;
  double? _currentSignalDbfs;

  @override
  bool get isMock => false;

  @override
  ListeningStatus get status => _status;

  @override
  SensitivityLevel get sensitivity => _sensitivity;

  @override
  bool get backgroundListeningEnabled => _backgroundListeningEnabled;

  @override
  Set<String> get trackedCategoryIds =>
      Set<String>.unmodifiable(_trackedCategoryIds);

  @override
  Stream<List<double>> get waveformStream => _waveformController.stream;

  @override
  Stream<SoundEvent> get eventStream => _eventController.stream;

  @override
  List<double> get currentWaveform => _waveformBuffer.snapshot;

  /// Mức tín hiệu tức thời tính theo **dBFS** (`null` khi đang tạm dừng).
  double? get currentSignalDbfs => _currentSignalDbfs;

  /// Luồng cập nhật mức tín hiệu **dBFS** theo thời gian thực.
  Stream<double?> get signalDbfsStream => _dbfsController.stream;

  /// Trạng thái quyền micrô hiện tại.
  MicrophonePermissionState get permissionState => _permissionState;

  /// Thông báo lỗi hoặc nhắc cấp quyền gần nhất (nếu có).
  String? get lastErrorMessage => _lastErrorMessage;

  /// Mở trang Cài đặt ứng dụng Android khi người dùng đã từ chối quyền vĩnh viễn.
  Future<bool> openAppPermissionSettings() => _openSettings();

  @override
  Future<void> startListening() async {
    if (_isDisposed) {
      return;
    }
    if (_status.isListening && _audioSubscription != null) {
      return;
    }

    final PermissionStatus permission = await _requestPermission();
    if (_isDisposed) {
      return;
    }

    if (permission.isPermanentlyDenied || permission.isRestricted) {
      _permissionState = MicrophonePermissionState.permanentlyDenied;
      _lastErrorMessage =
          'Quyền micrô bị từ chối vĩnh viễn. Hãy bật quyền Micrô trong Cài đặt ứng dụng.';
      _status = ListeningStatus.paused;
      _updateSignalDbfs(null);
      return;
    }

    if (!permission.isGranted) {
      _permissionState = MicrophonePermissionState.denied;
      _lastErrorMessage =
          'Cần cấp quyền micrô (RECORD_AUDIO) để theo dõi âm thanh trực tiếp.';
      _status = ListeningStatus.paused;
      _updateSignalDbfs(null);
      return;
    }

    _permissionState = MicrophonePermissionState.granted;
    _lastErrorMessage = null;
    _eventDetector.reset();

    final RecordConfig config = RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: sampleRate,
      numChannels: 1,
      autoGain: false,
      echoCancel: false,
      noiseSuppress: false,
    );

    try {
      final Stream<Uint8List> pcmStream = _startPcmStream != null
          ? await _startPcmStream(config)
          : await (_recorder ??= AudioRecorder()).startStream(config);

      if (_isDisposed) {
        await _stopAudioCapture();
        return;
      }

      _lastEmitTime = null;
      _pendingMaxNormalized = 0.0;
      _pendingPeakDbfs = null;
      _status = ListeningStatus.listening;

      _audioSubscription = pcmStream.listen(
        _handlePcmChunk,
        onError: (Object error) {
          if (_isDisposed) {
            return;
          }
          _permissionState = MicrophonePermissionState.unavailable;
          _lastErrorMessage =
              'Luồng thu âm từ micrô bị gián đoạn. Hãy thử tiếp tục lại.';
          _status = ListeningStatus.paused;
          _updateSignalDbfs(null);
        },
        onDone: () {
          if (!_isDisposed && _status.isListening) {
            _status = ListeningStatus.paused;
            _updateSignalDbfs(null);
          }
        },
        cancelOnError: true,
      );
    } catch (_) {
      _permissionState = MicrophonePermissionState.unavailable;
      _lastErrorMessage =
          'Không thể mở micrô trên thiết bị hiện tại. Hãy kiểm tra micrô hoặc quyền hệ thống.';
      _status = ListeningStatus.paused;
      _updateSignalDbfs(null);
      await _stopAudioCapture();
    }
  }

  @override
  Future<void> pauseListening() async {
    if (_isDisposed) {
      return;
    }
    _status = ListeningStatus.paused;
    _eventDetector.reset();
    _updateSignalDbfs(null);
    await _stopAudioCapture();
  }

  @override
  Future<void> updateSensitivity(SensitivityLevel level) async {
    _sensitivity = level;
    _eventDetector.reset();
  }

  @override
  Future<void> updateTrackedCategories(Set<String> categoryIds) async {
    _trackedCategoryIds = Set<String>.from(categoryIds);
  }

  @override
  Future<void> updateBackgroundListening(bool enabled) async {
    // Giai đoạn giữa kỳ chưa triển khai Foreground Service; chỉ lưu cờ cấu hình.
    _backgroundListeningEnabled = enabled;
  }

  void _handlePcmChunk(Uint8List chunk) {
    if (_isDisposed || !_status.isListening || chunk.isEmpty) {
      return;
    }

    final DateTime now = _nowProvider();
    final AudioSignalMetrics metrics = AudioSignalProcessor.analyzePcm16Bytes(
      chunk,
      _sensitivity,
    );

    if (metrics.normalizedLevel >= _pendingMaxNormalized) {
      _pendingMaxNormalized = metrics.normalizedLevel;
    }
    if (_pendingPeakDbfs == null || metrics.dbfs > _pendingPeakDbfs!) {
      _pendingPeakDbfs = metrics.dbfs;
    }

    List<double> latestWaveform = _waveformBuffer.snapshot;
    if (_lastEmitTime == null ||
        now.difference(_lastEmitTime!) >= uiEmitInterval) {
      _lastEmitTime = now;
      latestWaveform = _waveformBuffer.push(_pendingMaxNormalized);
      final double? dbfsToEmit = _pendingPeakDbfs;
      _pendingMaxNormalized = 0.0;
      _pendingPeakDbfs = null;

      _updateSignalDbfs(dbfsToEmit);
      if (!_waveformController.isClosed) {
        _waveformController.add(latestWaveform);
      }
    }

    // Chuyển khung PCM16 + metrics sang bộ phát hiện (giữa kỳ: ngưỡng dBFS -> `loud_sound`,
    // cuối kỳ: thay thế bằng YAMNet/TFLite phân loại 5 loại âm thanh).
    final SoundEvent? detectedEvent = _eventDetector.processFrame(
      pcmBytes: chunk,
      metrics: metrics,
      waveformSnapshot: latestWaveform,
      sensitivity: _sensitivity,
      trackedCategoryIds: _trackedCategoryIds,
      timestamp: now,
    );

    if (detectedEvent != null && !_eventController.isClosed) {
      _eventController.add(detectedEvent);
    }
  }

  void _updateSignalDbfs(double? value) {
    _currentSignalDbfs = value;
    if (!_dbfsController.isClosed) {
      _dbfsController.add(value);
    }
  }

  Future<void> _stopAudioCapture() async {
    final StreamSubscription<Uint8List>? sub = _audioSubscription;
    _audioSubscription = null;
    if (sub != null) {
      await sub.cancel();
    }

    try {
      if (_stopPcmStream != null) {
        await _stopPcmStream();
      } else if (_recorder != null && await _recorder!.isRecording()) {
        await _recorder!.stop();
      }
    } catch (_) {
      // Bỏ qua lỗi khi phiên thu âm đã tự đóng từ phía hệ thống.
    }
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    _status = ListeningStatus.paused;
    await _stopAudioCapture();
    if (_startPcmStream == null && _recorder != null) {
      try {
        await _recorder!.dispose();
      } catch (_) {}
      _recorder = null;
    }
    await _waveformController.close();
    await _eventController.close();
    await _dbfsController.close();
  }

  static Future<PermissionStatus> _defaultRequestPermission() async {
    final PermissionStatus current = await Permission.microphone.status;
    if (current.isGranted) {
      return current;
    }
    return Permission.microphone.request();
  }
}

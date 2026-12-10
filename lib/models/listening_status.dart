/// Trạng thái lắng nghe của hệ thống nhận diện âm thanh.
enum ListeningStatus {
  listening,
  paused;

  bool get isListening => this == ListeningStatus.listening;

  String get badgeLabel => switch (this) {
    ListeningStatus.listening => 'ĐANG LẮNG NGHE',
    ListeningStatus.paused => 'ĐÃ TẠM DỪNG',
  };

  String get microphoneCaption => switch (this) {
    ListeningStatus.listening => 'Micrô đang hoạt động',
    ListeningStatus.paused => 'Micrô đã tạm dừng',
  };

  String get actionButtonLabel => switch (this) {
    ListeningStatus.listening => 'Tạm dừng nhận diện',
    ListeningStatus.paused => 'Tiếp tục nhận diện',
  };
}

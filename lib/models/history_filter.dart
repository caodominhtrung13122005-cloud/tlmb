/// Bộ lọc danh sách trên màn hình Loại âm thanh (Tất cả / Đang theo dõi).
enum SoundCategoryFilter {
  all,
  followingOnly;

  String get label => switch (this) {
    SoundCategoryFilter.all => 'Tất cả',
    SoundCategoryFilter.followingOnly => 'Đang theo dõi',
  };
}

/// Bộ lọc khoảng thời gian trên màn hình Lịch sử (Hôm nay / 7 ngày).
enum HistoryTimeRange {
  today,
  sevenDays;

  String get label => switch (this) {
    HistoryTimeRange.today => 'Hôm nay',
    HistoryTimeRange.sevenDays => '7 ngày',
  };
}

/// Trạng thái lọc kết hợp của màn hình Lịch sử (thời gian + loại âm thanh).
class HistoryFilter {
  const HistoryFilter({
    this.timeRange = HistoryTimeRange.today,
    this.categoryId,
  });

  final HistoryTimeRange timeRange;

  /// `null` nghĩa là chọn "Tất cả loại".
  final String? categoryId;

  bool get hasCategoryFilter => categoryId != null;

  HistoryFilter copyWith({
    HistoryTimeRange? timeRange,
    String? categoryId,
    bool clearCategory = false,
  }) {
    return HistoryFilter(
      timeRange: timeRange ?? this.timeRange,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
    );
  }
}

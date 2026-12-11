/// Tiện ích định dạng ngày giờ tiếng Việt ngắn gọn theo thiết kế Figma.
class DateFormatters {
  DateFormatters._();

  /// Định dạng giờ phút 24h, ví dụ `09:38`.
  static String formatTime(DateTime dateTime) {
    final String hour = dateTime.hour.toString().padLeft(2, '0');
    final String minute = dateTime.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  /// Định dạng ngày tương đối + giờ, ví dụ `Hôm nay · 09:38` hoặc `Hôm qua · 18:52`.
  static String formatRelativeDateTime(DateTime dateTime, {DateTime? now}) {
    final DateTime reference = now ?? DateTime.now();
    final DateTime today = DateTime(
      reference.year,
      reference.month,
      reference.day,
    );
    final DateTime yesterday = today.subtract(const Duration(days: 1));
    final DateTime target = DateTime(
      dateTime.year,
      dateTime.month,
      dateTime.day,
    );

    final String dayLabel;
    if (target == today) {
      dayLabel = 'Hôm nay';
    } else if (target == yesterday) {
      dayLabel = 'Hôm qua';
    } else {
      final String day = dateTime.day.toString().padLeft(2, '0');
      final String month = dateTime.month.toString().padLeft(2, '0');
      dayLabel = '$day/$month/${dateTime.year}';
    }

    return '$dayLabel · ${formatTime(dateTime)}';
  }
}

import 'package:material_ui/material_ui.dart';

/// Bảng màu chuẩn cho ứng dụng Nhận diện âm thanh (tông trắng - tím theo Figma).
class AppColors {
  AppColors._();

  // Nền & bề mặt
  static const Color background = Color(0xFFF5F6FA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color borderSubtle = Color(0xFFECEEF5);

  // Tím chủ đạo
  static const Color primary = Color(0xFF684F9B);
  static const Color primaryPaused = Color(0xFF76668C);
  static const Color primarySoft = Color(0xFFEFE8FA);
  static const Color primaryLight = Color(0xFF9C89C2);

  // Chữ
  static const Color textPrimary = Color(0xFF1D2236);
  static const Color textSecondary = Color(0xFF6E748A);
  static const Color textOnPrimary = Color(0xFFFFFFFF);
  static const Color textOnPrimaryMuted = Color(0xD9FFFFFF);

  // Điều khiển (Chip, Switch, Slider)
  static const Color chipInactiveBackground = Color(0xFFE9ECF3);
  static const Color switchInactiveTrack = Color(0xFFD6DCE6);
  static const Color sliderInactiveTrack = Color(0xFFE2E6F0);

  // Màu nhấn thống kê & phân loại sự kiện
  static const Color accentBlue = Color(0xFF2563EB);
  static const Color accentOrange = Color(0xFFC97A2B);
  static const Color accentGreen = Color(0xFF1E8E5A);
  static const Color accentRed = Color(0xFFD64550);

  // Sóng âm trên Hero Card
  static const Color waveformActive = Color(0xE6FFFFFF);
  static const Color waveformPaused = Color(0x52FFFFFF);

  // Đổ bóng nhẹ cho card / thanh điều hướng nổi
  static const Color softShadow = Color(0x141D2236);
}

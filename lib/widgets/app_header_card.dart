import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_text_styles.dart';

/// Header card trắng bo tròn dùng chung ở đầu cả 5 màn hình theo Figma.
/// Khi ứng dụng đang chạy dữ liệu giả lập (Mock), hiển thị thêm chỉ báo
/// gọn gàng "Demo" ở góc phải để phân biệt rõ với cảm biến thật.
class AppHeaderCard extends StatelessWidget {
  const AppHeaderCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.isDemoMode = false,
  });

  final String title;
  final String subtitle;
  final bool isDemoMode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          const _HeaderWaveIcon(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.screenTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.screenSubtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (isDemoMode) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Demo',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeaderWaveIcon extends StatelessWidget {
  const _HeaderWaveIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: CustomPaint(
          size: const Size(20, 18),
          painter: _MiniWavePainter(),
        ),
      ),
    );
  }
}

class _MiniWavePainter extends CustomPainter {
  static const List<double> _heights = <double>[0.38, 0.72, 1.0, 0.72, 0.38];

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    final double step = size.width / (_heights.length + 1);
    final double centerY = size.height / 2;

    for (int i = 0; i < _heights.length; i++) {
      final double x = step * (i + 1);
      final double halfBar = (size.height * _heights[i]) / 2;
      canvas.drawLine(
        Offset(x, centerY - halfBar),
        Offset(x, centerY + halfBar),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

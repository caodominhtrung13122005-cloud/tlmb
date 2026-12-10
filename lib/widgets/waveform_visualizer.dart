import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';

/// Dải thanh sóng âm dọc màu trắng vẽ bằng CustomPainter theo thiết kế Figma.
/// Khi `isActive == true`, các thanh sáng rõ và cập nhật theo luồng `samples`.
/// Khi `isActive == false` (Đã tạm dừng), các thanh mờ đi và đứng yên.
class WaveformVisualizer extends StatelessWidget {
  const WaveformVisualizer({
    super.key,
    required this.samples,
    this.isActive = true,
    this.height = 54,
  });

  final List<double> samples;
  final bool isActive;
  final double height;

  @override
  Widget build(BuildContext context) {
    final Color barColor = isActive
        ? AppColors.waveformActive
        : AppColors.waveformPaused;

    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(
        painter: _WaveformPainter(samples: samples, color: barColor),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({required this.samples, required this.color});

  final List<double> samples;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty || size.width <= 0 || size.height <= 0) {
      return;
    }

    final int count = samples.length;
    final double slotWidth = size.width / count;
    final double barWidth = (slotWidth * 0.42).clamp(2.2, 4.0);
    final double centerY = size.height / 2;

    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = barWidth
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < count; i++) {
      final double amplitude = samples[i].clamp(0.12, 1.0);
      final double halfHeight = ((size.height - barWidth) * amplitude) / 2;
      final double x = slotWidth * i + slotWidth / 2;

      canvas.drawLine(
        Offset(x, centerY - halfHeight),
        Offset(x, centerY + halfHeight),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.samples != samples;
  }
}

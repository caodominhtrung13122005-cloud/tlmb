import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_text_styles.dart';

/// Ô chỉ số thống kê (04 Loại theo dõi / 02 Phát hiện gần đây / 01 Cảnh báo mới).
class StatMetricCard extends StatelessWidget {
  const StatMetricCard({
    super.key,
    required this.value,
    required this.label,
    required this.valueColor,
    this.onTap,
  });

  final int value;
  final String label;
  final Color valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String formatted = value.toString().padLeft(2, '0');

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatted,
                style: AppTextStyles.statValue.copyWith(color: valueColor),
                maxLines: 1,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: AppTextStyles.statLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

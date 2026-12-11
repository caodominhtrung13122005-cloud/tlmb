import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/history_filter.dart';
import '../../models/sound_category.dart';
import '../../models/sound_event.dart';
import '../../state/app_controller.dart';
import '../../widgets/app_header_card.dart';
import '../../widgets/filter_chip_pill.dart';
import '../../widgets/sound_event_tile.dart';

/// Màn hình 4: Lịch sử (Tab `Lịch sử`).
/// Hỗ trợ 4 tổ hợp lọc theo Figma (Hôm nay / 7 ngày kết hợp Tất cả loại / Chuông cửa...)
/// thông qua Bottom Sheet chọn loại âm thanh.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final HistoryFilter filter = controller.historyFilter;
    final List<HistorySection> sections = controller.groupedHistorySections;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
      children: [
        AppHeaderCard(
          title: 'Lịch sử',
          subtitle: 'Xem lại âm thanh đã phát hiện.',
          isDemoMode: controller.isUsingMockData,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChipPill(
              label: HistoryTimeRange.today.label,
              isSelected: filter.timeRange == HistoryTimeRange.today,
              onTap: () =>
                  controller.setHistoryTimeRange(HistoryTimeRange.today),
            ),
            FilterChipPill(
              label: HistoryTimeRange.sevenDays.label,
              isSelected: filter.timeRange == HistoryTimeRange.sevenDays,
              onTap: () =>
                  controller.setHistoryTimeRange(HistoryTimeRange.sevenDays),
            ),
            FilterChipPill(
              label: controller.selectedHistoryCategoryLabel,
              isSelected: filter.hasCategoryFilter,
              onTap: () => _showCategoryPickerSheet(context),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (sections.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Text(
              'Không có sự kiện nào phù hợp với bộ lọc hiện tại.',
              style: AppTextStyles.cardSubtitle,
              textAlign: TextAlign.center,
            ),
          )
        else
          ...List<Widget>.generate(sections.length, (int sectionIndex) {
            final HistorySection section = sections[sectionIndex];
            return Padding(
              padding: EdgeInsets.only(
                bottom: sectionIndex == sections.length - 1 ? 0 : 18,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          section.title,
                          style: AppTextStyles.sectionTitle,
                        ),
                      ),
                      if (sectionIndex == 0)
                        TextButton(
                          onPressed: () => _confirmClearHistory(context),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.textSecondary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Xóa lịch sử',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...List<Widget>.generate(section.events.length, (int idx) {
                    final SoundEvent event = section.events[idx];
                    final String timeText = DateFormatters.formatTime(
                      event.detectedAt,
                    );
                    final String subtitle = event.alertSent
                        ? '$timeText · Đã gửi cảnh báo'
                        : timeText;

                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: idx == section.events.length - 1 ? 0 : 10,
                      ),
                      child: SoundEventTile(
                        title: event.title,
                        subtitle: subtitle,
                        onTap: () => _showEventDetailSheet(context, event),
                      ),
                    );
                  }),
                ],
              ),
            );
          }),
      ],
    );
  }

  Future<void> _showCategoryPickerSheet(BuildContext context) {
    final String? selectedId = controller.historyFilter.categoryId;
    final List<SoundCategory> categories = controller.categories;

    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text(
                    'Chọn loại âm thanh',
                    style: AppTextStyles.sectionTitle,
                  ),
                ),
                _CategorySheetOption(
                  title: 'Tất cả loại',
                  subtitle: 'Hiển thị mọi âm thanh đã ghi nhận',
                  isSelected: selectedId == null,
                  onTap: () {
                    controller.clearHistoryCategoryFilter();
                    Navigator.of(sheetContext).pop();
                  },
                ),
                const SizedBox(height: 8),
                ...categories.map((SoundCategory category) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _CategorySheetOption(
                      title: category.name,
                      subtitle: category.isSupported
                          ? category.description
                          : '${category.description} · Chờ AI cuối kỳ',
                      isSelected: selectedId == category.id,
                      onTap: () {
                        controller.setHistoryCategory(category.id);
                        Navigator.of(sheetContext).pop();
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmClearHistory(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Xóa lịch sử sự kiện?'),
          content: const Text(
            'Toàn bộ sự kiện đã lưu trong cơ sở dữ liệu sẽ bị xóa.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Hủy'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Xóa'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await controller.clearHistory();
    }
  }

  Future<void> _showEventDetailSheet(BuildContext context, SoundEvent event) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: AppTextStyles.screenTitle),
                const SizedBox(height: 6),
                Text(
                  DateFormatters.formatRelativeDateTime(event.detectedAt),
                  style: AppTextStyles.cardSubtitle,
                ),
                const SizedBox(height: 12),
                Text(
                  event.alertSent
                      ? 'Trạng thái: Đã gửi cảnh báo'
                      : 'Trạng thái: Chỉ lưu lịch sử (đã tắt thông báo & rung)',
                  style: AppTextStyles.cardTitle,
                ),
                if (event.decibelLevel != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Mức tín hiệu đo được: ${event.decibelLevel!.toStringAsFixed(1)} dBFS',
                    style: AppTextStyles.cardSubtitle,
                  ),
                ],
                if (controller.isUsingMockData) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Dữ liệu mẫu ở chế độ Demo phục vụ kiểm thử giao diện.',
                    style: AppTextStyles.cardSubtitle,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CategorySheetOption extends StatelessWidget {
  const _CategorySheetOption({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.primarySoft : AppColors.background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.cardTitle.copyWith(
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: AppTextStyles.cardSubtitle),
                  ],
                ),
              ),
              if (isSelected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

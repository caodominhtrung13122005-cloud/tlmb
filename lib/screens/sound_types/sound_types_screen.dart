import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/history_filter.dart';
import '../../models/sound_category.dart';
import '../../state/app_controller.dart';
import '../../widgets/app_header_card.dart';
import '../../widgets/filter_chip_pill.dart';
import '../../widgets/sound_switch_tile.dart';

/// Màn hình 2: Loại âm thanh (Tab `Âm thanh`).
/// Hỗ trợ bộ lọc "Tất cả" và trạng thái tương tác 2: "Đang theo dõi".
class SoundTypesScreen extends StatelessWidget {
  const SoundTypesScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final List<SoundCategory> items = controller.filteredCategories;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
      children: [
        AppHeaderCard(
          title: 'Loại âm thanh',
          subtitle: 'Chọn âm thanh bạn muốn theo dõi.',
          isDemoMode: controller.isUsingMockData,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterChipPill(
              label: SoundCategoryFilter.all.label,
              isSelected: controller.categoryFilter == SoundCategoryFilter.all,
              onTap: () =>
                  controller.setCategoryFilter(SoundCategoryFilter.all),
            ),
            FilterChipPill(
              label: SoundCategoryFilter.followingOnly.label,
              isSelected:
                  controller.categoryFilter ==
                  SoundCategoryFilter.followingOnly,
              onTap: () => controller.setCategoryFilter(
                SoundCategoryFilter.followingOnly,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (items.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Text(
              'Chưa có loại âm thanh nào đang được theo dõi.',
              style: AppTextStyles.cardSubtitle,
              textAlign: TextAlign.center,
            ),
          )
        else
          ...List<Widget>.generate(items.length, (int index) {
            final SoundCategory category = items[index];
            return Padding(
              padding: EdgeInsets.only(bottom: index == items.length - 1 ? 0 : 10),
              child: SoundSwitchTile(
                title: category.name,
                subtitle: category.isSupported
                    ? category.description
                    : '${category.description} · Chưa hỗ trợ AI',
                value: category.isEnabled,
                enabled: category.isSupported,
                badgeLabel: category.isSupported ? null : 'Chờ AI',
                onChanged: (bool enabled) =>
                    controller.setCategoryEnabled(category.id, enabled),
                onDisabledTap: () {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(
                          'Nhận diện "${category.name}" sẽ được tích hợp bằng AI ở giai đoạn cuối kỳ.',
                        ),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                },
              ),
            );
          }),
      ],
    );
  }
}

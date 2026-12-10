import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/detection_settings.dart';
import '../../state/app_controller.dart';
import '../../widgets/app_header_card.dart';
import '../../widgets/navigation_option_tile.dart';
import '../../widgets/sound_switch_tile.dart';

/// Màn hình 5: Cài đặt (Tab `Cài đặt`).
/// Hỗ trợ 3 mức độ nhạy (Thấp / Trung bình / Cao - Trạng thái tương tác 6 & 7)
/// cùng các tùy chọn Thông báo đẩy, Rung, Lắng nghe nền và Loại âm thanh.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final DetectionSettings settings = controller.settings;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
      children: [
        AppHeaderCard(
          title: 'Cài đặt',
          subtitle: 'Điều chỉnh cách ứng dụng lắng nghe.',
          isDemoMode: controller.isUsingMockData,
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Độ nhạy nhận diện', style: AppTextStyles.cardTitle),
              const SizedBox(height: 4),
              Text(
                settings.sensitivity.label,
                style: AppTextStyles.sensitivityLabel,
              ),
              const SizedBox(height: 6),
              SliderTheme(
                data: Theme.of(context).sliderTheme.copyWith(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
                child: Slider(
                  value: settings.sensitivity.sliderValue,
                  min: 0,
                  max: 2,
                  divisions: 2,
                  label: settings.sensitivity.label,
                  onChanged: controller.setSensitivityFromSlider,
                ),
              ),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Thấp', style: AppTextStyles.cardSubtitle),
                  Text('Cao', style: AppTextStyles.cardSubtitle),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SoundSwitchTile(
          title: 'Thông báo đẩy',
          subtitle: 'Báo ngay khi phát hiện âm thanh',
          value: settings.pushNotificationEnabled,
          onChanged: controller.setPushNotificationEnabled,
        ),
        const SizedBox(height: 10),
        SoundSwitchTile(
          title: 'Rung',
          subtitle: 'Rung khi có cảnh báo mới',
          value: settings.vibrationEnabled,
          onChanged: controller.setVibrationEnabled,
        ),
        const SizedBox(height: 10),
        SoundSwitchTile(
          title: 'Lắng nghe nền',
          subtitle: 'Tiếp tục theo dõi khi thoát màn hình',
          value: settings.backgroundListeningEnabled,
          onChanged: controller.setBackgroundListeningEnabled,
        ),
        const SizedBox(height: 10),
        NavigationOptionTile(
          title: 'Loại âm thanh',
          subtitle: 'Quản lý âm thanh đang theo dõi',
          onTap: controller.openSoundTypesTab,
        ),
      ],
    );
  }
}

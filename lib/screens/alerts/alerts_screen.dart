import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/sound_event.dart';
import '../../services/audio/mock_sound_sensor_service.dart';
import '../../state/app_controller.dart';
import '../../widgets/app_header_card.dart';
import '../../widgets/navigation_option_tile.dart';
import '../../widgets/waveform_visualizer.dart';

/// Màn hình 3: Cảnh báo (Tab `Cảnh báo`).
class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final SoundEvent? alertEvent = controller.latestAlertEvent;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
      children: [
        AppHeaderCard(
          title: 'Cảnh báo',
          subtitle: 'Kiểm tra sự kiện cần chú ý.',
          isDemoMode: controller.isUsingMockData,
        ),
        const SizedBox(height: 14),
        if (alertEvent == null)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Text(
              'Hiện chưa có cảnh báo mới nào.',
              style: AppTextStyles.cardSubtitle,
              textAlign: TextAlign.center,
            ),
          )
        else
          _AlertHeroCard(
            event: alertEvent,
            onOpenHistory: () {
              controller.markAlertAsRead(alertEvent.id);
              controller.openHistoryTab();
            },
          ),
        const SizedBox(height: 20),
        const Text('Cách nhận cảnh báo', style: AppTextStyles.sectionTitle),
        const SizedBox(height: 10),
        NavigationOptionTile(
          title: controller.alertMethodSummary,
          subtitle: 'Quản lý trong Cài đặt',
          onTap: controller.openSettingsTab,
        ),
      ],
    );
  }
}

class _AlertHeroCard extends StatelessWidget {
  const _AlertHeroCard({required this.event, required this.onOpenHistory});

  final SoundEvent event;
  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final List<double> samples = event.waveformSnapshot.isEmpty
        ? MockSoundSensorService.defaultFigmaWaveform
        : event.waveformSnapshot;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              event.isUnreadAlert ? 'Phát hiện mới' : 'Gần đây nhất',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(event.title, style: AppTextStyles.heroTitle),
          const SizedBox(height: 4),
          Text(
            event.decibelLevel != null
                ? '${DateFormatters.formatRelativeDateTime(event.detectedAt)} · ${event.decibelLevel!.toStringAsFixed(1)} dBFS'
                : DateFormatters.formatRelativeDateTime(event.detectedAt),
            style: AppTextStyles.heroCaption,
          ),
          const SizedBox(height: 16),
          WaveformVisualizer(samples: samples, isActive: true, height: 52),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: onOpenHistory,
                borderRadius: BorderRadius.circular(16),
                child: const Center(
                  child: Text(
                    'Mở lịch sử sự kiện',
                    style: AppTextStyles.heroButtonLabel,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/sound_event.dart';
import '../../state/app_controller.dart';
import '../../widgets/app_header_card.dart';
import '../../widgets/sound_event_tile.dart';
import '../../widgets/stat_metric_card.dart';
import '../../widgets/waveform_visualizer.dart';

/// Màn hình 1: Nhận diện âm thanh (Tab `Nghe`).
/// Hỗ trợ trạng thái "Đang lắng nghe" và trạng thái tương tác 1: "Đã tạm dừng".
class ListenScreen extends StatelessWidget {
  const ListenScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final bool isListening = controller.isListening;
    final List<SoundEvent> recentEvents = controller.recentEvents;
    final String? sensorError = controller.sensorErrorMessage;
    final double? signalDbfs = controller.currentSignalDbfs;
    final bool permanentlyDenied =
        controller.isMicrophonePermissionPermanentlyDenied;

    final String heroCaption;
    if (sensorError != null) {
      heroCaption = sensorError;
    } else if (isListening && signalDbfs != null) {
      heroCaption =
          'Micrô đang hoạt động · ${signalDbfs.toStringAsFixed(1)} dBFS';
    } else {
      heroCaption = controller.listeningStatus.microphoneCaption;
    }

    final String actionLabel = permanentlyDenied
        ? 'Mở cài đặt quyền micrô'
        : controller.listeningStatus.actionButtonLabel;

    final VoidCallback actionHandler = permanentlyDenied
        ? controller.openAppPermissionSettings
        : controller.toggleListening;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
      children: [
        AppHeaderCard(
          title: 'Nhận diện âm thanh',
          subtitle: 'Theo dõi âm thanh xung quanh.',
          isDemoMode: controller.isUsingMockData,
        ),
        const SizedBox(height: 14),
        _LiveListeningHeroCard(
          isListening: isListening,
          statusBadgeLabel: controller.listeningStatus.badgeLabel,
          microphoneCaption: heroCaption,
          actionButtonLabel: actionLabel,
          waveformSamples: controller.waveformSamples,
          onToggleListening: actionHandler,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: StatMetricCard(
                value: controller.followedCategoryCount,
                label: 'Loại theo dõi',
                valueColor: AppColors.accentBlue,
                onTap: controller.openSoundTypesTab,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatMetricCard(
                value: controller.recentEventCount,
                label: 'Phát hiện gần đây',
                valueColor: AppColors.accentOrange,
                onTap: controller.openHistoryTab,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: StatMetricCard(
                value: controller.unreadAlertCount,
                label: 'Cảnh báo mới',
                valueColor: AppColors.accentGreen,
                onTap: () => controller.setCurrentTab(AppController.tabAlerts),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Phát hiện gần đây',
                style: AppTextStyles.sectionTitle,
              ),
            ),
            Material(
              color: AppColors.chipInactiveBackground,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: controller.openHistoryTab,
                borderRadius: BorderRadius.circular(16),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    'Xem tất cả',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (recentEvents.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Text(
              'Chưa có sự kiện âm thanh nào được ghi nhận.',
              style: AppTextStyles.cardSubtitle,
              textAlign: TextAlign.center,
            ),
          )
        else
          ...List<Widget>.generate(recentEvents.length, (int index) {
            final SoundEvent event = recentEvents[index];
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == recentEvents.length - 1 ? 0 : 10,
              ),
              child: SoundEventTile(
                title: event.title,
                subtitle: DateFormatters.formatRelativeDateTime(
                  event.detectedAt,
                ),
                accentColor: Color(event.accentColorValue),
                onTap: () => controller.setCurrentTab(AppController.tabAlerts),
              ),
            );
          }),
      ],
    );
  }
}

class _LiveListeningHeroCard extends StatelessWidget {
  const _LiveListeningHeroCard({
    required this.isListening,
    required this.statusBadgeLabel,
    required this.microphoneCaption,
    required this.actionButtonLabel,
    required this.waveformSamples,
    required this.onToggleListening,
  });

  final bool isListening;
  final String statusBadgeLabel;
  final String microphoneCaption;
  final String actionButtonLabel;
  final List<double> waveformSamples;
  final VoidCallback onToggleListening;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: isListening ? AppColors.primary : AppColors.primaryPaused,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: isListening
                      ? AppColors.textOnPrimary
                      : AppColors.textOnPrimaryMuted,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(statusBadgeLabel, style: AppTextStyles.heroStatus),
            ],
          ),
          const SizedBox(height: 10),
          const Text('Âm thanh trực tiếp', style: AppTextStyles.heroTitle),
          const SizedBox(height: 16),
          WaveformVisualizer(
            samples: waveformSamples,
            isActive: isListening,
            height: 54,
          ),
          const SizedBox(height: 14),
          Text(microphoneCaption, style: AppTextStyles.heroCaption),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: onToggleListening,
                borderRadius: BorderRadius.circular(16),
                child: Center(
                  child: Text(
                    actionButtonLabel,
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

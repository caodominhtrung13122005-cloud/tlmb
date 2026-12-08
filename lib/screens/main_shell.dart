import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../state/app_controller.dart';
import '../../widgets/floating_bottom_nav.dart';
import 'alerts/alerts_screen.dart';
import 'history/history_screen.dart';
import 'listen/listen_screen.dart';
import 'settings/settings_screen.dart';
import 'sound_types/sound_types_screen.dart';

/// Khung điều hướng chính chứa 5 màn hình và thanh Floating Bottom Navigation.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? child) {
        if (!controller.isInitialized) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        return Scaffold(
          extendBody: true,
          body: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: controller.currentTabIndex,
              children: [
                ListenScreen(controller: controller),
                SoundTypesScreen(controller: controller),
                AlertsScreen(controller: controller),
                HistoryScreen(controller: controller),
                SettingsScreen(controller: controller),
              ],
            ),
          ),
          bottomNavigationBar: FloatingBottomNavigation(
            currentIndex: controller.currentTabIndex,
            onTap: controller.setCurrentTab,
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/qonversion_service.dart';
import '../../../core/data/tracks_data.dart';
import '../controllers/home_controller.dart';
import 'home_screen.dart';
import '../../favourites/views/favourites_screen.dart';
import '../../player/views/player_screen.dart';
import '../../water_eject/views/water_eject_screen.dart';
import '../../settings/views/settings_screen.dart';
import '../widgets/studio.dart';
import '../library_copy.dart';
import '../../../core/services/analytics_service.dart';

class MainShellController extends GetxController {
  final RxInt currentIndex = 0.obs;
  int _navigationVersion = 0;

  @override
  void onReady() {
    super.onReady();
    final arguments = Get.arguments;
    if (arguments is! Map || arguments['browseOnly'] != true) {
      _openStartingChoice();
    }
  }

  Future<void> _openStartingChoice() async {
    final navigationVersion = _navigationVersion;
    final prefs = await SharedPreferences.getInstance();
    if (isClosed ||
        navigationVersion != _navigationVersion ||
        !Get.isRegistered<QonversionService>() ||
        !Get.find<QonversionService>().hasAccess) {
      return;
    }
    final goal = prefs.getString('primary_goal');
    if (goal == null) return;
    if (goal == 'speaker-check') {
      final seconds = switch (prefs.getString('preferred_duration')) {
        'water-30' => 30,
        'water-60' => 60,
        _ => 15,
      };
      Get.find<AudioService>().preferredWaterSeconds.value = seconds;
      changeTab(3);
      return;
    }
    final categoryId = goal == 'focus'
        ? 'mental_focus'
        : prefs.getString('session_context') == 'before-bed'
        ? 'deep_rest'
        : 'calm_relaxation';
    final matches = TracksData.getAllCategories().where(
      (c) => c.id == categoryId,
    );
    if (matches.isNotEmpty && Get.isRegistered<HomeController>()) {
      Get.find<HomeController>().selectCategory(matches.first);
    }
    final sound = prefs.getString('preferred_sound_id');
    final tracks = TracksData.getAllTracks().where((t) => t.id == sound);
    if (tracks.isNotEmpty) {
      final track = tracks.first;
      await Get.find<AudioService>().setFrequency(
        track.frequency,
        name: track.name,
        trackId: track.id,
        newPlaylist:
            TracksData.getCategoryById(track.categoryId)?.tracks ??
            TracksData.getAllTracks(),
      );
      if (isClosed || navigationVersion != _navigationVersion) return;
      final minutes = switch (prefs.getString('preferred_duration')) {
        'timer-15' => 15,
        'timer-30' => 30,
        'timer-60' => 60,
        _ => 0,
      };
      if (minutes > 0) Get.find<AudioService>().setTimer(minutes);
      if (!isClosed && navigationVersion == _navigationVersion) changeTab(2);
    } else if (goal == 'frequencies') {
      changeTab(2);
    }
  }

  void changeTab(int index) {
    if (index < 0 || index > 4) return;
    _navigationVersion++;
    if (index == currentIndex.value) return;
    currentIndex.value = index;
    if (index == 4 && Get.isRegistered<AnalyticsService>()) {
      Get.find<AnalyticsService>().logEvent('Settings_Open');
    }
  }
}

class MainShell extends StatelessWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(MainShellController());

    final List<Widget> screens = [
      const HomeScreen(),
      const FavouritesScreen(),
      const PlayerScreen(),
      const WaterEjectScreen(),
      const SettingsScreen(),
    ];

    // Browsing is available without a subscription. AudioService remains
    // authoritative for every playback entry point, including native controls.
    return Theme(
      data: Studio.theme,
      child: Scaffold(
        body: Obx(
          () => IndexedStack(
            index: controller.currentIndex.value,
            children: [
              for (var i = 0; i < screens.length; i++)
                TickerMode(
                  enabled: controller.currentIndex.value == i,
                  child: screens[i],
                ),
            ],
          ),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Obx(() {
              final audio = Get.find<AudioService>();
              if (controller.currentIndex.value == 2 ||
                  (!audio.isPlaying.value && !audio.isLoading.value)) {
                return const SizedBox.shrink();
              }
              return ListTile(
                tileColor: Studio.surface,
                onTap: () => controller.changeTab(2),
                title: Text(
                  soundName(
                    audio.currentTrackId.value,
                    audio.currentTrackName.value,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: audio.isLoading.value
                      ? 'stop'.tr
                      : audio.isPlaying.value
                      ? 'pause'.tr
                      : 'play'.tr,
                  onPressed: audio.togglePlay,
                  icon: Icon(
                    audio.isLoading.value
                        ? Icons.close
                        : audio.isPlaying.value
                        ? Icons.pause
                        : Icons.play_arrow,
                  ),
                ),
              );
            }),
            Obx(
              // Compact navigation labels stay bounded like native tab bars;
              // content above still respects the full accessibility text size.
              () => MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1,
                child: NavigationBar(
                  selectedIndex: controller.currentIndex.value,
                  onDestinationSelected: controller.changeTab,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                  labelTextStyle: WidgetStateProperty.resolveWith(
                    (states) => TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: FontWeight.w500,
                      color: states.contains(WidgetState.selected)
                          ? const Color(0xFFF5F7FA)
                          : Studio.muted,
                    ),
                  ),
                  destinations: [
                    NavigationDestination(
                      key: const ValueKey('nav-home'),
                      tooltip: 'home'.tr,
                      icon: const Icon(Icons.home_outlined),
                      selectedIcon: const Icon(Icons.home),
                      label: 'tab_home'.tr,
                    ),
                    NavigationDestination(
                      key: const ValueKey('nav-favorites'),
                      tooltip: 'favorites'.tr,
                      icon: const Icon(Icons.favorite_outline),
                      selectedIcon: const Icon(Icons.favorite),
                      label: 'tab_favorites'.tr,
                    ),
                    NavigationDestination(
                      key: const ValueKey('nav-player'),
                      tooltip: 'player'.tr,
                      icon: const Icon(Icons.play_circle_outline),
                      selectedIcon: const Icon(Icons.play_circle),
                      label: 'tab_player'.tr,
                    ),
                    NavigationDestination(
                      key: const ValueKey('nav-water'),
                      tooltip: 'water_eject'.tr,
                      icon: const Icon(Icons.water_drop_outlined),
                      selectedIcon: const Icon(Icons.water_drop),
                      label: 'tab_water'.tr,
                    ),
                    NavigationDestination(
                      key: const ValueKey('nav-more'),
                      tooltip: 'more'.tr,
                      icon: const Icon(Icons.more_horiz),
                      selectedIcon: const Icon(Icons.more_horiz),
                      label: 'tab_more'.tr,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

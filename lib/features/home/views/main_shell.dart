import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/qonversion_service.dart';
import '../../../core/data/tracks_data.dart';
import '../controllers/home_controller.dart';
import '../../subscription/views/locked_screen.dart';
import 'home_screen.dart';
import '../../favourites/views/favourites_screen.dart';
import '../../player/views/player_screen.dart';
import '../../water_eject/views/water_eject_screen.dart';
import '../../settings/views/settings_screen.dart';

class MainShellController extends GetxController {
  final RxInt currentIndex = 0.obs;

  @override
  void onReady() {
    super.onReady();
    _openStartingChoice();
  }

  Future<void> _openStartingChoice() async {
    final prefs = await SharedPreferences.getInstance();
    if (isClosed ||
        !Get.isRegistered<QonversionService>() ||
        !Get.find<QonversionService>().hasAccess) {
      return;
    }
    final goal = prefs.getString('primary_goal');
    if (goal == null) return;
    if (goal == 'speaker-check') {
      changeTab(3);
      return;
    }
    if (goal == 'frequencies') {
      changeTab(2);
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
      );
      if (!isClosed) changeTab(2);
    }
  }

  void changeTab(int index) {
    currentIndex.value = index;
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

    return Obx(() {
      if (!Get.isRegistered<QonversionService>() ||
          !Get.find<QonversionService>().hasAccess) {
        return const LockedScreen();
      }
      return Scaffold(
        body: Obx(
          () => IndexedStack(
            index: controller.currentIndex.value,
            children: screens,
          ),
        ),
        bottomNavigationBar: Obx(
          () => BottomNavigationBar(
            currentIndex: controller.currentIndex.value,
            onTap: controller.changeTab,
            type: BottomNavigationBarType.fixed,
            items: [
              BottomNavigationBarItem(
                icon: const Icon(Icons.home_outlined),
                activeIcon: const Icon(Icons.home),
                label: 'home'.tr,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.favorite_outline),
                activeIcon: const Icon(Icons.favorite),
                label: 'favorites'.tr,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.play_circle_outline),
                activeIcon: const Icon(Icons.play_circle),
                label: 'player'.tr,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.water_drop_outlined),
                activeIcon: const Icon(Icons.water_drop),
                label: 'water'.tr,
              ),
              BottomNavigationBarItem(
                icon: const Icon(Icons.more_horiz),
                activeIcon: const Icon(Icons.more_horiz),
                label: 'more'.tr,
              ),
            ],
          ),
        ),
      );
    });
  }
}

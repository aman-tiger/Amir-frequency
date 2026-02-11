import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'home_screen.dart';
import '../../favourites/views/favourites_screen.dart';
import '../../player/views/player_screen.dart';
import '../../water_eject/views/water_eject_screen.dart';
import '../../settings/views/settings_screen.dart';

class MainShellController extends GetxController {
  final RxInt currentIndex = 0.obs;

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
              icon: const Icon(Icons.workspace_premium_outlined),
              activeIcon: const Icon(Icons.workspace_premium),
              label: 'pro'.tr,
            ),
          ],
        ),
      ),
    );
  }
}

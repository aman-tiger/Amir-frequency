import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/models/track_model.dart';
import '../controllers/home_controller.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(HomeController());

    return Scaffold(
      appBar: AppBar(
        title: Text('sound_therapy'.tr),
        actions: [
          Obx(() {
            if (controller.isPremiumUser.value) {
              return const SizedBox.shrink();
            }
            return IconButton(
              onPressed: () => Get.toNamed('/paywall'),
              icon: const Icon(Icons.stars, color: AppColors.warning),
            );
          }),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Obx(() {
              if (!controller.isPremiumUser.value) {
                return Column(
                  children: [_buildPremiumCard(), const SizedBox(height: 24)],
                );
              }
              return const SizedBox.shrink();
            }),
            _buildSectionHeader('categories'.tr),
            const SizedBox(height: 12),
            _buildCategories(controller),
            const SizedBox(height: 24),
            _buildSectionHeader('sounds'.tr),
            const SizedBox(height: 12),
            _buildTracksGrid(controller),
          ],
        ),
      ),
    );
  }

  Widget _buildPremiumCard() {
    return GestureDetector(
      onTap: () => Get.toNamed('/paywall'),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primary, AppColors.accent],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'unlock_all_sounds'.tr,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'access_premium'.tr,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: ElevatedButton(
                onPressed: () {
                  Get.toNamed('/paywall');
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                child: Text(
                  'try_free'.tr,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
    );
  }

  Widget _buildCategories(HomeController controller) {
    return Obx(() {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: GestureDetector(
                onTap: () => controller.selectCategory(null),
                child: Chip(
                  label: Text('all'.tr),
                  backgroundColor: controller.isCategorySelected(null)
                      ? AppColors.primary
                      : AppColors.surface,
                  labelStyle: TextStyle(
                    color: controller.isCategorySelected(null)
                        ? Colors.white
                        : AppColors.textSecondary,
                    fontSize: 13,
                  ),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            ...controller.categories.map(
              (category) => Padding(
                padding: const EdgeInsets.only(right: 10),
                child: GestureDetector(
                  onTap: () => controller.selectCategory(category),
                  child: Chip(
                    avatar: Icon(
                      category.icon,
                      size: 16,
                      color: controller.isCategorySelected(category)
                          ? Colors.white
                          : category.color ?? AppColors.textSecondary,
                    ),
                    label: Text(category.name.tr),
                    backgroundColor: controller.isCategorySelected(category)
                        ? AppColors.primary
                        : AppColors.surface,
                    labelStyle: TextStyle(
                      color: controller.isCategorySelected(category)
                          ? Colors.white
                          : AppColors.textSecondary,
                      fontSize: 13,
                    ),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildTracksGrid(HomeController controller) {
    return Obx(() {
      final tracks = controller.displayedTracks;

      if (tracks.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(32.0),
            child: Text('no_sounds'.tr),
          ),
        );
      }

      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: 1.15,
        ),
        itemCount: tracks.length,
        itemBuilder: (context, index) {
          final track = tracks[index];
          return _buildTrackCard(track, controller);
        },
      );
    });
  }

  Widget _buildTrackCard(Track track, HomeController controller) {
    final cardColor = track.color ?? AppColors.primary;

    return GestureDetector(
      onTap: () => controller.onTrackTap(track),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cardColor.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
              color: cardColor.withValues(alpha: 0.1),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cardColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    track.icon ?? Icons.music_note,
                    color: cardColor,
                    size: 22,
                  ),
                ),
                if (!track.isFree)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.workspace_premium,
                      size: 14,
                      color: AppColors.warning,
                    ),
                  ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${track.frequency} Hz',
                  style: TextStyle(
                    fontSize: 11,
                    color: cardColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

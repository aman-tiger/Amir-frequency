import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../home/views/main_shell.dart';
import '../../../core/models/track_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/audio_service.dart';

class FavouritesScreen extends StatelessWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final storageService = Get.find<StorageService>();
    final audioService = Get.find<AudioService>();

    return Scaffold(
      appBar: AppBar(title: Text('favorites'.tr)),
      body: Obx(() {
        if (storageService.favorites.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.favorite_border,
                  size: 64,
                  color: AppColors.textDisabled,
                ),
                const SizedBox(height: 16),
                Text(
                  'no_favorites'.tr,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: storageService.favorites.length,
          itemBuilder: (context, index) {
            final fav = storageService.favorites[index];
            return Dismissible(
              key: Key(fav['id']),
              direction: DismissDirection.endToStart,
              onDismissed: (direction) {
                storageService.removeFavorite(fav['id']);
                Get.snackbar(
                  'success'.tr,
                  'removed_from_favorites'.tr,
                  snackPosition: SnackPosition.BOTTOM,
                  backgroundColor: AppColors.surface,
                  colorText: AppColors.textPrimary,
                  margin: const EdgeInsets.all(20),
                  duration: const Duration(seconds: 2),
                );
              },
              background: Container(
                margin: const EdgeInsets.only(bottom: 12),
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                decoration: BoxDecoration(
                  color: AppColors.error.withOpacity(0.8),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      'delete'.tr,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Icon(Icons.delete_outline, color: Colors.white),
                  ],
                ),
              ),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Icon(Icons.waves, color: Colors.white, size: 20),
                  ),
                  title: Text(
                    fav['name'],
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('${fav['frequency']} Hz'),
                  trailing: Obx(() {
                    final isCurrent =
                        !audioService.isWaterEjecting.value &&
                        audioService.binauralFrequency.value ==
                            fav['frequency'];
                    final isPlaying = isCurrent && audioService.isPlaying.value;
                    return IconButton(
                      icon: Icon(
                        isPlaying
                            ? Icons.stop_circle
                            : Icons.play_circle_filled,
                        color: AppColors.primary,
                        size: 32,
                      ),
                      onPressed: () {
                        if (isCurrent && audioService.isPlaying.value) {
                          audioService.stopPlayback();
                        } else {
                          final favTracks = storageService.favorites
                              .map(
                                (f) => Track(
                                  id: f['id'],
                                  name: f['name'],
                                  frequency: f['frequency'],
                                  categoryId: 'favourites',
                                ),
                              )
                              .toList();

                          audioService.playFrequency(
                            fav['frequency'],
                            name: fav['name'],
                            trackId: fav['id'],
                            newPlaylist: favTracks,
                          );

                          final shellController =
                              Get.find<MainShellController>();
                          shellController.changeTab(2);
                        }
                      },
                    );
                  }),
                ),
              ),
            );
          },
        );
      }),
    );
  }
}

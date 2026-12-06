import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/models/track_model.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/qonversion_service.dart';
import '../../home/library_copy.dart';
import '../../home/views/main_shell.dart';
import '../../home/widgets/studio.dart';
import '../../home/widgets/sound_wave_art.dart';

class FavouritesScreen extends StatelessWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = Get.find<StorageService>();
    final audio = Get.find<AudioService>();
    return Scaffold(
      appBar: AppBar(title: Text('favorites'.tr)),
      body: Obx(() {
        if (storage.favorites.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    height: 96,
                    width: 180,
                    child: SoundWaveArt(seed: 4),
                  ),
                  const Icon(
                    Icons.favorite_border,
                    size: 40,
                    color: Studio.mint,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'no_favorites'.tr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () =>
                        Get.find<MainShellController>().changeTab(0),
                    child: Text('browse_sounds'.tr),
                  ),
                ],
              ),
            ),
          );
        }
        final items = storage.favorites.toList();
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final item = items[index];
            final id = item['id'] as String;
            final name = soundName(id, item['name'] as String);
            return Material(
              color: Studio.surface,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              frequencyLabel(item['frequency'] as num),
                              style: const TextStyle(color: Studio.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Obx(() {
                      final playing =
                          audio.currentTrackId.value == id &&
                          audio.isPlaying.value;
                      return IconButton(
                        key: ValueKey('favorite-play-$id'),
                        tooltip: playing ? 'pause'.tr : 'play'.tr,
                        icon: Icon(
                          playing
                              ? Icons.pause_circle_outline
                              : Icons.play_circle_outline,
                          color: Studio.mint,
                          size: 32,
                        ),
                        onPressed: () {
                          if (!Get.isRegistered<QonversionService>() ||
                              !Get.find<QonversionService>().hasAccess) {
                            Get.toNamed('/paywall');
                            return;
                          }
                          if (playing) {
                            audio.togglePlay();
                            return;
                          }
                          audio.playFrequency(
                            (item['frequency'] as num).toDouble(),
                            trackId: id,
                            newPlaylist: items
                                .map(
                                  (f) => Track(
                                    id: f['id'] as String,
                                    name: f['name'] as String,
                                    frequency: (f['frequency'] as num)
                                        .toDouble(),
                                    categoryId: 'favourites',
                                  ),
                                )
                                .toList(),
                          );
                          Get.find<MainShellController>().changeTab(2);
                        },
                      );
                    }),
                    IconButton(
                      key: ValueKey('favorite-delete-$id'),
                      tooltip: 'delete'.tr,
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Studio.muted,
                      ),
                      onPressed: () async {
                        await storage.removeFavorite(id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('removed_from_favorites'.tr),
                            action: SnackBarAction(
                              label: 'undo'.tr,
                              onPressed: () {
                                storage.addFavorite(
                                  (item['frequency'] as num).toDouble(),
                                  item['name'] as String,
                                  trackId: id,
                                );
                              },
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }),
    );
  }
}

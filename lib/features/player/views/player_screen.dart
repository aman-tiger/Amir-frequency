import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/qonversion_service.dart';
import '../../home/library_copy.dart';
import '../../home/widgets/sound_wave_art.dart';
import '../../home/widgets/studio.dart';

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final audio = Get.find<AudioService>();
    final storage = Get.find<StorageService>();
    return Scaffold(
      appBar: AppBar(title: Text('sound_player'.tr)),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  AspectRatio(
                    aspectRatio: 1.35,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(32),
                        gradient: const RadialGradient(
                          colors: [
                            Color(0xFF244743),
                            Studio.surface,
                            Studio.background,
                          ],
                          radius: 0.8,
                        ),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(16),
                        child: SoundWaveArt(seed: 3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Obx(
                    () => Text(
                      soundName(
                        audio.currentTrackId.value,
                        audio.currentTrackName.value,
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 30,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Obx(
                    () => Text(
                      frequencyLabel(
                        audio.binauralFrequency.value,
                        trackId: audio.currentTrackId.value,
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18, color: Studio.mint),
                    ),
                  ),
                  AudioFeedback(audio: audio),
                  const SizedBox(height: 24),
                  Obx(
                    () => Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'previous'.tr,
                          key: const ValueKey('previous-track'),
                          onPressed: audio.hasPrevious
                              ? audio.skipToPrevious
                              : null,
                          icon: const Icon(
                            Icons.skip_previous_rounded,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 20),
                        FilledButton(
                          key: const ValueKey('player-toggle'),
                          onPressed: () {
                            if (!Get.isRegistered<QonversionService>() ||
                                !Get.find<QonversionService>().hasAccess) {
                              Get.toNamed('/paywall');
                              return;
                            }
                            audio.togglePlay();
                          },
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(80, 80),
                            shape: const CircleBorder(),
                          ),
                          child: Icon(
                            audio.isLoading.value
                                ? Icons.close
                                : audio.isPlaying.value
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 36,
                            semanticLabel: audio.isLoading.value
                                ? 'stop'.tr
                                : audio.isPlaying.value
                                ? 'pause'.tr
                                : 'play'.tr,
                          ),
                        ),
                        const SizedBox(width: 20),
                        IconButton(
                          tooltip: 'next'.tr,
                          key: const ValueKey('next-track'),
                          onPressed: audio.hasNext ? audio.skipToNext : null,
                          icon: const Icon(Icons.skip_next_rounded, size: 32),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('player-timer'),
                        onPressed: () => _showTimer(context, audio),
                        icon: const Icon(Icons.timer_outlined, size: 20),
                        label: Obx(
                          () => Text(
                            audio.remainingSeconds.value > 0
                                ? _time(audio.remainingSeconds.value)
                                : 'timer'.tr,
                          ),
                        ),
                      ),
                      Obx(() {
                        final id = audio.currentTrackId.value;
                        final selected = storage.isFavorite(
                          audio.binauralFrequency.value,
                          trackId: id,
                        );
                        return OutlinedButton.icon(
                          key: const ValueKey('player-favorite'),
                          onPressed:
                              audio.isWaterEjecting.value || id == 'water_eject'
                              ? null
                              : () {
                                  if (selected) {
                                    storage.removeFavorite(id);
                                  } else {
                                    storage.addFavorite(
                                      audio.binauralFrequency.value,
                                      audio.currentTrackName.value,
                                      trackId: id,
                                    );
                                  }
                                },
                          icon: Icon(
                            selected ? Icons.favorite : Icons.favorite_border,
                            size: 20,
                          ),
                          label: Text('favorites'.tr),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'volume'.tr,
                      style: const TextStyle(color: Studio.muted),
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(Icons.volume_down_outlined, size: 20),
                      Expanded(
                        child: Obx(
                          () => Slider(
                            label: '${(audio.volume.value * 100).round()}%',
                            value: audio.volume.value.clamp(0, 1),
                            onChanged: audio.setVolume,
                          ),
                        ),
                      ),
                      const Icon(Icons.volume_up_outlined, size: 20),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _time(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  void _showTimer(BuildContext context, AudioService audio) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'set_sleep_timer'.tr,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final minutes in [15, 30, 45, 60])
                  OutlinedButton(
                    onPressed: () {
                      audio.setTimer(minutes);
                      Navigator.pop(sheetContext);
                    },
                    child: Text('$minutes ${'mins'.tr}'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () {
                audio.stopTimer();
                Navigator.pop(sheetContext);
              },
              child: Text('cancel_timer'.tr),
            ),
          ],
        ),
      ),
    );
  }
}

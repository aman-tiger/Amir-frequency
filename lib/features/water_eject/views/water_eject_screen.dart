import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/qonversion_service.dart';
import '../../home/widgets/sound_wave_art.dart';
import '../../home/widgets/studio.dart';

class WaterEjectScreen extends StatelessWidget {
  const WaterEjectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final audio = Get.find<AudioService>();
    return Scaffold(
      appBar: AppBar(title: Text('water_eject'.tr)),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Container(
                    height: 180,
                    decoration: BoxDecoration(
                      color: Studio.surface,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: const Stack(
                      children: [
                        Positioned.fill(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: SoundWaveArt(
                              seed: 2,
                              color: Color(0xFF96CAEC),
                            ),
                          ),
                        ),
                        Center(
                          child: Icon(
                            Icons.water_drop_outlined,
                            size: 56,
                            color: Studio.mint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'water_safety'.tr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.5,
                      color: Studio.muted,
                    ),
                  ),
                  const SizedBox(height: 24),
                  AudioFeedback(
                    audio: audio,
                    onRetry: () => audio.startWaterEjection(
                      audio.waterEjectTotalSeconds.value > 0
                          ? audio.waterEjectTotalSeconds.value
                          : 15,
                    ),
                  ),
                  Obx(() {
                    if (audio.isWaterEjecting.value) {
                      return Column(
                        children: [
                          Text(
                            '${audio.waterEjectRemainingSeconds.value} ${'seconds_short'.tr}',
                            style: const TextStyle(
                              fontSize: 44,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          LinearProgressIndicator(
                            value: audio.waterEjectTotalSeconds.value > 0
                                ? (audio.waterEjectRemainingSeconds.value /
                                          audio.waterEjectTotalSeconds.value)
                                      .clamp(0, 1)
                                : 0,
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            key: const ValueKey('stop-water'),
                            onPressed: audio.stopWaterEjection,
                            icon: const Icon(Icons.stop_rounded),
                            label: Text('stop'.tr),
                          ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        for (final seconds in [15, 30, 60])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                key: ValueKey('water-$seconds'),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color:
                                        audio.preferredWaterSeconds.value ==
                                            seconds
                                        ? Studio.mint
                                        : Studio.muted,
                                    width:
                                        audio.preferredWaterSeconds.value ==
                                            seconds
                                        ? 2
                                        : 1,
                                  ),
                                ),
                                onPressed: () {
                                  if (!Get.isRegistered<QonversionService>() ||
                                      !Get.find<QonversionService>()
                                          .hasAccess) {
                                    Get.toNamed('/paywall');
                                    return;
                                  }
                                  audio.startWaterEjection(seconds);
                                },
                                child: Text('$seconds ${'seconds_short'.tr}'),
                              ),
                            ),
                          ),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

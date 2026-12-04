import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/services/qonversion_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/audio_service.dart';

class WaterEjectScreen extends StatefulWidget {
  const WaterEjectScreen({super.key});

  @override
  State<WaterEjectScreen> createState() => _WaterEjectScreenState();
}

class _WaterEjectScreenState extends State<WaterEjectScreen>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _startEject(int seconds) {
    if (!Get.isRegistered<QonversionService>() ||
        !Get.find<QonversionService>().hasAccess) {
      Get.toNamed('/paywall');
      return;
    }
    Get.find<AudioService>().startWaterEjection(seconds);
    Get.snackbar(
      'water_eject'.tr,
      'running_in_background'.tr,
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: AppColors.secondary.withValues(alpha: 0.9),
      colorText: Colors.white,
      margin: const EdgeInsets.all(20),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audioService = Get.find<AudioService>();
    return Scaffold(
      appBar: AppBar(title: Text('water_eject'.tr)),
      body: Padding(
        padding: const EdgeInsets.all(40.0),
        child: Obx(() {
          final isEjecting = audioService.isWaterEjecting.value;
          final isRunning = isEjecting && audioService.isPlaying.value;
          return Column(
            children: [
              const Spacer(),
              _buildVisualizer(isRunning),
              const SizedBox(height: 64),
              Text(
                'water_eject_desc'.tr,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const Spacer(),
              if (!isEjecting)
                _buildPresets()
              else
                _buildProgress(audioService),
              const Spacer(),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildVisualizer(bool isRunning) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final value = isRunning ? _pulseController.value : 0.0;
        return Container(
          height: 200,
          width: 200,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.secondary.withValues(alpha: 0.1),
            border: Border.all(
              color: AppColors.secondary.withValues(alpha: 0.5),
              width: 1 + value * 10,
            ),
          ),
          child: Center(
            child: Icon(
              Icons.water_drop,
              size: 80,
              color: AppColors.secondary.withValues(alpha: 0.5 + value * 0.5),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPresets() {
    return Column(
      children: [
        _presetButton('15 ${'seconds'.tr}', 15),
        const SizedBox(height: 16),
        _presetButton('30 ${'seconds'.tr}', 30),
        const SizedBox(height: 16),
        _presetButton('60 ${'seconds'.tr}', 60),
      ],
    );
  }

  Widget _presetButton(String label, int seconds) {
    return ElevatedButton(
      onPressed: () => _startEject(seconds),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.surface,
        foregroundColor: Colors.white,
        side: const BorderSide(color: AppColors.secondary, width: 0.5),
        minimumSize: const Size(double.infinity, 52),
      ),
      child: Text(label),
    );
  }

  Widget _buildProgress(AudioService audioService) {
    return Column(
      children: [
        Obx(() {
          final remaining = audioService.waterEjectRemainingSeconds.value;
          String timeLabel;
          if (remaining >= 60) {
            final m = remaining ~/ 60;
            final s = remaining % 60;
            timeLabel = '$m:${s.toString().padLeft(2, '0')}';
          } else {
            timeLabel = '${remaining}s';
          }
          return Text(
            timeLabel,
            style: const TextStyle(fontSize: 52, fontWeight: FontWeight.bold),
          );
        }),
        const SizedBox(height: 20),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Obx(() {
            final remaining = audioService.waterEjectRemainingSeconds.value;
            final total = audioService.waterEjectTotalSeconds.value;
            final progress = total > 0 ? remaining / total : 0.0;
            return LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              color: AppColors.secondary,
              backgroundColor: AppColors.surface,
            );
          }),
        ),
        const SizedBox(height: 32),
        TextButton(
          onPressed: () {
            audioService.stopWaterEjection();
          },
          child: Text(
            'cancel'.tr,
            style: const TextStyle(color: AppColors.error),
          ),
        ),
      ],
    );
  }
}

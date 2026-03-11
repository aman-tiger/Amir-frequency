import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'dart:math' as math;
import '../../../core/theme/app_colors.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/data/tracks_data.dart';
import '../../../core/models/track_model.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _rotationController;
  final AudioService _audioService = Get.find<AudioService>();
  Worker? _playerWorker;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );

    if (_audioService.isPlaying.value) {
      _rotationController.repeat();
    }

    _playerWorker = ever(_audioService.isPlaying, (bool playing) {
      if (playing) {
        _rotationController.repeat();
      } else {
        _rotationController.stop();
      }
    });
  }

  @override
  void dispose() {
    _playerWorker?.dispose();
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 700;

    return Scaffold(
      appBar: AppBar(
        title: Text('sound_player'.tr),
        centerTitle: true,
        toolbarHeight: isSmallScreen ? 48 : 56,
      ),
      body: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 24,
          vertical: isSmallScreen ? 8 : 16,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildVisualization(_audioService, isSmallScreen),
            _buildFrequencyDisplay(_audioService, isSmallScreen),
            _buildControls(_audioService, isSmallScreen),
          ],
        ),
      ),
    );
  }

  Widget _buildVisualization(AudioService audioService, bool isSmallScreen) {
    final size = isSmallScreen ? 180.0 : 220.0;

    return Obx(() {
      return RotationTransition(
        turns: _rotationController,
        child: Container(
          height: size,
          width: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.surface,
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.15),
                blurRadius: 30,
                spreadRadius: 8,
              ),
            ],
          ),
          child: CustomPaint(
            painter: WaveRingPainter(
              data: audioService.oneCycleData,
              color: AppColors.primary,
              isPlaying: audioService.isPlaying.value,
            ),
          ),
        ),
      );
    });
  }

  Widget _buildFrequencyDisplay(AudioService audioService, bool isSmallScreen) {
    return Obx(() {
      final isWaterEjecting = audioService.isWaterEjecting.value;

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            isWaterEjecting
                ? 'water_eject'.tr
                : '${audioService.binauralFrequency.value.toStringAsFixed(1)} Hz',
            style: TextStyle(
              fontSize: isSmallScreen ? 36 : 44,
              fontWeight: FontWeight.bold,
              color: isWaterEjecting
                  ? AppColors.secondary
                  : AppColors.textPrimary,
            ),
          ),
          SizedBox(height: isSmallScreen ? 4 : 8),
          Text(
            isWaterEjecting
                ? 'cleaning_speakers'.tr
                : audioService.currentTrackName.value,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: isSmallScreen ? 13 : 14,
            ),
          ),
          SizedBox(height: isSmallScreen ? 8 : 12),
          if (isWaterEjecting)
            _buildStatusBadge(
              '${audioService.waterEjectRemainingSeconds.value}s',
              Icons.water_drop,
              AppColors.secondary,
            )
          else if (audioService.remainingSeconds.value > 0)
            _buildSleepTimerBadge(audioService),
        ],
      );
    });
  }

  Widget _buildStatusBadge(String text, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSleepTimerBadge(AudioService audioService) {
    final minutes = audioService.remainingSeconds.value ~/ 60;
    final seconds = audioService.remainingSeconds.value % 60;
    return _buildStatusBadge(
      '$minutes:${seconds.toString().padLeft(2, '0')}',
      Icons.timer,
      AppColors.primary,
    );
  }

  Widget _buildControls(AudioService audioService, bool isSmallScreen) {
    final storage = Get.find<StorageService>();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildTimerButton(audioService, isSmallScreen),
              SizedBox(width: isSmallScreen ? 8 : 12),
              _buildPrevButton(audioService, storage, isSmallScreen),
              SizedBox(width: isSmallScreen ? 8 : 12),
              _playPauseButton(audioService, isSmallScreen),
              SizedBox(width: isSmallScreen ? 8 : 12),
              _buildNextButton(audioService, storage, isSmallScreen),
              SizedBox(width: isSmallScreen ? 8 : 12),
              _buildFavoriteButton(audioService, isSmallScreen),
            ],
          ),
        ),
        SizedBox(height: isSmallScreen ? 16 : 24),
        _buildVolumeSlider(audioService),
      ],
    );
  }

  List<Track> _getAvailableTracks(StorageService storage) {
    final allTracks = TracksData.getAllTracks();
    return allTracks
        .where((track) => track.isFree || storage.isPremiumUser)
        .toList();
  }

  int _getCurrentTrackIndex(AudioService audioService, List<Track> tracks) {
    final currentId = audioService.currentTrackId.value;
    if (currentId.isEmpty) {
      final currentFreq = audioService.binauralFrequency.value;
      return tracks.indexWhere((t) => t.frequency == currentFreq);
    }
    return tracks.indexWhere((t) => t.id == currentId);
  }

  List<Track> _getDynamicQueue(
    AudioService audioService,
    StorageService storage,
  ) {
    if (audioService.playlist.isNotEmpty &&
        audioService.playlist.first.categoryId == 'favourites') {
      return storage.favorites
          .map(
            (f) => Track(
              id: f['id'],
              name: f['name'],
              frequency: f['frequency'],
              categoryId: 'favourites',
            ),
          )
          .toList();
    }

    return audioService.playlist.isNotEmpty
        ? audioService.playlist
        : _getAvailableTracks(storage);
  }

  Widget _buildPrevButton(
    AudioService audioService,
    StorageService storage,
    bool isSmallScreen,
  ) {
    final iconSize = isSmallScreen ? 28.0 : 32.0;

    return Obx(() {
      final tracks = _getDynamicQueue(audioService, storage);
      final currentIndex = _getCurrentTrackIndex(audioService, tracks);
      final isWaterEjecting = audioService.isWaterEjecting.value;
      final hasPrev = currentIndex > 0 && !isWaterEjecting;

      return IconButton(
        onPressed: hasPrev
            ? () {
                audioService.skipToPrevious();
              }
            : null,
        icon: Icon(
          Icons.skip_previous_rounded,
          size: iconSize,
          color: hasPrev ? AppColors.textSecondary : AppColors.textDisabled,
        ),
      );
    });
  }

  Widget _buildNextButton(
    AudioService audioService,
    StorageService storage,
    bool isSmallScreen,
  ) {
    final iconSize = isSmallScreen ? 28.0 : 32.0;

    return Obx(() {
      final tracks = _getDynamicQueue(audioService, storage);
      final currentIndex = _getCurrentTrackIndex(audioService, tracks);
      final isWaterEjecting = audioService.isWaterEjecting.value;
      final hasNext =
          currentIndex >= 0 &&
          currentIndex < tracks.length - 1 &&
          !isWaterEjecting;

      return IconButton(
        onPressed: hasNext
            ? () {
                audioService.skipToNext();
              }
            : null,
        icon: Icon(
          Icons.skip_next_rounded,
          size: iconSize,
          color: hasNext ? AppColors.textSecondary : AppColors.textDisabled,
        ),
      );
    });
  }

  Widget _playPauseButton(AudioService audioService, bool isSmallScreen) {
    final buttonSize = isSmallScreen ? 64.0 : 72.0;

    return Obx(
      () => GestureDetector(
        onTap: audioService.togglePlay,
        child: Container(
          height: buttonSize,
          width: buttonSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: audioService.isPlaying.value
                ? AppColors.primary
                : AppColors.surface,
            border: Border.all(color: AppColors.primary, width: 2),
          ),
          child: Icon(
            audioService.isPlaying.value
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
            size: isSmallScreen ? 32 : 36,
            color: audioService.isPlaying.value
                ? Colors.white
                : AppColors.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildVolumeSlider(AudioService audioService) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          const Icon(
            Icons.volume_mute,
            color: AppColors.textSecondary,
            size: 18,
          ),
          Expanded(
            child: Obx(
              () => Slider(
                value: audioService.volume.value,
                onChanged: audioService.setVolume,
                activeColor: AppColors.primary,
                inactiveColor: AppColors.card,
              ),
            ),
          ),
          const Icon(Icons.volume_up, color: AppColors.textSecondary, size: 18),
        ],
      ),
    );
  }

  Widget _buildFavoriteButton(AudioService audioService, bool isSmallScreen) {
    final storage = Get.find<StorageService>();
    final iconSize = isSmallScreen ? 28.0 : 32.0;

    return Obx(() {
      final isWaterEjecting = audioService.isWaterEjecting.value;
      final isFav = storage.isFavorite(audioService.binauralFrequency.value);
      final canFav = !isWaterEjecting;

      return IconButton(
        onPressed: canFav
            ? () {
                if (isFav) {
                  final favItem = storage.favorites.firstWhere(
                    (item) =>
                        item['frequency'] ==
                        audioService.binauralFrequency.value,
                  );
                  storage.removeFavorite(favItem['id']);
                } else {
                  storage.addFavorite(
                    audioService.binauralFrequency.value,
                    audioService.currentTrackName.value,
                    trackId: audioService.currentTrackId.value,
                  );
                }
              }
            : null,
        icon: Icon(
          isFav ? Icons.favorite : Icons.favorite_border,
          size: iconSize,
          color: canFav
              ? (isFav ? AppColors.primary : AppColors.textSecondary)
              : AppColors.textDisabled,
        ),
      );
    });
  }

  Widget _buildTimerButton(AudioService audioService, bool isSmallScreen) {
    final iconSize = isSmallScreen ? 28.0 : 32.0;

    return IconButton(
      onPressed: () => _showTimerPicker(audioService),
      icon: Obx(
        () => Icon(
          audioService.remainingSeconds.value > 0
              ? Icons.timer
              : Icons.timer_outlined,
          size: iconSize,
          color: audioService.remainingSeconds.value > 0
              ? AppColors.primary
              : AppColors.textSecondary,
        ),
      ),
    );
  }

  void _showTimerPicker(AudioService audioService) {
    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'set_sleep_timer'.tr,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _timerOption(audioService, 15),
                _timerOption(audioService, 30),
                _timerOption(audioService, 45),
                _timerOption(audioService, 60),
              ],
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () {
                audioService.stopTimer();
                Get.back();
              },
              child: Text(
                'cancel_timer'.tr,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _timerOption(AudioService audioService, int minutes) {
    return GestureDetector(
      onTap: () {
        audioService.setTimer(minutes);
        Get.back();
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
        ),
        child: Text(
          '$minutes\n${'mins'.tr}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13),
        ),
      ),
    );
  }
}

class WaveRingPainter extends CustomPainter {
  final List<int> data;
  final Color color;
  final bool isPlaying;

  WaveRingPainter({
    required this.data,
    required this.color,
    required this.isPlaying,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 16;
    final paint = Paint()
      ..color = color.withValues(alpha: isPlaying ? 1.0 : 0.3)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    if (data.isEmpty) {
      canvas.drawCircle(center, radius, paint);
      return;
    }

    final path = Path();
    final step = (2 * math.pi) / data.length;

    for (var i = 0; i < data.length; i++) {
      final angle = i * step;
      final amplitude = (data[i] / 32768.0) * 16;
      final r = radius + amplitude;
      final x = center.dx + r * math.cos(angle);
      final y = center.dy + r * math.sin(angle);

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant WaveRingPainter oldDelegate) => true;
}

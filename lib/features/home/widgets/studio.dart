import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/services/audio_service.dart';

class Studio {
  static const background = Color(0xFF101216);
  static const surface = Color(0xFF1B1F27);
  static const mint = Color(0xFF72DCC6);
  static const muted = Color(0xFFADB6C5);
  static ThemeData get theme => ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.dark(
      primary: mint,
      onPrimary: background,
      surface: surface,
      onSurface: Color(0xFFF5F7FA),
      secondary: mint,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      foregroundColor: Color(0xFFF5F7FA),
      centerTitle: false,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: mint.withValues(alpha: 0.18),
    ),
    sliderTheme: const SliderThemeData(trackHeight: 4),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
  );
}

class AudioFeedback extends StatelessWidget {
  const AudioFeedback({super.key, required this.audio, this.onRetry});
  final AudioService audio;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Obx(() {
    if (audio.isLoading.value || audio.isBuffering.value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Text('loading_audio'.tr, textAlign: TextAlign.center),
          ],
        ),
      );
    }
    if (audio.playbackError.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Text(audio.playbackError.value.tr, textAlign: TextAlign.center),
          if (onRetry != null || audio.canRetry)
            TextButton.icon(
              onPressed: onRetry ?? audio.startPlayback,
              icon: const Icon(Icons.refresh),
              label: Text('retry_audio'.tr),
            ),
        ],
      ),
    );
  });
}

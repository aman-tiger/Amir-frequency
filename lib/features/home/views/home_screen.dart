import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/models/track_model.dart';
import '../controllers/home_controller.dart';
import '../widgets/sound_wave_art.dart';
import '../library_copy.dart';

/// Library presentation only. Playback authorization remains in the controller
/// and audio service using the explicit free-tier policy, not legacy `isFree`.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const _background = Color(0xFF101216);
  static const _surface = Color(0xFF1B1F27);
  static const _mint = Color(0xFF72DCC6);
  static const _muted = Color(0xFFADB6C5);

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<HomeController>()
        ? Get.find<HomeController>()
        : Get.put(HomeController());

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final columns = textScale > 1.4 || constraints.maxWidth < 360
                ? 1
                : constraints.maxWidth >= 700
                ? 3
                : 2;
            return CustomScrollView(
              key: const PageStorageKey('sound-library-scroll'),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'sounds'.tr,
                          style: const TextStyle(
                            fontSize: 32,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFF5F7FA),
                            letterSpacing: -0.8,
                          ),
                        ),
                        const SizedBox(height: 24),
                        _buildLibraryArtwork(),
                        Obx(
                          () => controller.isPremiumUser.value
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(top: 16),
                                  child: _buildAccessButton(),
                                ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          'categories'.tr,
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(child: _buildCategories(controller)),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
                Obx(() {
                  final tracks = controller.displayedTracks.toList();
                  if (tracks.isEmpty) {
                    return SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text('no_sounds'.tr),
                      ),
                    );
                  }
                  // Measure localized copy at the actual width/text scale. A
                  // fixed multiplier clips long channel-difference labels.
                  return SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: _cardExtent(
                          context,
                          tracks,
                          (constraints.maxWidth - 48 - 12 * (columns - 1)) /
                              columns,
                        ),
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) =>
                            _buildTrackCard(tracks[index], controller, index),
                        childCount: tracks.length,
                      ),
                    ),
                  );
                }),
              ],
            );
          },
        ),
      ),
    );
  }

  double _cardExtent(BuildContext context, List<Track> tracks, double width) {
    final base = DefaultTextStyle.of(context).style;
    double measure(
      String text,
      TextStyle style,
      double available, {
      int? lines,
    }) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: base.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: lines,
        ellipsis: lines == null ? null : '…',
      )..layout(maxWidth: available.clamp(1, double.infinity));
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var tallest = 0.0;
    for (final track in tracks) {
      final name = measure(
        soundName(track.id, track.name),
        const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
        width - 32,
        lines: 2,
      );
      final frequency = measure(
        frequencyLabel(track.frequency, trackId: track.id),
        const TextStyle(fontSize: 13, height: 1.3),
        width - 32 - 28,
      ).clamp(28, double.infinity);
      final height = 32 + 12 + 8 + 64 + name + frequency;
      if (height > tallest) tallest = height;
    }
    return tallest.ceilToDouble();
  }

  Widget _buildLibraryArtwork() {
    return Container(
      height: 144,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF203B3C), Color(0xFF17252B), _surface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: _mint.withValues(alpha: 0.12)),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 12),
        child: SoundWaveArt(),
      ),
    );
  }

  Widget _buildAccessButton() {
    return OutlinedButton.icon(
      onPressed: () => Get.toNamed('/paywall'),
      icon: const Icon(Icons.lock_open_rounded, size: 20),
      label: Text('unlock_all_sounds'.tr),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 52),
        foregroundColor: _mint,
        padding: const EdgeInsets.all(16),
        side: BorderSide(color: _mint.withValues(alpha: 0.3)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  Widget _buildCategories(HomeController controller) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Obx(
        () => Row(
          children: [
            _categoryChip(
              label: 'all'.tr,
              selected: controller.isCategorySelected(null),
              onSelected: () => controller.selectCategory(null),
            ),
            ...controller.categories.map(
              (category) => _categoryChip(
                label: category.name.tr,
                icon: category.icon,
                selected: controller.isCategorySelected(category),
                onSelected: () => controller.selectCategory(category),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        label: Text(label),
        avatar: icon == null ? null : Icon(icon, size: 18),
        selected: selected,
        onSelected: (_) => onSelected(),
        showCheckmark: true,
        checkmarkColor: _background,
        selectedColor: _mint,
        backgroundColor: _surface,
        labelStyle: TextStyle(
          color: selected ? _background : _muted,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          fontSize: 14,
        ),
        iconTheme: IconThemeData(color: selected ? _background : _muted),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        side: BorderSide(color: selected ? _mint : const Color(0xFF303742)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }

  Widget _buildTrackCard(Track track, HomeController controller, int index) {
    final color = Color.lerp(_mint, track.color ?? _mint, 0.35)!;
    return Semantics(
      button: true,
      onTap: () => controller.onTrackTap(track),
      label:
          '${soundName(track.id, track.name)}, ${frequencyLabel(track.frequency)}',
      child: Material(
        color: _surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('library-track-${track.id}'),
          onTap: () => controller.onTrackTap(track),
          excludeFromSemantics: true,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SoundWaveArt(color: color, seed: index),
                ),
                const SizedBox(height: 12),
                Text(
                  soundName(track.id, track.name),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: Color(0xFFF5F7FA),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        frequencyLabel(track.frequency, trackId: track.id),
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.play_circle_outline_rounded,
                      color: color,
                      size: 28,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

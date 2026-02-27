import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'dart:math' as math;
import '../controllers/onboarding_controller.dart';
import '../../../core/theme/app_colors.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(OnboardingController());

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topRight,
              child: TextButton(
                onPressed: controller.skip,
                child: Text(
                  'later'.tr,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: controller.pageController,
                onPageChanged: controller.onPageChanged,
                itemCount: controller.screens.length,
                itemBuilder: (context, index) {
                  final screen = controller.screens[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (screen.showSunAnimation)
                          const Animated3DSun()
                        else if (screen.illustration != null)
                          Container(
                            height: 250,
                            width: 250,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.wb_sunny_rounded,
                              size: 80,
                              color: AppColors.primary,
                            ),
                          ),
                        const SizedBox(height: 48),
                        Text(
                          screen.title,
                          textAlign: TextAlign.center,
                          style: context.textTheme.displayMedium,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          screen.description,
                          textAlign: TextAlign.center,
                          style: context.textTheme.bodyMedium,
                        ),
                        if (screen.isAgeSelection)
                          Obx(() => _buildAgeSelection(controller)),
                        if (screen.isReasonSelection)
                          Obx(() => _buildReasonSelection(controller)),
                      ],
                    ),
                  );
                },
              ),
            ),
            _buildFooter(controller),
          ],
        ),
      ),
    );
  }

  Widget _buildAgeSelection(OnboardingController controller) {
    return Column(
      children: [
        const SizedBox(height: 24),
        _selectionChip(
          'under_18'.tr,
          controller.selectedAge.value == 'under_18'.tr,
          () => controller.selectedAge.value = 'under_18'.tr,
        ),
        _selectionChip(
          'age_18_35'.tr,
          controller.selectedAge.value == 'age_18_35'.tr,
          () => controller.selectedAge.value = 'age_18_35'.tr,
        ),
        _selectionChip(
          'age_36_55'.tr,
          controller.selectedAge.value == 'age_36_55'.tr,
          () => controller.selectedAge.value = 'age_36_55'.tr,
        ),
        _selectionChip(
          'age_55_plus'.tr,
          controller.selectedAge.value == 'age_55_plus'.tr,
          () => controller.selectedAge.value = 'age_55_plus'.tr,
        ),
      ],
    );
  }

  Widget _buildReasonSelection(OnboardingController controller) {
    return Column(
      children: [
        const SizedBox(height: 24),
        _selectionChip(
          'speaker_cleaning'.tr,
          controller.selectedReason.value == 'speaker_cleaning'.tr,
          () => controller.selectedReason.value = 'speaker_cleaning'.tr,
        ),
        _selectionChip(
          'restful_sleep'.tr,
          controller.selectedReason.value == 'restful_sleep'.tr,
          () => controller.selectedReason.value = 'restful_sleep'.tr,
        ),
        _selectionChip(
          'audio_testing'.tr,
          controller.selectedReason.value == 'audio_testing'.tr,
          () => controller.selectedReason.value = 'audio_testing'.tr,
        ),
        _selectionChip(
          'research_purpose'.tr,
          controller.selectedReason.value == 'research_purpose'.tr,
          () => controller.selectedReason.value = 'research_purpose'.tr,
        ),
      ],
    );
  }

  Widget _selectionChip(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : AppColors.primary.withValues(alpha: 0.2),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [],
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: isSelected ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(OnboardingController controller) {
    return Padding(
      padding: const EdgeInsets.all(40.0),
      child: Column(
        children: [
          Obx(
            () => Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                controller.screens.length,
                (index) => Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.primary),
                    color: controller.currentPage.value == index
                        ? AppColors.primary
                        : Colors.transparent,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: controller.next,
            child: Obx(
              () => Text(
                controller.currentPage.value == controller.screens.length - 1
                    ? 'get_started'.tr
                    : 'continue_btn'.tr,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class Animated3DSun extends StatefulWidget {
  const Animated3DSun({super.key});

  @override
  State<Animated3DSun> createState() => _Animated3DSunState();
}

class _Animated3DSunState extends State<Animated3DSun>
    with TickerProviderStateMixin {
  late AnimationController _rotationController;
  late AnimationController _pulseController;
  late AnimationController _rayController;

  @override
  void initState() {
    super.initState();
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _rayController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _pulseController.dispose();
    _rayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250,
      width: 250,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _rotationController,
          _pulseController,
          _rayController,
        ]),
        builder: (context, child) {
          final pulseScale = 1.0 + (_pulseController.value * 0.1);
          final rotation = _rotationController.value * 2 * math.pi;
          final rayOpacity = 0.3 + (_rayController.value * 0.4);

          return CustomPaint(
            painter: Sun3DPainter(
              rotation: rotation,
              pulseScale: pulseScale,
              rayOpacity: rayOpacity,
            ),
            size: const Size(250, 250),
          );
        },
      ),
    );
  }
}

class Sun3DPainter extends CustomPainter {
  final double rotation;
  final double pulseScale;
  final double rayOpacity;

  Sun3DPainter({
    required this.rotation,
    required this.pulseScale,
    required this.rayOpacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.width / 4 * pulseScale;

    for (int i = 5; i >= 1; i--) {
      final glowPaint = Paint()
        ..color = const Color(0xFFFFB347).withValues(alpha: 0.1 * (6 - i) / 5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, (i * 15).toDouble());
      canvas.drawCircle(center, baseRadius + (i * 20), glowPaint);
    }

    final rayCount = 12;
    for (int i = 0; i < rayCount; i++) {
      final angle = rotation + (i * 2 * math.pi / rayCount);
      final rayLength = baseRadius * 0.8 + math.sin(rotation * 2 + i) * 15;

      final rayPaint = Paint()
        ..color = const Color(0xFFFFD700).withValues(alpha: rayOpacity)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;

      final start = Offset(
        center.dx + (baseRadius + 10) * math.cos(angle),
        center.dy + (baseRadius + 10) * math.sin(angle),
      );
      final end = Offset(
        center.dx + (baseRadius + 10 + rayLength) * math.cos(angle),
        center.dy + (baseRadius + 10 + rayLength) * math.sin(angle),
      );

      canvas.drawLine(start, end, rayPaint);
    }

    final gradient = RadialGradient(
      center: const Alignment(-0.3, -0.3),
      radius: 1.0,
      colors: [
        const Color(0xFFFFE066),
        const Color(0xFFFFB347),
        const Color(0xFFFF8C00),
        const Color(0xFFFF6B00),
      ],
      stops: const [0.0, 0.3, 0.7, 1.0],
    );

    final sunPaint = Paint()
      ..shader = gradient.createShader(
        Rect.fromCircle(center: center, radius: baseRadius),
      );

    canvas.drawCircle(center, baseRadius, sunPaint);

    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    canvas.drawCircle(
      Offset(center.dx - baseRadius * 0.3, center.dy - baseRadius * 0.3),
      baseRadius * 0.3,
      highlightPaint,
    );

    final coronaPaint = Paint()
      ..color = const Color(0xFFFFD700).withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (int i = 0; i < 3; i++) {
      final coronaRadius = baseRadius + 15 + (i * 10);
      canvas.drawCircle(center, coronaRadius, coronaPaint);
    }
  }

  @override
  bool shouldRepaint(covariant Sun3DPainter oldDelegate) {
    return oldDelegate.rotation != rotation ||
        oldDelegate.pulseScale != pulseScale ||
        oldDelegate.rayOpacity != rayOpacity;
  }
}

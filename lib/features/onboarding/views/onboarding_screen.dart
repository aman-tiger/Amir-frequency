import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/onboarding_controller.dart';
import '../onboarding_copy.dart';

const onboardingAccent = Color(0xFF72DCC6);

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    OnboardingCopy.register();
    final controller = Get.put(OnboardingController());
    return Obx(() {
      controller.revision.value;
      final flow = controller.flow;
      final step = flow.step;
      final goal = flow.primaryGoal ?? 'wind-down';
      final titleKey = switch (step) {
        'context' ||
        'reflection' ||
        'utility' ||
        'summary' ||
        'session' => 'ob_${step}_$goal',
        _ => 'ob_$step',
      };
      final bodyKey = step == 'reflection'
          ? '${titleKey}_body'
          : 'ob_${step}_body';
      final body = bodyKey.tr;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) controller.back();
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF101216),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 24, 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'ob_back'.tr,
                        onPressed:
                            flow.index > 0 && !controller.isCompleting.value
                            ? controller.back
                            : null,
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: onboardingAccent,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'ob_progress'.trParams({
                                'current': '${flow.index + 1}',
                                'total': '${flow.steps.length}',
                              }),
                              style: const TextStyle(color: Colors.white70),
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: (flow.index + 1) / flow.steps.length,
                              color: onboardingAccent,
                              backgroundColor: const Color(0xFF1B1F27),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey(step),
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titleKey.tr,
                          style: const TextStyle(
                            fontSize: 30,
                            height: 1.16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        if (body != bodyKey) ...[
                          const SizedBox(height: 16),
                          Text(
                            body,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.5,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                        const SizedBox(height: 28),
                        if (step == 'explanation')
                          _SetupCard(
                            rows: [
                              (Icons.library_music_outlined, 'sounds'.tr),
                              (Icons.volume_up_outlined, 'volume'.tr),
                              (Icons.timer_outlined, 'timer'.tr),
                            ],
                          ),
                        if (step == 'safety')
                          const Icon(
                            Icons.volume_down_rounded,
                            size: 64,
                            color: onboardingAccent,
                          ),
                        if (step == 'summary')
                          _SetupCard(
                            rows: [
                              (Icons.check_circle_outline, 'ob_$goal'.tr),
                              if (flow.answers['sound'] != null)
                                (
                                  Icons.music_note_outlined,
                                  'ob_${flow.answers['sound']}'.tr,
                                ),
                              if (flow.answers['duration'] != null)
                                (
                                  Icons.timer_outlined,
                                  'ob_${flow.answers['duration']}'.tr,
                                ),
                            ],
                          ),
                        for (final option in flow.options)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _Choice(
                              label: 'ob_$option'.tr,
                              selected: step == 'goals'
                                  ? flow.selectedGoals.contains(option)
                                  : flow.answers[step] == option,
                              multiple: false,
                              onTap: () => controller.select(option),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                  child: Column(
                    children: [
                      if (controller.hasError.value)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'ob_error'.tr,
                            style: const TextStyle(color: Colors.orangeAccent),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: onboardingAccent,
                            foregroundColor: const Color(0xFF101216),
                            disabledBackgroundColor: const Color(0xFF30383B),
                            minimumSize: const Size.fromHeight(56),
                            padding: const EdgeInsets.symmetric(
                              vertical: 16,
                              horizontal: 20,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          onPressed:
                              flow.canContinue && !controller.isCompleting.value
                              ? controller.next
                              : null,
                          child: Text(
                            (step == 'summary' ? 'ob_access' : 'ob_continue')
                                .tr,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.rows});
  final List<(IconData, String)> rows;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('onboarding-setup-card'),
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: const Color(0xFF1B1F27),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: onboardingAccent.withValues(alpha: 0.25)),
    ),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 20),
            child: Row(
              children: [
                Icon(rows[i].$1, color: onboardingAccent, size: 28),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    rows[i].$2,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.multiple,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final bool multiple;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: const Color(0xFF1B1F27),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? onboardingAccent : Colors.white12,
              width: 2,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                selected
                    ? Icons.check_circle
                    : multiple
                    ? Icons.add_circle_outline
                    : Icons.radio_button_unchecked,
                color: selected ? onboardingAccent : Colors.white54,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Static decorative waveform; it has no audio dependency or playback action.
class SoundIllustration extends StatelessWidget {
  const SoundIllustration({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 160,
      width: double.infinity,
      child: CustomPaint(painter: _WavePainter()),
    ),
  );
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = onboardingAccent
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 35; i++) {
      final x = size.width * (i + 0.5) / 35;
      final h =
          (12 + 42 * math.sin(i * 0.65).abs()) *
          math.sin(math.pi * (i + 1) / 36);
      canvas.drawLine(
        Offset(x, size.height / 2 - h),
        Offset(x, size.height / 2 + h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

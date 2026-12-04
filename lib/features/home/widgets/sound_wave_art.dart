import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Decorative artwork, not a measurement of the playing audio.
class SoundWaveArt extends StatelessWidget {
  const SoundWaveArt({
    super.key,
    this.color = const Color(0xFF72DCC6),
    this.seed = 0,
  });

  final Color color;
  final int seed;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SoundWavePainter(color, seed),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _SoundWavePainter extends CustomPainter {
  const _SoundWavePainter(this.color, this.seed);

  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var line = 0; line < 9; line++) {
      final path = Path();
      paint.color = color.withValues(alpha: 0.12 + line * 0.075);
      for (var step = 0; step <= 100; step++) {
        final progress = step / 100;
        final envelope = math.pow(math.sin(progress * math.pi), 1.4);
        final wave = math.sin(
          progress * math.pi * (3 + seed % 3) + line * 0.24 + seed * 0.6,
        );
        final x = progress * size.width;
        final y =
            size.height / 2 +
            wave * envelope * size.height * 0.33 +
            (line - 4) * 2;
        if (step == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SoundWavePainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.seed != seed;
  }
}

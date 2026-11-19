import 'dart:math';

import 'package:flutter/material.dart';

/// A lightweight, **dependency-free** confetti burst. Spawns a fixed number of
/// paper flakes that rain from the top of its bounds, drifting sideways and
/// spinning under gravity before fading out. Plays once on mount and calls
/// [onComplete] when it finishes.
///
/// Non-interactive by design — drop it in an [Overlay] (or a [Stack]) above
/// content to celebrate a moment without stealing taps. Honours the OS "reduce
/// motion" accessibility setting: when animations are disabled it renders
/// nothing and reports completion on the next frame.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({
    super.key,
    this.particleCount = 90,
    this.duration = const Duration(milliseconds: 2800),
    this.colors,
    this.onComplete,
  });

  /// How many flakes to spawn. Keep it "a little" — 60–100 reads as premium,
  /// more starts to feel like a screensaver.
  final int particleCount;
  final Duration duration;

  /// Festive palette to pick from. Defaults to a brand-pink-led mix.
  final List<Color>? colors;
  final VoidCallback? onComplete;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  static const List<Color> _defaultColors = [
    Color(0xFFE91E64), // brand pink
    Color(0xFFFFC107), // amber
    Color(0xFF4CAF50), // green
    Color(0xFF2196F3), // blue
    Color(0xFFFF7043), // coral
    Color(0xFF9C27B0), // violet
  ];

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final List<_Flake> _flakes;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    final rnd = Random();
    final palette = widget.colors ?? _defaultColors;
    _flakes = List.generate(
      widget.particleCount,
      (_) => _Flake.random(rnd, palette),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish();
    });
    _controller.forward();
  }

  void _finish() {
    if (_completed) return;
    _completed = true;
    widget.onComplete?.call();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Respect the platform "reduce motion" preference — skip the spectacle and
    // report done so any celebration flow still completes.
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _ConfettiPainter(_flakes, _controller),
          size: Size.infinite,
        ),
      ),
    );
  }
}

/// A single confetti flake, positioned in normalised [0,1] space so the painter
/// scales it to whatever bounds it's given.
class _Flake {
  _Flake({
    required this.x0,
    required this.vx,
    required this.vy0,
    required this.color,
    required this.size,
    required this.rotation0,
    required this.spin,
    required this.circle,
    required this.wobble,
  });

  final double x0; // start x (fraction of width)
  final double vx; // horizontal drift (fraction of width over the whole run)
  final double vy0; // initial fall speed (fraction of height)
  final Color color;
  final double size; // longest edge in logical px
  final double rotation0;
  final double spin; // radians over the whole run
  final bool circle;
  final double wobble; // sideways sway amplitude (fraction of width)

  factory _Flake.random(Random rnd, List<Color> palette) {
    return _Flake(
      x0: rnd.nextDouble(),
      vx: (rnd.nextDouble() - 0.5) * 0.4,
      vy0: 0.15 + rnd.nextDouble() * 0.25,
      color: palette[rnd.nextInt(palette.length)],
      size: 6 + rnd.nextDouble() * 8,
      rotation0: rnd.nextDouble() * pi * 2,
      spin: (rnd.nextDouble() - 0.5) * pi * 8,
      circle: rnd.nextBool(),
      wobble: 0.01 + rnd.nextDouble() * 0.03,
    );
  }

  /// Constant downward pull; combined with [vy0] it eases the fall out.
  static const double _gravity = 1.15;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.flakes, this.progress) : super(repaint: progress);

  final List<_Flake> flakes;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t == 0) return;
    final paint = Paint()..style = PaintingStyle.fill;

    for (final f in flakes) {
      // Vertical: launch upward-then-fall feel via gravity term; start just
      // above the top edge so flakes rain into view.
      final y = -0.08 + f.vy0 * t + 0.5 * _Flake._gravity * t * t;
      if (y > 1.1) continue; // fully off-screen — nothing to draw
      final sway = sin(t * pi * 3 + f.rotation0) * f.wobble;
      final x = f.x0 + f.vx * t + sway;

      // Fade in fast, hold, then fade out over the final third.
      final opacity = t < 0.1
          ? t / 0.1
          : t > 0.7
          ? (1 - (t - 0.7) / 0.3).clamp(0.0, 1.0)
          : 1.0;

      paint.color = f.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(x * size.width, y * size.height);
      canvas.rotate(f.rotation0 + f.spin * t);
      if (f.circle) {
        canvas.drawCircle(Offset.zero, f.size / 2, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: f.size,
            height: f.size * 0.5,
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => false;
}

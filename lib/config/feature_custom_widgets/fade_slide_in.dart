import 'package:flutter/material.dart';

/// A lightweight entrance animation: fades in while gently sliding up, giving a
/// widget a premium "reveal" as it appears. Plays once when it mounts.
///
/// Use [delay] to stagger a group of items (e.g. 0ms → 60ms → 120ms down a
/// column) for a cascading reveal. Respects the OS "reduce motion" setting —
/// when animations are disabled it renders the child instantly.
///
/// Caveat: the animation replays whenever a fresh element [State] is created —
/// perfect for content that mounts once (headers, hero blocks, dialogs,
/// above-the-fold rows), but avoid wrapping long `ListView`/`GridView` items
/// that recycle on scroll, or they'll re-animate each time they scroll back in.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 400),
    this.offset = 12,
  });

  final Widget child;

  /// How long to wait before playing — stagger siblings for a cascade.
  final Duration delay;
  final Duration duration;

  /// Vertical distance (logical px) the child travels up into place.
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Honour the platform "reduce motion" accessibility preference.
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _t,
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, widget.offset * (1 - _t.value)),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

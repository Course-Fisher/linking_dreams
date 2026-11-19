import 'package:flutter/material.dart';

/// A slow opacity heartbeat for something that should catch the eye without
/// nagging — today's class badge, a "new" dot, an unread marker.
///
/// Dips to [minOpacity] and back rather than blinking off, so the label stays
/// legible at every point in the cycle — but the default swing is wide and
/// quick enough to read as a blink from across the screen. Use it on a single
/// small element (a pill, a glyph); pulsing a whole card turns a hint into a
/// strobe.
///
/// Honours the OS "reduce motion" setting — the child is then rendered plain,
/// fully opaque, with no ticker running.
class SoftPulse extends StatefulWidget {
  const SoftPulse({
    super.key,
    required this.child,
    this.minOpacity = 0.2,
    this.period = const Duration(milliseconds: 620),
  });

  final Widget child;

  /// How far the fade dips. Higher = subtler; 1.0 would sit still.
  final double minOpacity;

  /// One half-cycle: bright → dim. A full blink is twice this.
  final Duration period;

  @override
  State<SoftPulse> createState() => _SoftPulseState();
}

class _SoftPulseState extends State<SoftPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  late Animation<double> _opacity = _tween();

  Animation<double> _tween() => Tween<double>(
    begin: 1,
    end: widget.minOpacity,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void didUpdateWidget(covariant SoftPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period) _controller.duration = widget.period;
    if (oldWidget.minOpacity != widget.minOpacity) _opacity = _tween();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    // Start/stop from build rather than initState: `disableAnimations` is a
    // MediaQuery value, and it can flip while the widget is on screen.
    if (reduceMotion) {
      if (_controller.isAnimating) _controller.stop();
      return widget.child;
    }
    if (!_controller.isAnimating) _controller.repeat(reverse: true);

    return FadeTransition(opacity: _opacity, child: widget.child);
  }
}

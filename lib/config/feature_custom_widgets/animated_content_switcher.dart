import 'package:flutter/material.dart';

/// Cross-fades and gently lifts between children whenever [child]'s key
/// changes. Use to transition a screen from its skeleton to its loaded
/// content (or to an empty / error state) so the swap feels smooth and
/// premium instead of a hard cut.
///
/// Set [expand] for full-screen bodies that must fill their parent (a
/// `ListView`, or a `Column` with an `Expanded`); leave it off for inline,
/// self-sizing content like a single card.
class AnimatedContentSwitcher extends StatelessWidget {
  const AnimatedContentSwitcher({
    super.key,
    required this.child,
    this.expand = false,
    this.duration = const Duration(milliseconds: 350),
  });

  final Widget child;
  final bool expand;
  final Duration duration;

  static Widget _transition(Widget child, Animation<double> animation) {
    final slide = Tween<Offset>(
      begin: const Offset(0, 0.035),
      end: Offset.zero,
    ).animate(animation);
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(position: slide, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: _transition,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.topCenter,
        fit: expand ? StackFit.expand : StackFit.loose,
        children: [
          ...previousChildren,
          ?currentChild,
        ],
      ),
      child: child,
    );
  }
}

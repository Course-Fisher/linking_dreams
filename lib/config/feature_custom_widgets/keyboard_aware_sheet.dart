import 'dart:math' as math;

import 'package:flutter/material.dart';

class KeyboardAwareSheet extends StatelessWidget {
  const KeyboardAwareSheet({
    super.key,
    required this.child,
    this.maxHeightFactor = 0.9,
  });

  final Widget child;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final usable = media.size.height - media.viewPadding.top;
    final maxHeight = math.max(0.0, usable * maxHeightFactor - keyboard);
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: child,
        ),
      ),
    );
  }
}

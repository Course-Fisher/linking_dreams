import 'package:flutter/material.dart';

import '../../core/constants/index.dart';
import '../../core/extensions/index.dart';

/// A shimmering placeholder block for skeleton loading states. Animates a soft
/// highlight sweep across a rounded rectangle — drop several of these into the
/// shape of the content that's loading for a premium "content coming" feel.
class ShimmerBox extends StatefulWidget {
  const ShimmerBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius,
  });

  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = colors.surfaceContainerHigh;
    final highlight = Color.alphaBlend(
      colors.onSurface.withValues(alpha: 0.05),
      base,
    );

    return ClipRRect(
      borderRadius:
          widget.borderRadius ?? BorderRadius.circular(AppConstants.radius),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(-1 - 2 * _controller.value, 0),
                  end: Alignment(1 - 2 * _controller.value, 0),
                  colors: [base, highlight, base],
                  stops: const [0.35, 0.5, 0.65],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

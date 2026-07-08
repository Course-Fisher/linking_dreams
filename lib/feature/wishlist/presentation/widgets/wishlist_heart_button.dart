import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:linking_dreams/feature/auth/index.dart';

import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../cubit/index.dart';

/// A tappable heart that saves/removes a course from the wishlist, reflecting
/// the shared [WishlistCubit] state. Pops with a small scale animation on tap.
///
/// Requires a [WishlistCubit] above it in the tree.
class WishlistHeartButton extends StatefulWidget {
  const WishlistHeartButton({
    super.key,
    required this.course,
    this.size = 20,
    this.filledBackground = true,
  });

  final CourseModel course;
  final double size;

  /// When true, sits on a translucent circular chip (for overlaying thumbnails).
  final bool filledBackground;

  @override
  State<WishlistHeartButton> createState() => _WishlistHeartButtonState();
}

class _WishlistHeartButtonState extends State<WishlistHeartButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    lowerBound: 0.85,
    upperBound: 1.0,
    value: 1.0,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTap() {
    // Saving to the wishlist is login-only — nudge guests to sign in.
    if (!locator<AuthCubit>().state.isAuthenticated) {
      promptLogin(context, message: 'Log in to save courses');
      return;
    }
    _controller.reverse().then((_) => _controller.forward());
    context.read<WishlistCubit>().toggle(widget.course);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final saved = context.select<WishlistCubit, bool>(
      (cubit) => cubit.isWishlisted(widget.course.id),
    );

    final icon = ScaleTransition(
      scale: _controller,
      child: Icon(
        saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: widget.size,
        color: saved
            ? colors.primary
            : (widget.filledBackground
                  ? colors.onSurface
                  : colors.onSurfaceVariant),
      ),
    );

    return GestureDetector(
      onTap: _onTap,
      behavior: HitTestBehavior.opaque,
      child: widget.filledBackground
          ? Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: 0.9),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: colors.shadow.withValues(alpha: 0.15),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: icon,
            )
          : Padding(padding: const EdgeInsets.all(4), child: icon),
    );
  }
}

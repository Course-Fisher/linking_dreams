import 'package:flutter/material.dart';

import '../../core/constants/index.dart';
import '../../core/extensions/index.dart';

/// A pinned bottom action bar that stays reachable while the keyboard is open.
///
/// **Why this is needed.** `Scaffold.bottomNavigationBar` is laid out at the
/// *physical* bottom of the scaffold: in `_ScaffoldLayout.performLayout` the
/// keyboard inset (`minInsets`) is subtracted only when sizing the **body** —
///
/// ```dart
/// final double bottom = size.height;                 // full height
/// bottomNavigationBarTop = math.max(0.0, bottom - bottomWidgetsHeight);
/// ```
///
/// — so a CTA parked there sits *underneath* the keyboard and simply cannot be
/// tapped. That is the "I can't reach the Post button" bug.
///
/// Padding by `viewInsets.bottom` lifts the bar back into view, and because
/// that padding counts toward `bottomWidgetsHeight`, the body shrinks to match:
/// no overlap in either state.
///
/// The bottom safe area is handled by [SafeArea] rather than added by hand —
/// `MediaQuery.padding.bottom` already collapses to zero once the keyboard
/// covers the gesture bar, so the two insets can never double up.
///
/// Use for form CTAs ("Post", "Save", "Enroll"). **Do not** use for tab bars:
/// a navigation bar riding on top of the keyboard is wrong — those should stay
/// put and let the keyboard cover them.
class KeyboardAwareFooter extends StatelessWidget {
  const KeyboardAwareFooter({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppConstants.spacingMd),
    this.showTopBorder = false,
    this.backgroundColor,
  });

  final Widget child;

  /// Inset around [child]. Applied as [SafeArea.minimum], so it's the floor —
  /// the device's bottom inset wins when it's larger.
  final EdgeInsets padding;

  /// A hairline rule along the top edge, for footers that overlay scrolling
  /// content and need separating from it.
  final bool showTopBorder;

  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      // Tracks the keyboard frame-by-frame as it animates in and out.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor ?? colors.surface,
          border: showTopBorder
              ? Border(top: BorderSide(color: colors.outlineVariant))
              : null,
        ),
        child: SafeArea(top: false, minimum: padding, child: child),
      ),
    );
  }
}

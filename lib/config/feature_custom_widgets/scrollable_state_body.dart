import 'package:flutter/material.dart';

/// Centres [child] in the available space while keeping it *scrollable*, so a
/// surrounding [RefreshIndicator] still receives the drag.
///
/// Empty and error states are naturally short, and a non-scrolling body swallows
/// the pull gesture entirely — meaning pull-to-refresh silently stops working in
/// exactly the states where a user reaches for it. Wrapping the content in an
/// always-scrollable viewport that is at least as tall as its parent fixes that
/// without changing how the state looks.
///
/// When height is unbounded (nested inside a `Column`, another scroll view, …)
/// there is no viewport to fill and no refresh gesture to serve, so this falls
/// back to a plain [Center] rather than throwing on an infinite constraint.
class ScrollableStateBody extends StatelessWidget {
  const ScrollableStateBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) return Center(child: child);
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        );
      },
    );
  }
}

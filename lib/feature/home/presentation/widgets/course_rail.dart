import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// A horizontal rail of cards that is **exactly as tall as its tallest card**.
///
/// Replaces the `SizedBox(height: <literal>) + horizontal ListView` the rails
/// used to be built from. That height had to be chosen for the worst case a
/// card can reach — two-line title, schedule pill, rating row *and* a
/// Bestseller badge — so any rail whose cards fell short of it left the
/// difference as dead space underneath them. Measured on the live catalogue,
/// where no course carries a rating yet, "Recommended for you" ended 108
/// logical pixels above the bottom of its own rail: the cards stopped drawing
/// at y=207 inside a box 316 tall.
///
/// Sizing to content instead of guessing costs lazy building — a [Row] builds
/// every child up front where a `ListView` builds only what is on screen. That
/// is the right trade here: a rail holds one section's courses, not a
/// catalogue, and each card is a thumbnail and five lines of text. Anything
/// long enough for that to matter belongs behind "See all".
class CourseRail extends StatelessWidget {
  const CourseRail({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.spacing = AppConstants.spacingMd,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Gap between cards. Defaults to the rhythm every other rail uses.
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        // `start`, so a card with less to say sits at the top of the rail
        // beside a taller one rather than floating in the middle of it. It
        // also keeps every thumbnail on one line, which is what makes a rail
        // scannable.
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < itemCount; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            itemBuilder(context, i),
          ],
        ],
      ),
    );
  }
}

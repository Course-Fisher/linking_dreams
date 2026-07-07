import 'package:flutter/widgets.dart';

/// Fluent layout helpers to keep widget trees flat and readable.
extension WidgetX on Widget {
  Widget paddingAll(double value) =>
      Padding(padding: EdgeInsets.all(value), child: this);

  Widget paddingSymmetric({double h = 0, double v = 0}) => Padding(
        padding: EdgeInsets.symmetric(horizontal: h, vertical: v),
        child: this,
      );

  Widget paddingOnly({
    double left = 0,
    double top = 0,
    double right = 0,
    double bottom = 0,
  }) =>
      Padding(
        padding: EdgeInsets.only(
          left: left,
          top: top,
          right: right,
          bottom: bottom,
        ),
        child: this,
      );

  Widget get expanded => Expanded(child: this);

  Widget center() => Center(child: this);

  Widget onTap(VoidCallback onTap) =>
      GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: this);
}

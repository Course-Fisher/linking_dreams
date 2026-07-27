import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// The one chip used by every notification filter surface — the active-filter
/// row on the screen and the filter sheet.
///
/// Deliberately restrained: a hairline outline when off, a solid primary fill
/// with a leading check when on. The Home category pills use a gradient and a
/// glow, which reads well for six wide pills in a scrolling row but turns into
/// noise in a wrap of twenty type filters.
///
/// The fixed [_height] matters — a chip in a [Wrap] gets no height from its
/// parent, so without it the rows come out ragged.
class NotificationChip extends StatelessWidget {
  const NotificationChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onRemove,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// When set, the chip shows a trailing ✕ instead of the leading check — the
  /// "active filter, tap to remove" form.
  final VoidCallback? onRemove;

  static const double _height = 34;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isRemovable = onRemove != null;
    final foreground = selected ? colors.onPrimary : colors.onSurface;

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: isRemovable ? onRemove : onTap,
        borderRadius: BorderRadius.circular(100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: _height,
          padding: EdgeInsets.only(
            left: selected && !isRemovable ? 8 : 14,
            right: isRemovable ? 8 : 14,
          ),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected && !isRemovable) ...[
                Icon(Icons.check_rounded, size: 16, color: foreground),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: context.textTheme.labelMedium?.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              if (isRemovable) ...[
                const SizedBox(width: 3),
                Icon(Icons.close_rounded, size: 15, color: foreground),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'notification_chip.dart';

/// The "Filters" sheet: category (single-select) and type (multi-select), with
/// a Clear all / Show results footer. Returns the new [NotificationQuery], or
/// null if dismissed without applying.
///
/// Read state isn't here — it lives in the always-visible segmented control on
/// the screen, since it's the filter people reach for constantly.
///
/// Laid out to fit [CustomBottomSheet], which already supplies the drag handle,
/// the centred title, 24px of horizontal padding, the bottom safe-area inset
/// and a `Flexible` + `SingleChildScrollView` around whatever it's given. So
/// this widget adds **no** scroll view, **no** horizontal padding and **no**
/// bottom inset of its own — each would be applied twice.
class NotificationFilterSheet extends StatefulWidget {
  const NotificationFilterSheet({
    super.key,
    required this.query,
    required this.categories,
    required this.types,
  });

  final NotificationQuery query;
  final List<(NotificationCategory, String)> categories;
  final List<NotificationType> types;

  /// Opens the sheet and returns the query to apply, or null if dismissed.
  static Future<NotificationQuery?> show({
    required BuildContext context,
    required NotificationQuery query,
    required List<(NotificationCategory, String)> categories,
    required List<NotificationType> types,
  }) {
    return CustomBottomSheet.show<NotificationQuery>(
      context: context,
      title: 'Filters',
      child: NotificationFilterSheet(
        query: query,
        categories: categories,
        types: types,
      ),
    );
  }

  @override
  State<NotificationFilterSheet> createState() =>
      _NotificationFilterSheetState();
}

class _NotificationFilterSheetState extends State<NotificationFilterSheet> {
  late NotificationCategory? _category = widget.query.category;
  late final Set<NotificationType> _types = {...widget.query.types};

  bool get _hasSelection => _category != null || _types.isNotEmpty;

  void _clear() => setState(() {
    _category = null;
    _types.clear();
  });

  void _apply() {
    Navigator.of(context).pop(
      widget.query.copyWith(
        category: _category,
        clearCategory: _category == null,
        types: {..._types},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.categories.isNotEmpty) ...[
          // The hints carry the interaction model: one category, any number of
          // types. Without them a wrap of identical chips gives no clue that
          // the two groups behave differently.
          const _SectionLabel('Category', hint: 'Pick one'),
          _ChipWrap(
            children: [
              for (final (category, label) in widget.categories)
                NotificationChip(
                  label: label,
                  selected: _category == category,
                  // Tapping the selected category clears it, so the group
                  // behaves like a radio you can also switch off.
                  onTap: () => setState(
                    () => _category = _category == category ? null : category,
                  ),
                ),
            ],
          ),
        ],
        if (widget.types.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          _SectionLabel(
            'Type',
            hint: _types.isEmpty ? 'Pick any' : '${_types.length} selected',
          ),
          _ChipWrap(
            children: [
              for (final type in widget.types)
                NotificationChip(
                  label: type.label,
                  selected: _types.contains(type),
                  onTap: () => setState(() {
                    if (!_types.remove(type)) _types.add(type);
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppConstants.spacingLg),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _hasSelection ? _clear : null,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('Clear all'),
              ),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _apply,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  backgroundColor: context.colors.onSurface,
                  foregroundColor: context.colors.surface,
                ),
                child: const Text('Show results'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title, {this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingSm + 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            title,
            style: context.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (hint != null)
            Flexible(
              child: Text(
                hint!,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Chips laid out in a wrap. [Wrap] gives its children no height, which is why
/// [NotificationChip] fixes its own — see the note there.
class _ChipWrap extends StatelessWidget {
  const _ChipWrap({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppConstants.spacingSm,
      runSpacing: AppConstants.spacingSm,
      children: children,
    );
  }
}

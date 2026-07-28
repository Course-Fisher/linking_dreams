import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import 'notification_chip.dart';
import 'notification_filter_sheet.dart';

/// The filter controls above the list, split by how often each is used.
///
///  * **Read state** — a segmented All / Unread / Read control, always visible.
///    It's the filter people reach for constantly, so it costs one tap.
///  * **Category & type** — behind a "Filters" button with a count badge. There
///    are four categories and twenty-odd types; as a scrolling pill row they
///    were unreadable and most of them sat off-screen.
///
/// Whatever is active from the sheet comes back as a row of removable chips, so
/// a filtered list always says *why* it's short and can be undone in one tap.
class NotificationFilterBar extends StatelessWidget {
  const NotificationFilterBar({
    super.key,
    required this.query,
    required this.filters,
    required this.onChanged,
  });

  final NotificationQuery query;
  final NotificationFilters filters;
  final ValueChanged<NotificationQuery> onChanged;

  /// Category options, dropping any the server sent that this build can't map
  /// onto a `NotificationCategory` (the API only accepts the four it defines).
  List<(NotificationCategory, String)> get _categories => [
    for (final option in filters.categories)
      if (NotificationCategory.fromWire(option.wire) case final category?)
        (category, option.label),
  ];

  List<NotificationType> get _types => [
    for (final option in filters.types)
      if (NotificationType.fromWire(option.wire) case final type
          when type != NotificationType.unknown)
        type,
  ];

  /// How many sheet filters are on — the badge on the Filters button. Read
  /// state isn't counted; the segmented control already shows it.
  int get _activeCount => (query.category == null ? 0 : 1) + query.types.length;

  Future<void> _openSheet(BuildContext context) async {
    final result = await NotificationFilterSheet.show(
      context: context,
      query: query,
      categories: _categories,
      types: _types,
    );
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final canFilterFurther = _categories.isNotEmpty || _types.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _ReadStateSelector(
                isRead: query.isRead,
                onChanged: (isRead) => onChanged(
                  query.copyWith(isRead: isRead, clearIsRead: isRead == null),
                ),
              ),
            ),
            if (canFilterFurther) ...[
              const SizedBox(width: AppConstants.spacingSm),
              _FiltersButton(
                count: _activeCount,
                onTap: () => _openSheet(context),
              ),
            ],
          ],
        ),
        if (_activeCount > 0) ...[
          const SizedBox(height: AppConstants.spacingMd),
          _ActiveFilters(
            query: query,
            categories: _categories,
            onChanged: onChanged,
          ),
        ],
      ],
    );
  }
}

/// All / Unread / Read, as a standard Material segmented control.
class _ReadStateSelector extends StatelessWidget {
  const _ReadStateSelector({required this.isRead, required this.onChanged});

  /// null = all, false = unread only, true = read only.
  final bool? isRead;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SegmentedButton<int>(
      // `bool?` isn't a usable segment value (null can't be a selected item),
      // so the three states are indexed and mapped back on selection.
      segments: const [
        ButtonSegment(value: 0, label: Text('All')),
        ButtonSegment(value: 1, label: Text('Unread')),
        ButtonSegment(value: 2, label: Text('Read')),
      ],
      selected: {
        switch (isRead) {
          null => 0,
          false => 1,
          true => 2,
        },
      },
      // The check would shove the labels sideways on every tap.
      showSelectedIcon: false,
      onSelectionChanged: (selection) => onChanged(switch (selection.first) {
        1 => false,
        2 => true,
        _ => null,
      }),
      style: SegmentedButton.styleFrom(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurfaceVariant,
        selectedBackgroundColor: colors.primary,
        selectedForegroundColor: colors.onPrimary,
        side: BorderSide(color: colors.outlineVariant, width: 1.2),
        textStyle: context.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppConstants.spacingSm),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _FiltersButton extends StatelessWidget {
  const _FiltersButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final active = count > 0;
    return Semantics(
      button: true,
      label: active ? 'Filters, $count applied' : 'Filters',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingSm + 4,
          ),
          decoration: BoxDecoration(
            color: active ? colors.primary : colors.surface,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: active ? colors.primary : colors.outlineVariant,
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 17,
                color: active ? colors.onPrimary : colors.onSurface,
              ),
              if (active) ...[
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: context.textTheme.labelMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The chips for whatever the sheet applied, each removable, plus a "Clear all"
/// once more than one is on.
class _ActiveFilters extends StatelessWidget {
  const _ActiveFilters({
    required this.query,
    required this.categories,
    required this.onChanged,
  });

  final NotificationQuery query;
  final List<(NotificationCategory, String)> categories;
  final ValueChanged<NotificationQuery> onChanged;

  String _categoryLabel(NotificationCategory category) {
    for (final (candidate, label) in categories) {
      if (candidate == category) return label;
    }
    return category.label;
  }

  @override
  Widget build(BuildContext context) {
    final category = query.category;
    final showClearAll = (category == null ? 0 : 1) + query.types.length > 1;

    return Wrap(
      spacing: AppConstants.spacingSm,
      runSpacing: AppConstants.spacingSm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (category != null)
          NotificationChip(
            label: _categoryLabel(category),
            selected: true,
            onTap: () {},
            onRemove: () => onChanged(query.copyWith(clearCategory: true)),
          ),
        for (final type in query.types)
          NotificationChip(
            label: type.label,
            selected: true,
            onTap: () {},
            onRemove: () => onChanged(query.toggleType(type)),
          ),
        if (showClearAll)
          TextButton(
            onPressed: () =>
                onChanged(query.copyWith(clearCategory: true, types: const {})),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingSm,
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Clear all',
              style: context.textTheme.labelMedium?.copyWith(
                color: context.colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

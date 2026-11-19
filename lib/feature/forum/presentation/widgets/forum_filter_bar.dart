import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import 'forum_reply_composer.dart' show kPillFieldBorder;

/// The sticky forum toolbar: a search field, horizontally-scrolling type chips
/// (All / Questions / Discussions / Announcements) and a sort selector. Reads
/// and writes the [ForumListCubit].
class ForumFilterBar extends StatefulWidget {
  const ForumFilterBar({super.key});

  @override
  State<ForumFilterBar> createState() => _ForumFilterBarState();
}

class _ForumFilterBarState extends State<ForumFilterBar> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: context.read<ForumListCubit>().state.search,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cubit = context.read<ForumListCubit>();
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMd,
        AppConstants.spacingSm,
        AppConstants.spacingMd,
        AppConstants.spacingSm,
      ),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: cubit.applySearch,
            textInputAction: TextInputAction.search,
            style: context.textTheme.bodyMedium,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search discussions',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          cubit.applySearch('');
                        },
                      ),
              ),
              filled: true,
              fillColor: colors.surfaceContainerHighest,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppConstants.spacingSm + 2,
              ),
              border: kPillFieldBorder,
              enabledBorder: kPillFieldBorder,
              focusedBorder: kPillFieldBorder,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          BlocBuilder<ForumListCubit, ForumListState>(
            buildWhen: (p, c) => p.type != c.type || p.sort != c.sort,
            builder: (context, state) {
              return Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _TypeChip(
                            label: 'All',
                            selected: state.type == null,
                            onTap: () => cubit.setType(null),
                          ),
                          for (final t in ForumThreadType.values)
                            _TypeChip(
                              label: _plural(t),
                              selected: state.type == t,
                              onTap: () => cubit.setType(t),
                            ),
                        ],
                      ),
                    ),
                  ),
                  _SortButton(sort: state.sort, onSelected: cubit.setSort),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _plural(ForumThreadType t) => switch (t) {
    ForumThreadType.question => 'Questions',
    ForumThreadType.discussion => 'Discussions',
    ForumThreadType.announcement => 'Announcements',
  };
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(right: AppConstants.spacingSm),
      child: Material(
        color: selected ? colors.primary : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppConstants.radius * 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppConstants.radius * 4),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMd,
              vertical: AppConstants.spacingSm,
            ),
            child: Text(
              label,
              style: context.textTheme.labelMedium?.copyWith(
                color: selected ? colors.onPrimary : colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton({required this.sort, required this.onSelected});

  final ForumSort sort;
  final ValueChanged<ForumSort> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopupMenuButton<ForumSort>(
      initialValue: sort,
      onSelected: onSelected,
      tooltip: 'Sort',
      position: PopupMenuPosition.under,
      itemBuilder: (context) => [
        for (final s in ForumSort.values)
          PopupMenuItem(value: s, child: Text(s.label)),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppConstants.spacingSm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded, size: 18, color: colors.onSurface),
            const SizedBox(width: 2),
            Text(
              sort.label,
              style: context.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

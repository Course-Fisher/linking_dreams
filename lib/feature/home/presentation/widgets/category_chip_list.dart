import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

/// Horizontally-scrolling row of category filter chips. Tapping the already
/// selected chip clears the filter (handled by the caller via [onSelected]).
class CategoryChipList extends StatelessWidget {
  const CategoryChipList({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<CategoryModel> categories;
  final int? selectedId;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, _) =>
            const SizedBox(width: AppConstants.spacingSm),
        itemBuilder: (context, index) {
          final category = categories[index];
          return ChoiceChip(
            label: Text(category.title),
            selected: category.id == selectedId,
            onSelected: (_) => onSelected(category.id),
          );
        },
      ),
    );
  }
}

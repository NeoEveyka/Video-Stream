import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../utils/constants.dart';

/// Horizontal category selector bar for filtering views in Library Screen
class LibraryCategoryChips extends StatelessWidget {
  final String activeCategory;
  final int recentCount;
  final int bookmarkCount;
  final int pluginCount;
  final ValueChanged<String> onCategorySelected;

  const LibraryCategoryChips({
    super.key,
    required this.activeCategory,
    required this.recentCount,
    required this.bookmarkCount,
    required this.pluginCount,
    required this.onCategorySelected,
  });

  @override
  Widget build(BuildContext context) {
    final categories = [
      {
        'id': 'hub',
        'label': 'Overview',
        'icon': Icons.dashboard_rounded,
        'count': null,
      },
      {
        'id': 'recent',
        'label': 'Recent',
        'icon': Icons.video_collection_rounded,
        'count': recentCount,
      },
      {
        'id': 'bookmarks',
        'label': 'Bookmarks',
        'icon': Icons.bookmark_rounded,
        'count': bookmarkCount,
      },
      {
        'id': 'plugins',
        'label': 'Plugins',
        'icon': Icons.extension_rounded,
        'count': pluginCount,
      },
      {
        'id': 'party',
        'label': 'Watch Party',
        'icon': Icons.celebration_rounded,
        'count': null,
      },
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: categories.map((cat) {
            final isSelected = activeCategory == cat['id'];
            final count = cat['count'] as int?;

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                showCheckmark: false,
                avatar: Icon(
                  cat['icon'] as IconData,
                  size: 15,
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                ),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      cat['label'] as String,
                      style: TextStyle(
                        color: isSelected ? Colors.white : AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      ),
                    ),
                    if (count != null) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.25)
                              : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          "$count",
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                selected: isSelected,
                selectedColor: AppColors.primary,
                backgroundColor: AppColors.cardBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.glassBorder,
                  ),
                ),
                onSelected: (val) {
                  if (val) {
                    HapticFeedback.selectionClick();
                    onCategorySelected(cat['id'] as String);
                  }
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

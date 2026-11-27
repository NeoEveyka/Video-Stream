import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../utils/constants.dart';

/// Compact, horizontal category selector bar for filtering views in Library Screen
class LibraryCategoryChips extends StatelessWidget {
  final String activeCategory;
  final int albumCount;
  final int recentCount;
  final int bookmarkCount;
  final int likedCount;
  final ValueChanged<String> onCategorySelected;

  const LibraryCategoryChips({
    super.key,
    required this.activeCategory,
    this.albumCount = 0,
    required this.recentCount,
    required this.bookmarkCount,
    this.likedCount = 0,
    required this.onCategorySelected,
  });

  @override
  Widget build(BuildContext context) {
    final categories = [
      {
        'id': 'hub',
        'label': 'All Library',
        'icon': Icons.dashboard_rounded,
        'count': null,
      },
      {
        'id': 'albums',
        'label': 'Albums',
        'icon': Icons.collections_bookmark_rounded,
        'count': albumCount,
      },
      {
        'id': 'bookmarks',
        'label': 'Saved',
        'icon': Icons.bookmark_rounded,
        'count': bookmarkCount,
      },
      {
        'id': 'recent',
        'label': 'My Uploads',
        'icon': Icons.video_collection_rounded,
        'count': recentCount,
      },
      {
        'id': 'liked',
        'label': 'Liked',
        'icon': Icons.thumb_up_alt_rounded,
        'count': likedCount,
      },
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: categories.map((cat) {
            final isSelected = activeCategory == cat['id'];
            final count = cat['count'] as int?;

            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                showCheckmark: false,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                labelPadding:
                    const EdgeInsets.symmetric(horizontal: 4, vertical: -2),
                avatar: Icon(
                  cat['icon'] as IconData,
                  size: 14,
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                ),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      cat['label'] as String,
                      style: TextStyle(
                        color: isSelected ? Colors.white : AppColors.textPrimary,
                        fontSize: 11.5,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                      ),
                    ),
                    if (count != null) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4.5,
                          vertical: 0.5,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.25)
                              : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          "$count",
                          style: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : AppColors.textSecondary,
                            fontSize: 9.5,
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
                  borderRadius: BorderRadius.circular(10),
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

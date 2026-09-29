import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/album_model.dart';
import '../../providers/album_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/album_card.dart';

class RecentAddedScreen extends StatefulWidget {
  const RecentAddedScreen({super.key});

  @override
  State<RecentAddedScreen> createState() => _RecentAddedScreenState();
}

class _RecentAddedScreenState extends State<RecentAddedScreen> {
  String _searchQuery = '';
  String _currentSortMode = 'recent'; // 'recent', 'random', 'date_desc', 'date_asc', 'name_asc', 'name_desc', 'items_desc'
  int _randomSeed = DateTime.now().millisecondsSinceEpoch;
  String _selectedFilter = 'All'; // 'All', 'Free', 'Paid'

  void _showSortFilterBottomSheet() {
    final sortOptions = [
      {
        'id': 'recent',
        'title': 'Recently Added (Default)',
        'subtitle': 'Most recently created & added collections at top',
        'icon': Icons.bolt_rounded,
        'color': Colors.amber,
      },
      {
        'id': 'random',
        'title': 'Random / Shuffle',
        'subtitle': 'Mixed & randomized sequence',
        'icon': Icons.shuffle_rounded,
        'color': Colors.deepOrangeAccent,
      },
      {
        'id': 'date_desc',
        'title': 'Date (Newest First)',
        'subtitle': 'Latest added albums at top',
        'icon': Icons.calendar_month_rounded,
        'color': Colors.cyanAccent,
      },
      {
        'id': 'date_asc',
        'title': 'Date (Oldest First)',
        'subtitle': 'First added albums at top',
        'icon': Icons.history_rounded,
        'color': Colors.amberAccent,
      },
      {
        'id': 'name_asc',
        'title': 'Name (A to Z)',
        'subtitle': 'Alphabetical title order',
        'icon': Icons.sort_by_alpha_rounded,
        'color': Colors.lightGreenAccent,
      },
      {
        'id': 'name_desc',
        'title': 'Name (Z to A)',
        'subtitle': 'Reverse alphabetical title order',
        'icon': Icons.sort_by_alpha_rounded,
        'color': Colors.orangeAccent,
      },
      {
        'id': 'items_desc',
        'title': 'Most Items',
        'subtitle': 'Albums with most videos/images at top',
        'icon': Icons.video_collection_rounded,
        'color': Colors.purpleAccent,
      },
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctxState, setModalState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.tune_rounded, color: Colors.amber, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Sort & Filter Albums",
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            "Customize recent albums view",
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    if (_currentSortMode != 'recent' || _selectedFilter != 'All')
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _currentSortMode = 'recent';
                            _selectedFilter = 'All';
                          });
                          setModalState(() {});
                        },
                        child: const Text(
                          "Reset",
                          style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),

                // ── Access Tier Filter ─────────────────────
                Text(
                  "ACCESS TYPE",
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textMuted, letterSpacing: 0.8),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildFilterChip("All", ctxState, setModalState),
                    const SizedBox(width: 8),
                    _buildFilterChip("Free", ctxState, setModalState),
                    const SizedBox(width: 8),
                    _buildFilterChip("Paid", ctxState, setModalState),
                  ],
                ),
                const SizedBox(height: 18),

                // ── Sort Options ──────────────────────────
                Text(
                  "SORT BY",
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textMuted, letterSpacing: 0.8),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.38,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortOptions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final opt = sortOptions[index];
                      final isSelected = _currentSortMode == opt['id'];
                      final color = opt['color'] as Color;
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            setState(() {
                              _currentSortMode = opt['id'] as String;
                              if (opt['id'] == 'random') {
                                _randomSeed = DateTime.now().millisecondsSinceEpoch;
                              }
                            });
                            setModalState(() {});
                            Navigator.pop(ctx);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.amber.withValues(alpha: 0.15) : AppColors.cardBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? Colors.amber : AppColors.glassBorder,
                                width: isSelected ? 1.5 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(opt['icon'] as IconData, color: color, size: 18),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        opt['title'] as String,
                                        style: TextStyle(
                                          color: isSelected ? Colors.amber : AppColors.textPrimary,
                                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        opt['subtitle'] as String,
                                        style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(Icons.check_circle_rounded, color: Colors.amber, size: 20),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterChip(String label, BuildContext ctx, StateSetter setModalState) {
    final isSelected = _selectedFilter == label;
    return GestureDetector(
      onTap: () {
        setState(() => _selectedFilter = label);
        setModalState(() {});
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.amber.withValues(alpha: 0.2) : AppColors.cardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? Colors.amber : AppColors.glassBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.amber : AppColors.textPrimary,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final albumProvider = context.watch<AlbumProvider>();

    // 1. Gather all top-level root albums (Sub-albums remain nested inside parent albums)
    final Set<String> seenAlbumIds = {};
    final List<AlbumModel> recentAlbums = [];
    for (final album in albumProvider.rootAlbums) {
      if (!seenAlbumIds.contains(album.id)) {
        seenAlbumIds.add(album.id);
        recentAlbums.add(album);
      }
    }

    // 2. Sort by selected sort mode
    if (_currentSortMode == 'random') {
      recentAlbums.shuffle(Random(_randomSeed));
    } else {
      recentAlbums.sort((a, b) {
        if (_currentSortMode == 'recent' || _currentSortMode == 'date_desc') {
          final cmp = b.createdAt.compareTo(a.createdAt);
          if (cmp != 0) return cmp;
        } else if (_currentSortMode == 'date_asc') {
          final cmp = a.createdAt.compareTo(b.createdAt);
          if (cmp != 0) return cmp;
        } else if (_currentSortMode == 'name_asc') {
          final cmp = a.title.toLowerCase().compareTo(b.title.toLowerCase());
          if (cmp != 0) return cmp;
        } else if (_currentSortMode == 'name_desc') {
          final cmp = b.title.toLowerCase().compareTo(a.title.toLowerCase());
          if (cmp != 0) return cmp;
        } else if (_currentSortMode == 'items_desc') {
          final cmp = b.linkIds.length.compareTo(a.linkIds.length);
          if (cmp != 0) return cmp;
        }
        final aId = int.tryParse(a.id) ?? 0;
        final bId = int.tryParse(b.id) ?? 0;
        return bId.compareTo(aId);
      });
    }

    // 3. Search & Access Filter
    final filteredAlbums = recentAlbums.where((album) {
      final matchesFilter = _selectedFilter == 'All' ||
          (_selectedFilter == 'Free' && !album.isPaid) ||
          (_selectedFilter == 'Paid' && album.isPaid);
      final matchesSearch = _searchQuery.isEmpty ||
          album.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          album.description.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          album.userName.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesFilter && matchesSearch;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.fiber_new_rounded,
                color: Colors.amber,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Recent Added Albums",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  "Your latest added & bulk upload collections",
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ── Search Header + Filter Button ──────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              color: AppColors.surface.withValues(alpha: 0.5),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: TextField(
                        onChanged: (val) => setState(() => _searchQuery = val.trim()),
                        style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: "Search recent albums by title or creator...",
                          hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
                          prefixIcon: Icon(Icons.search_rounded,
                              color: AppColors.primaryLight, size: 20),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.clear_rounded,
                                      color: AppColors.textMuted, size: 18),
                                  onPressed: () => setState(() => _searchQuery = ''),
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _showSortFilterBottomSheet,
                    child: Container(
                      height: 44,
                      width: 44,
                      decoration: BoxDecoration(
                        color: (_currentSortMode != 'recent' || _selectedFilter != 'All')
                            ? Colors.amber.withValues(alpha: 0.2)
                            : AppColors.cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: (_currentSortMode != 'recent' || _selectedFilter != 'All')
                              ? Colors.amber
                              : AppColors.glassBorder,
                          width: (_currentSortMode != 'recent' || _selectedFilter != 'All')
                              ? 1.5
                              : 1.0,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            color: (_currentSortMode != 'recent' || _selectedFilter != 'All')
                                ? Colors.amber
                                : AppColors.textSecondary,
                            size: 20,
                          ),
                          if (_currentSortMode != 'recent' || _selectedFilter != 'All')
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: Colors.amber,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Main Content List ─────────────────────────────────────
            Expanded(
              child: filteredAlbums.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.collections_bookmark_rounded,
                            size: 64,
                            color: AppColors.textMuted.withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _searchQuery.isNotEmpty
                                ? "No recent albums found matching filter"
                                : "No recently added albums yet!",
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "Albums you create or add will appear here automatically.",
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 100),
                      children: [
                        // ── 1. Horizontal Recent Albums Carousel Section ──────────
                        if (filteredAlbums.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.5)),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.bolt_rounded, color: AppColors.primaryLight, size: 16),
                                          SizedBox(width: 4),
                                          Text(
                                            "RECENT COLLECTIONS",
                                            style: TextStyle(
                                              color: AppColors.primaryLight,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      "(${filteredAlbums.length} Collections)",
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  "Swipe 👉",
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Horizontal Carousel
                          SizedBox(
                            height: 220,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: filteredAlbums.length,
                              itemBuilder: (context, index) {
                                final album = filteredAlbums[index];
                                return Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: AlbumCard(
                                    album: album,
                                    isHorizontal: true,
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // ── 2. All Recent Albums Vertical Section ────────────────
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "All Recent Albums (${filteredAlbums.length})",
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (_searchQuery.isNotEmpty)
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _searchQuery = '';
                                  }),
                                  child: Text(
                                    "Reset Search",
                                    style: TextStyle(
                                      color: AppColors.primaryLight,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        // Vertical List Items
                        ...filteredAlbums.map((album) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: AlbumCard(
                              album: album,
                              isHorizontal: false,
                            ),
                          );
                        }),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
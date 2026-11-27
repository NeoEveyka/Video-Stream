import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/link_model.dart';
import '../../providers/link_provider.dart';
import '../../services/watch_history_service.dart';
import '../../utils/constants.dart';
import '../../widgets/skeleton_loader.dart';
import '../../widgets/fast_network_image.dart';
import '../player/video_player_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<WatchEntry> _entries = [];
  bool _isLoading = true;
  bool _isSearchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Filter States
  String _selectedDayFilter = 'All'; // 'All', 'Today', 'Yesterday', 'This Week', 'Earlier'
  String _selectedTimeFilter = 'All'; // 'All', 'Morning', 'Afternoon', 'Evening', 'Night'

  // Multi-select state
  bool _isSelectionMode = false;
  final Set<String> _selectedEntryKeys = {};

  final List<String> _dayFilters = [
    'All',
    'Today',
    'Yesterday',
    'This Week',
    'Earlier',
  ];

  final List<Map<String, dynamic>> _timeFilters = [
    {'id': 'All', 'label': 'All Times', 'icon': Icons.access_time_filled_rounded, 'color': AppColors.textMuted},
    {'id': 'Morning', 'label': 'Morning 🌅', 'icon': Icons.wb_sunny_rounded, 'color': Colors.amber},
    {'id': 'Afternoon', 'label': 'Afternoon ☀️', 'icon': Icons.wb_sunny_outlined, 'color': Colors.orangeAccent},
    {'id': 'Evening', 'label': 'Evening 🌆', 'icon': Icons.nights_stay_outlined, 'color': Colors.purpleAccent},
    {'id': 'Night', 'label': 'Night 🌙', 'icon': Icons.bedtime_rounded, 'color': Colors.indigoAccent},
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _searchController.addListener(() {
      if (_searchQuery != _searchController.text) {
        setState(() {
          _searchQuery = _searchController.text.trim().toLowerCase();
        });
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _getEntryKey(WatchEntry e) {
    if (e.linkId.isNotEmpty) return e.linkId;
    if (e.originalUrl.isNotEmpty) return e.originalUrl;
    return '${e.watchedAt.millisecondsSinceEpoch}_${e.title}';
  }

  Future<void> _loadHistory() async {
    if (mounted) setState(() => _isLoading = true);

    final provider = context.read<LinkProvider>();
    final localEntries = await WatchHistoryService.loadDeduped(includeTemp: true);
    final fsHistory = provider.watchHistoryLinks;

    final merged = <String, WatchEntry>{};

    for (final e in localEntries) {
      if (e.title.isEmpty && e.originalUrl.isEmpty && e.linkId.isEmpty) {
        continue;
      }
      final key = e.linkId.isNotEmpty ? e.linkId : e.originalUrl;
      if (key.isNotEmpty) {
        merged[key] = e;
      }
    }

    for (final link in fsHistory) {
      final key = link.id.isNotEmpty ? link.id : link.originalUrl;
      if (key.isNotEmpty && !merged.containsKey(key)) {
        merged[key] = WatchEntry(
          linkId: link.id,
          watchedAt: link.createdAt,
          title: link.title,
          thumbnailUrl: link.thumbnailUrl,
          originalUrl: link.originalUrl,
          extractedMp4Url: link.extractedMp4Url ?? '',
          category: link.category,
          isPortrait: link.isPortrait,
        );
      }
    }

    final entries = merged.values.toList()
      ..sort((a, b) => b.watchedAt.compareTo(a.watchedAt));

    if (mounted) {
      setState(() {
        _entries = entries;
        _isLoading = false;
      });
    }
  }

  Future<void> _clearHistory() async {
    final linkProvider = context.read<LinkProvider>();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.glassBorder, width: 0.8),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.delete_sweep_rounded, color: AppColors.danger, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "Clear History?",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          "All your watch history items will be permanently removed. This action cannot be undone.",
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: Text(
              "Cancel",
              style: TextStyle(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.delete_forever_rounded, size: 18, color: Colors.white),
            label: const Text(
              "Clear All",
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      if (mounted) setState(() => _isLoading = true);
      await linkProvider.clearHistory();
      if (mounted) {
        setState(() {
          _entries = [];
          _isLoading = false;
          _isSelectionMode = false;
          _selectedEntryKeys.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                SizedBox(width: 10),
                Text("Watch history cleared successfully"),
              ],
            ),
            backgroundColor: AppColors.surface,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    }
  }

  Future<void> _deleteEntry(WatchEntry entry) async {
    final linkProvider = context.read<LinkProvider>();
    await linkProvider.deleteWatchHistoryEntry(entry.linkId, originalUrl: entry.originalUrl);
    await WatchHistoryService.deleteEntry(entry.linkId, originalUrl: entry.originalUrl);
    if (mounted) {
      setState(() {
        _entries.removeWhere((e) =>
            (entry.linkId.isNotEmpty && e.linkId == entry.linkId) ||
            (entry.originalUrl.isNotEmpty && e.originalUrl == entry.originalUrl));
        _selectedEntryKeys.remove(_getEntryKey(entry));
        if (_selectedEntryKeys.isEmpty) _isSelectionMode = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("Removed from History"),
          backgroundColor: AppColors.surface,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(milliseconds: 1800),
        ),
      );
    }
  }

  Future<void> _deleteSelectedEntries() async {
    if (_selectedEntryKeys.isEmpty) return;
    final toDelete = _entries.where((e) => _selectedEntryKeys.contains(_getEntryKey(e))).toList();
    final linkProvider = context.read<LinkProvider>();

    for (final entry in toDelete) {
      await linkProvider.deleteWatchHistoryEntry(entry.linkId, originalUrl: entry.originalUrl);
      await WatchHistoryService.deleteEntry(entry.linkId, originalUrl: entry.originalUrl);
    }

    if (mounted) {
      setState(() {
        _entries.removeWhere((e) => _selectedEntryKeys.contains(_getEntryKey(e)));
        _selectedEntryKeys.clear();
        _isSelectionMode = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Removed ${toDelete.length} items from History"),
          backgroundColor: AppColors.surface,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  void _openPlayer(BuildContext context, LinkModel link) {
    final linkProv = context.read<LinkProvider>();
    final isAlreadySaved = linkProv.isUrlAlreadySaved(link.originalUrl) ||
        linkProv.uploadedLinks.any((l) => l.id == link.id) ||
        linkProv.savedLinks.any((l) => l.id == link.id);
    Navigator.push(
      context,
      VideoPlayerScreen.route(
        link: link,
        isTempPlayback: !isAlreadySaved,
      ),
    ).then((_) => _loadHistory());
  }

  /// Returns Time Slot details (Morning, Afternoon, Evening, Night) for a DateTime
  static Map<String, dynamic> getTimeSlot(DateTime dt) {
    final hour = dt.hour;
    if (hour >= 5 && hour < 12) {
      return {
        'id': 'Morning',
        'label': 'Morning',
        'emoji': '🌅',
        'icon': Icons.wb_sunny_rounded,
        'color': Colors.amber,
        'timeRange': '5:00 AM - 12:00 PM',
      };
    } else if (hour >= 12 && hour < 17) {
      return {
        'id': 'Afternoon',
        'label': 'Afternoon',
        'emoji': '☀️',
        'icon': Icons.wb_sunny_outlined,
        'color': Colors.orangeAccent,
        'timeRange': '12:00 PM - 5:00 PM',
      };
    } else if (hour >= 17 && hour < 21) {
      return {
        'id': 'Evening',
        'label': 'Evening',
        'emoji': '🌆',
        'icon': Icons.nights_stay_outlined,
        'color': Colors.purpleAccent,
        'timeRange': '5:00 PM - 9:00 PM',
      };
    } else {
      return {
        'id': 'Night',
        'label': 'Night',
        'emoji': '🌙',
        'icon': Icons.bedtime_rounded,
        'color': Colors.indigoAccent,
        'timeRange': '9:00 PM - 5:00 AM',
      };
    }
  }

  /// Filter entries by Day, Time Slot, and Search Query
  List<WatchEntry> _filterEntries(List<WatchEntry> entries) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final weekStart = today.subtract(Duration(days: today.weekday - 1));

    return entries.where((entry) {
      final date = DateTime(
        entry.watchedAt.year,
        entry.watchedAt.month,
        entry.watchedAt.day,
      );

      // Search Query filter
      if (_searchQuery.isNotEmpty) {
        final titleMatches = entry.title.toLowerCase().contains(_searchQuery);
        final urlMatches = entry.originalUrl.toLowerCase().contains(_searchQuery);
        final categoryMatches = entry.category.toLowerCase().contains(_searchQuery);
        if (!titleMatches && !urlMatches && !categoryMatches) return false;
      }

      // Day filter
      bool matchesDay = true;
      if (_selectedDayFilter == 'Today') {
        matchesDay = (date == today);
      } else if (_selectedDayFilter == 'Yesterday') {
        matchesDay = (date == yesterday);
      } else if (_selectedDayFilter == 'This Week') {
        matchesDay = (date.isAfter(weekStart) || date == weekStart);
      } else if (_selectedDayFilter == 'Earlier') {
        matchesDay = date.isBefore(weekStart);
      }

      // Time filter
      bool matchesTime = true;
      if (_selectedTimeFilter != 'All') {
        final slot = getTimeSlot(entry.watchedAt);
        matchesTime = (slot['id'] == _selectedTimeFilter);
      }

      return matchesDay && matchesTime;
    }).toList();
  }

  /// Groups entries by Day
  Map<String, List<WatchEntry>> _groupEntriesByDay(List<WatchEntry> entries) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final weekStart = today.subtract(Duration(days: today.weekday - 1));

    final Map<String, List<WatchEntry>> groups = {};

    for (final entry in entries) {
      final date = DateTime(
        entry.watchedAt.year,
        entry.watchedAt.month,
        entry.watchedAt.day,
      );

      String dayCategory;
      if (date == today) {
        dayCategory = 'Today';
      } else if (date == yesterday) {
        dayCategory = 'Yesterday';
      } else if (date.isAfter(weekStart) || date == weekStart) {
        dayCategory = 'This Week';
      } else {
        dayCategory = 'Earlier';
      }

      groups.putIfAbsent(dayCategory, () => []);
      groups[dayCategory]!.add(entry);
    }

    return groups;
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour;
    final m = dt.minute.toString().padLeft(2, '0');
    final period = h >= 12 ? 'PM' : 'AM';
    final hour = h % 12 == 0 ? 12 : h % 12;
    return '$hour:$m $period';
  }

  String _formatDate(DateTime dt) {
    const months = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[dt.month]} ${dt.day}';
  }

  @override
  Widget build(BuildContext context) {
    final allLinks = [
      ...context.watch<LinkProvider>().publicLinks,
      ...context.watch<LinkProvider>().uploadedLinks,
      ...context.watch<LinkProvider>().savedLinks,
      ...context.watch<LinkProvider>().watchHistoryLinks,
    ];

    final linkMap = {
      for (final l in allLinks)
        if (l.id.isNotEmpty) l.id: l
    };
    final urlMap = {
      for (final l in allLinks)
        if (l.originalUrl.isNotEmpty) l.originalUrl: l
    };

    final validEntries = _entries.where((e) {
      final hasLink = linkMap.containsKey(e.linkId) || (e.originalUrl.isNotEmpty && urlMap.containsKey(e.originalUrl));
      final hasMetadata = e.title.isNotEmpty || e.originalUrl.isNotEmpty;
      return hasLink || hasMetadata;
    }).toList();

    final filteredEntries = _filterEntries(validEntries);
    final groupedData = _groupEntriesByDay(filteredEntries);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar(validEntries.length, filteredEntries.length),
      body: _isLoading
          ? ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              itemCount: 6,
              itemBuilder: (context, index) => const SkeletonLinkCard(),
            )
          : validEntries.isEmpty
              ? _buildEmptyState()
              : Column(
                  children: [
                    // ── Search & Filter Controls ─────────────────────────
                    _buildFilterSection(validEntries),

                    // ── History List / Search Results ───────────────────
                    Expanded(
                      child: filteredEntries.isEmpty
                          ? _buildNoResultsState()
                          : RefreshIndicator(
                              onRefresh: _loadHistory,
                              color: AppColors.primary,
                              backgroundColor: AppColors.surface,
                              child: ListView(
                                padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                                children: [
                                  for (final dayGroup in groupedData.entries) ...[
                                    _buildDaySectionHeader(dayGroup.key, dayGroup.value.length),
                                    const SizedBox(height: 8),
                                    ...dayGroup.value.map((entry) {
                                      LinkModel? link = linkMap[entry.linkId] ??
                                          (entry.originalUrl.isNotEmpty ? urlMap[entry.originalUrl] : null);
                                      if (link == null && (entry.title.isNotEmpty || entry.originalUrl.isNotEmpty)) {
                                        link = entry.toLinkModel();
                                      }
                                      if (link == null) return const SizedBox.shrink();

                                      final entryKey = _getEntryKey(entry);
                                      final isSelected = _selectedEntryKeys.contains(entryKey);

                                      return _ModernHistoryCard(
                                        key: ValueKey(entryKey),
                                        link: link,
                                        entry: entry,
                                        formatTime: _formatTime,
                                        formatDate: _formatDate,
                                        showDate: dayGroup.key == 'This Week' || dayGroup.key == 'Earlier',
                                        isSelectionMode: _isSelectionMode,
                                        isSelected: isSelected,
                                        onTap: () {
                                          if (_isSelectionMode) {
                                            setState(() {
                                              if (isSelected) {
                                                _selectedEntryKeys.remove(entryKey);
                                                if (_selectedEntryKeys.isEmpty) _isSelectionMode = false;
                                              } else {
                                                _selectedEntryKeys.add(entryKey);
                                              }
                                            });
                                          } else {
                                            _openPlayer(context, link!);
                                          }
                                        },
                                        onLongPress: () {
                                          HapticFeedback.mediumImpact();
                                          setState(() {
                                            _isSelectionMode = true;
                                            _selectedEntryKeys.add(entryKey);
                                          });
                                        },
                                        onDelete: () => _deleteEntry(entry),
                                      );
                                    }),
                                    const SizedBox(height: 8),
                                  ],
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
      bottomNavigationBar: _isSelectionMode
          ? _buildSelectionBottomBar(filteredEntries)
          : null,
    );
  }

  PreferredSizeWidget _buildAppBar(int totalCount, int filteredCount) {
    if (_isSelectionMode) {
      return AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          onPressed: () {
            setState(() {
              _isSelectionMode = false;
              _selectedEntryKeys.clear();
            });
          },
        ),
        title: Text(
          "${_selectedEntryKeys.length} Selected",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.select_all_rounded, color: Colors.white),
            tooltip: "Select All",
            onPressed: () {
              setState(() {
                for (final e in _entries) {
                  _selectedEntryKeys.add(_getEntryKey(e));
                }
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_rounded, color: AppColors.danger),
            tooltip: "Delete Selected",
            onPressed: _deleteSelectedEntries,
          ),
          const SizedBox(width: 6),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.8, color: AppColors.glassBorder),
        ),
      );
    }

    return AppBar(
      backgroundColor: AppColors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary, size: 18),
        onPressed: () => Navigator.maybePop(context),
      ),
      title: _isSearchOpen
          ? TextField(
              controller: _searchController,
              autofocus: true,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: "Search in watch history...",
                hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
                border: InputBorder.none,
                isDense: true,
              ),
            )
          : Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.3), width: 0.8),
                  ),
                  child: Center(
                    child: Icon(Icons.history_rounded, color: AppColors.primary, size: 19),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "Watch History",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        _searchQuery.isNotEmpty || _selectedDayFilter != 'All' || _selectedTimeFilter != 'All'
                            ? "$filteredCount of $totalCount videos"
                            : "$totalCount videos tracked",
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
      actions: [
        IconButton(
          icon: Icon(
            _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
            color: _isSearchOpen ? AppColors.primary : AppColors.textSecondary,
            size: 20,
          ),
          onPressed: () {
            setState(() {
              if (_isSearchOpen) {
                _searchController.clear();
                _searchQuery = '';
                _isSearchOpen = false;
              } else {
                _isSearchOpen = true;
              }
            });
          },
        ),
        if (totalCount > 0 && !_isSearchOpen)
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: AppColors.textSecondary, size: 20),
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: AppColors.glassBorder, width: 0.8),
            ),
            onSelected: (val) {
              if (val == 'select') {
                setState(() => _isSelectionMode = true);
              } else if (val == 'clear') {
                _clearHistory();
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'select',
                child: Row(
                  children: [
                    Icon(Icons.checklist_rounded, color: AppColors.textPrimary, size: 18),
                    const SizedBox(width: 10),
                    Text("Select Items", style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
                  ],
                ),
              ),
              const PopupMenuDivider(height: 1),
              PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    const Icon(Icons.delete_sweep_rounded, color: AppColors.danger, size: 18),
                    const SizedBox(width: 10),
                    const Text("Clear All History", style: TextStyle(color: AppColors.danger, fontSize: 13, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ],
          ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Divider(height: 1, thickness: 0.8, color: AppColors.glassBorder),
      ),
    );
  }

  Widget _buildFilterSection(List<WatchEntry> validEntries) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        border: Border(
          bottom: BorderSide(color: AppColors.glassBorder, width: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Day Filter Row (Horizontal Chips)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(
              children: _dayFilters.map((day) {
                final isSelected = _selectedDayFilter == day;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _selectedDayFilter = day),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.glassBorder,
                            width: 0.8,
                          ),
                          boxShadow: isSelected ? AppColors.glowShadow : null,
                        ),
                        child: Text(
                          day,
                          style: TextStyle(
                            color: isSelected ? Colors.white : AppColors.textSecondary,
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // 2. Time Slot Filter Row (Horizontal Pills with Icons)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Row(
              children: _timeFilters.map((tf) {
                final isSelected = _selectedTimeFilter == tf['id'];
                final IconData icon = tf['icon'];
                final Color color = tf['color'];
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() => _selectedTimeFilter = tf['id']),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? color.withValues(alpha: 0.2)
                              : AppColors.background,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected
                                ? color
                                : AppColors.glassBorder,
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon,
                              size: 13,
                              color: isSelected ? color : AppColors.textMuted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              tf['label'],
                              style: TextStyle(
                                color: isSelected ? color : AppColors.textMuted,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDaySectionHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4, left: 2, right: 2),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.calendar_today_rounded,
              size: 11,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title.toUpperCase(),
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.glassBorder, width: 0.8),
            ),
            child: Text(
              "$count",
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Divider(
              color: AppColors.glassBorder,
              thickness: 0.8,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.glassBorder, width: 1),
                boxShadow: AppColors.glassShadow,
              ),
              child: Center(
                child: Icon(Icons.history_toggle_off_rounded, size: 40, color: AppColors.primary),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              "No Watch History Yet",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Videos you play will automatically appear here so you can easily resume watching anytime.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoResultsState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.glassBorder, width: 0.8),
              ),
              child: Icon(Icons.filter_alt_off_rounded, size: 30, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            Text(
              "No Matching Videos",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _searchQuery.isNotEmpty
                  ? "No watch history matches '$_searchQuery'"
                  : "No history found for $_selectedDayFilter • $_selectedTimeFilter",
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                setState(() {
                  _selectedDayFilter = 'All';
                  _selectedTimeFilter = 'All';
                  _searchController.clear();
                  _searchQuery = '';
                });
              },
              icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.white),
              label: const Text("Reset All Filters", style: TextStyle(color: Colors.white, fontSize: 12)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectionBottomBar(List<WatchEntry> filteredEntries) {
    final allSelected = filteredEntries.isNotEmpty &&
        filteredEntries.every((e) => _selectedEntryKeys.contains(_getEntryKey(e)));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.glassBorder, width: 0.8)),
        boxShadow: AppColors.glassShadow,
      ),
      child: SafeArea(
        child: Row(
          children: [
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _isSelectionMode = false;
                  _selectedEntryKeys.clear();
                });
              },
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.glassBorder),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
              child: Text("Cancel", style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: filteredEntries.isEmpty
                  ? null
                  : () {
                      setState(() {
                        if (allSelected) {
                          _selectedEntryKeys.clear();
                        } else {
                          for (final e in filteredEntries) {
                            _selectedEntryKeys.add(_getEntryKey(e));
                          }
                        }
                      });
                    },
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.primary.withValues(alpha: 0.45)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              child: Text(
                allSelected ? "Clear" : "Select All",
                style: TextStyle(color: AppColors.primaryLight, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _selectedEntryKeys.isEmpty ? null : _deleteSelectedEntries,
                icon: const Icon(Icons.delete_sweep_rounded, size: 18, color: Colors.white),
                label: Text("Delete (${_selectedEntryKeys.length})", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Modern, Responsive, Overflow-Free History Card ──────────────────────────
class _ModernHistoryCard extends StatelessWidget {
  final LinkModel link;
  final WatchEntry entry;
  final String Function(DateTime) formatTime;
  final String Function(DateTime) formatDate;
  final bool showDate;
  final bool isSelectionMode;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onDelete;

  const _ModernHistoryCard({
    super.key,
    required this.link,
    required this.entry,
    required this.formatTime,
    required this.formatDate,
    required this.showDate,
    required this.isSelectionMode,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
    required this.onDelete,
  });

  String _formatMs(int ms) {
    final totalSecs = (ms ~/ 1000).clamp(0, 86400);
    final hrs = totalSecs ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;
    if (hrs > 0) {
      return '$hrs:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  String _resolveSourceLabel(LinkModel link, WatchEntry entry) {
    final id = link.id.toLowerCase();
    final url = link.originalUrl.toLowerCase();
    final cat = (entry.category.isNotEmpty ? entry.category : link.category).trim();
    if (id.contains('hotpic') || url.contains('hotpic') || url.contains('kiwi')) return 'HotPic';
    if (id.startsWith('kb_') || url.contains('kamababa')) return 'KamaBaba';
    if (id.startsWith('framextv_') || cat.toLowerCase().contains('framextv')) return 'FrameXTV';
    if (id.startsWith('vega_') || url.contains('vegamovies')) return 'VegaMovies';
    if (url.contains('youtube.com') || url.contains('youtu.be')) return 'YouTube';
    if (url.contains('pornhub')) return 'Pornhub';
    if (url.contains('xhamster')) return 'xHamster';
    if (cat.isNotEmpty && cat.toLowerCase() != 'general') {
      return cat.split('/').first.trim();
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final timeStr = showDate
        ? '${formatDate(entry.watchedAt)}, ${formatTime(entry.watchedAt)}'
        : formatTime(entry.watchedAt);

    final timeSlot = _HistoryScreenState.getTimeSlot(entry.watchedAt);
    final String timeEmoji = timeSlot['emoji'];
    final String timeLabel = timeSlot['label'];
    final Color slotColor = timeSlot['color'];

    final progressPct = entry.watchProgressPercentage;
    final hasProgress = entry.positionMs > 2000;

    return Dismissible(
      key: ValueKey('dismiss_${entry.linkId}_${entry.watchedAt.millisecondsSinceEpoch}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppColors.danger,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.white, size: 24),
            SizedBox(width: 6),
            Text("Delete", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
          ],
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.12)
              : AppColors.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppColors.primary
                : AppColors.glassBorder,
            width: isSelected ? 1.4 : 0.8,
          ),
          boxShadow: isSelected ? AppColors.glowShadow : AppColors.glassShadow,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Selection Checkbox
                  if (isSelectionMode)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.primary : Colors.transparent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected ? AppColors.primary : AppColors.textMuted,
                            width: 1.5,
                          ),
                        ),
                        child: isSelected
                            ? const Icon(Icons.check, size: 14, color: Colors.white)
                            : null,
                      ),
                    ),

                  // ── Thumbnail (True 16:9 Aspect Ratio) ─────────
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 120,
                      height: 68,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          FastNetworkImage(
                            imageUrl: link.thumbnailUrl,
                            fit: BoxFit.cover,
                            memCacheWidth: 320,
                          ),
                          // Subtle Dark Gradient Overlay
                          Container(
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Colors.transparent, Color(0x66000000)],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                          // Center Play Icon Button
                          Center(
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 0.8),
                              ),
                              child: const Center(
                                child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18),
                              ),
                            ),
                          ),
                          // Total Duration Badge (bottom-right)
                          if (entry.totalDurationMs > 0 || (link.duration != null && link.duration!.trim().isNotEmpty && link.duration != '00:00'))
                            Positioned(
                              right: 4,
                              bottom: hasProgress ? 6 : 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.78),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  entry.totalDurationMs > 0
                                      ? _formatMs(entry.totalDurationMs)
                                      : link.duration!.trim(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          // Red Progress Indicator Bar
                          if (hasProgress)
                            Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              child: Container(
                                height: 3.5,
                                color: Colors.black54,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: (progressPct > 0 ? (progressPct / 100.0) : 0.3).clamp(0.05, 1.0),
                                    child: Container(
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [Color(0xFFFF1744), Color(0xFFFF5252)],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(width: 11),

                  // ── Video Info (Flexible & Overflow-Proof) ─────
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Title
                        Text(
                          link.title.trim().isNotEmpty ? link.title : "Watched Video",
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),

                        // Time & Badges Wrap (Never overflows!)
                        Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            // Timestamp
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.access_time_rounded, size: 11, color: AppColors.textMuted),
                                const SizedBox(width: 3),
                                Text(
                                  timeStr,
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),

                            // Source / Plugin Badge
                            if (_resolveSourceLabel(link, entry).isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.3), width: 0.6),
                                ),
                                child: Text(
                                  _resolveSourceLabel(link, entry),
                                  style: TextStyle(
                                    color: AppColors.primaryLight,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),

                            // Time Slot Pill
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: slotColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: slotColor.withValues(alpha: 0.3), width: 0.6),
                              ),
                              child: Text(
                                "$timeEmoji $timeLabel",
                                style: TextStyle(
                                  color: slotColor,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),

                            // Resume / Progress Pill
                            if (hasProgress)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: AppColors.danger.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.danger.withValues(alpha: 0.35), width: 0.6),
                                ),
                                child: Text(
                                  progressPct > 0
                                      ? "Resume ${_formatMs(entry.positionMs)} • ${progressPct.round()}%"
                                      : "Resume ${_formatMs(entry.positionMs)}",
                                  style: const TextStyle(
                                    color: AppColors.danger,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ── Actions Menu (Single Compact Icon Button) ──
                  if (!isSelectionMode)
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert_rounded, color: AppColors.textMuted, size: 19),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      color: AppColors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: AppColors.glassBorder, width: 0.8),
                      ),
                      onSelected: (val) {
                        if (val == 'play') {
                          onTap();
                        } else if (val == 'copy') {
                          final url = link.originalUrl.isNotEmpty ? link.originalUrl : (link.extractedMp4Url ?? '');
                          if (url.isNotEmpty) {
                            Clipboard.setData(ClipboardData(text: url));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text("Link copied to clipboard"),
                                backgroundColor: AppColors.surface,
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                duration: const Duration(seconds: 1),
                              ),
                            );
                          }
                        } else if (val == 'delete') {
                          onDelete();
                        }
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem(
                          value: 'play',
                          child: Row(
                            children: [
                              Icon(Icons.play_circle_fill_rounded, color: AppColors.primary, size: 18),
                              const SizedBox(width: 10),
                              Text("Play Video", style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
                            ],
                          ),
                        ),
                        if (link.originalUrl.isNotEmpty)
                          PopupMenuItem(
                            value: 'copy',
                            child: Row(
                              children: [
                                Icon(Icons.copy_rounded, color: AppColors.textPrimary, size: 18),
                                const SizedBox(width: 10),
                                Text("Copy Link", style: TextStyle(color: AppColors.textPrimary, fontSize: 13)),
                              ],
                            ),
                          ),
                        const PopupMenuDivider(height: 1),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 18),
                              SizedBox(width: 10),
                              Text("Remove", style: TextStyle(color: AppColors.danger, fontSize: 13, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
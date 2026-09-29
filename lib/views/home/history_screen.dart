import 'package:flutter/material.dart';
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

  // Filter States
  String _selectedDayFilter = 'All'; // 'All', 'Today', 'Yesterday', 'This Week', 'Earlier'
  String _selectedTimeFilter = 'All'; // 'All', 'Morning', 'Afternoon', 'Evening', 'Night'

  final List<String> _dayFilters = [
    'All',
    'Today',
    'Yesterday',
    'This Week',
    'Earlier',
  ];

  final List<Map<String, dynamic>> _timeFilters = [
    {'id': 'All', 'label': 'All Times', 'icon': Icons.access_time_rounded, 'color': AppColors.textMuted},
    {'id': 'Morning', 'label': 'Morning 🌅', 'icon': Icons.wb_sunny_rounded, 'color': Colors.amber},
    {'id': 'Afternoon', 'label': 'Afternoon ☀️', 'icon': Icons.wb_sunny_outlined, 'color': Colors.orangeAccent},
    {'id': 'Evening', 'label': 'Evening 🌆', 'icon': Icons.nights_stay_outlined, 'color': Colors.purpleAccent},
    {'id': 'Night', 'label': 'Night 🌙', 'icon': Icons.bedtime_rounded, 'color': Colors.indigoAccent},
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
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

    // Sort by most recent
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          "Clear History?",
          style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
        ),
        content: Text(
          "All watch history will be deleted. This cannot be undone.",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text("Cancel",
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Clear",
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      if (mounted) {
        setState(() => _isLoading = true);
      }
      await linkProvider.clearHistory();
      if (mounted) {
        setState(() {
          _entries = [];
          _isLoading = false;
        });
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
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("Removed from History"),
          backgroundColor: AppColors.surface,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1500),
        ),
      );
    }
  }

  void _openPlayer(BuildContext context, LinkModel link) {
    Navigator.push(
      context,
      VideoPlayerScreen.route(link: link),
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

  /// Filter entries by Day and Time Slot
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

  /// Groups entries by Day, and inside each Day by Time Slot
  Map<String, Map<String, List<WatchEntry>>> _groupEntriesHierarchical(
      List<WatchEntry> entries) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final weekStart = today.subtract(Duration(days: today.weekday - 1));

    final Map<String, Map<String, List<WatchEntry>>> hierarchicalGroups = {};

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

      final slot = getTimeSlot(entry.watchedAt);
      final timeSlotName = "${slot['emoji']} ${slot['label']} (${slot['timeRange']})";

      hierarchicalGroups.putIfAbsent(dayCategory, () => {});
      hierarchicalGroups[dayCategory]!.putIfAbsent(timeSlotName, () => []);
      hierarchicalGroups[dayCategory]![timeSlotName]!.add(entry);
    }

    return hierarchicalGroups;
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
    final groupedData = _groupEntriesHierarchical(filteredEntries);

    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E1621),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(Icons.history_rounded,
                    color: Color(0xFF2AABEE), size: 18),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Watch History",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  "${filteredEntries.length} of ${validEntries.length} videos",
                  style: const TextStyle(
                    color: Color(0xFF2AABEE),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          if (validEntries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: _clearHistory,
                icon: const Icon(Icons.delete_sweep_rounded,
                    color: Color(0xFFEF4444), size: 18),
                label: const Text(
                  "Clear All",
                  style: TextStyle(
                    color: Color(0xFFEF4444),
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.8, color: Color(0xFF232E3C)),
        ),
      ),
      body: _isLoading
          ? ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              itemCount: 5,
              itemBuilder: (context, index) => const SkeletonLinkCard(),
            )
          : validEntries.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: const Color(0xFF17212B),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                        ),
                        child: const Center(
                          child: Icon(Icons.history_rounded,
                              size: 36, color: Color(0xFF2AABEE)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        "No watch history yet",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        "Play a video to see it here",
                        style: TextStyle(
                            color: Color(0xFF8E9BAE), fontSize: 12),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // ── Filter Section (Telegram Pill Format) ──────────────
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: const BoxDecoration(
                        color: Color(0xFF17212B),
                        border: Border(
                          bottom: BorderSide(color: Color(0xFF232E3C), width: 0.8),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. Day Filter Row
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Row(
                              children: _dayFilters.map((day) {
                                final isSelected = _selectedDayFilter == day;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: GestureDetector(
                                    onTap: () => setState(() => _selectedDayFilter = day),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 180),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: isSelected ? const Color(0xFF2AABEE) : const Color(0xFF0E1621),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFF2AABEE) : const Color(0xFF232E3C),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        day,
                                        style: TextStyle(
                                          color: isSelected ? Colors.white : const Color(0xFF8E9BAE),
                                          fontSize: 12,
                                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),

                          const SizedBox(height: 8),

                          // 2. Time Slot Filter Row (Morning, Afternoon, Evening, Night)
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Row(
                              children: _timeFilters.map((tf) {
                                final isSelected = _selectedTimeFilter == tf['id'];
                                final IconData icon = tf['icon'];
                                final Color color = tf['color'];
                                return Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: GestureDetector(
                                    onTap: () => setState(() => _selectedTimeFilter = tf['id']),
                                    child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 180),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: isSelected ? const Color(0xFF2AABEE) : const Color(0xFF0E1621),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: isSelected ? const Color(0xFF2AABEE) : const Color(0xFF232E3C),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            icon,
                                            size: 13,
                                            color: isSelected ? Colors.white : color,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            tf['label'],
                                            style: TextStyle(
                                              color: isSelected ? Colors.white : const Color(0xFF8E9BAE),
                                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── History List ───────────────────────────────────────
                    Expanded(
                      child: filteredEntries.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.filter_alt_off_rounded,
                                      size: 42, color: Color(0xFF8E9BAE)),
                                  const SizedBox(height: 10),
                                  Text(
                                    "No history found for $_selectedDayFilter / $_selectedTimeFilter",
                                    style: const TextStyle(
                                      color: Color(0xFF8E9BAE),
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _selectedDayFilter = 'All';
                                        _selectedTimeFilter = 'All';
                                      });
                                    },
                                    icon: const Icon(Icons.refresh_rounded, size: 16),
                                    label: const Text("Reset Filters"),
                                    style: TextButton.styleFrom(
                                        foregroundColor: const Color(0xFF2AABEE)),
                                  ),
                                ],
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _loadHistory,
                              color: const Color(0xFF2AABEE),
                              backgroundColor: const Color(0xFF17212B),
                              child: ListView(
                                padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                                children: [
                                  for (final dayGroup in groupedData.entries) ...[
                                    // ── Day Group Header (Telegram Style) ──
                                    Padding(
                                      padding: const EdgeInsets.only(
                                          top: 14, bottom: 8),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 24,
                                            height: 24,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Center(
                                              child: Icon(
                                                Icons.calendar_today_rounded,
                                                size: 12,
                                                color: Color(0xFF2AABEE),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            dayGroup.key.toUpperCase(),
                                            style: const TextStyle(
                                              color: Color(0xFF2AABEE),
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.bold,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          const Expanded(
                                            child: Divider(
                                              color: Color(0xFF232E3C),
                                              thickness: 0.8,
                                              height: 1,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    // ── Time Slot Sub-Groups ────────────
                                    for (final timeGroup in dayGroup.value.entries) ...[
                                      Padding(
                                        padding: const EdgeInsets.only(
                                            left: 6, top: 6, bottom: 6),
                                        child: Row(
                                          children: [
                                            Text(
                                              timeGroup.key,
                                              style: const TextStyle(
                                                color: Color(0xFF8E9BAE),
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 6, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF2AABEE).withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                "${timeGroup.value.length}",
                                                style: const TextStyle(
                                                  color: Color(0xFF2AABEE),
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      // ── History Entries ────────────────
                                      for (final entry in timeGroup.value)
                                        Builder(builder: (context) {
                                          LinkModel? link = linkMap[entry.linkId] ?? (entry.originalUrl.isNotEmpty ? urlMap[entry.originalUrl] : null);
                                          if (link == null && (entry.title.isNotEmpty || entry.originalUrl.isNotEmpty)) {
                                            link = entry.toLinkModel();
                                          }
                                          if (link == null) {
                                            return const SizedBox.shrink();
                                          }
                                          return _HistoryCard(
                                            link: link,
                                            entry: entry,
                                            formatTime: _formatTime,
                                            formatDate: _formatDate,
                                            showDate: dayGroup.key == 'This Week' ||
                                                dayGroup.key == 'Earlier',
                                            onTap: () => _openPlayer(context, link!),
                                            onDelete: () => _deleteEntry(entry),
                                          );
                                        }),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
    );
  }
}

// ── History Card (Telegram Card Style) ────────────────────────────────────────
class _HistoryCard extends StatelessWidget {
  final LinkModel link;
  final WatchEntry entry;
  final String Function(DateTime) formatTime;
  final String Function(DateTime) formatDate;
  final bool showDate;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _HistoryCard({
    required this.link,
    required this.entry,
    required this.formatTime,
    required this.formatDate,
    required this.showDate,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final timeStr = showDate
        ? '${formatDate(entry.watchedAt)}, ${formatTime(entry.watchedAt)}'
        : formatTime(entry.watchedAt);

    final timeSlot = _HistoryScreenState.getTimeSlot(entry.watchedAt);
    final String timeEmoji = timeSlot['emoji'];
    final String timeLabel = timeSlot['label'];
    final Color slotColor = timeSlot['color'];

    return RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF17212B),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              // Thumbnail
              ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
                child: SizedBox(
                  width: 104,
                  height: 76,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      FastNetworkImage(
                        imageUrl: link.thumbnailUrl,
                        fit: BoxFit.cover,
                        memCacheWidth: 300,
                      ),
                      // Play overlay badge
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 16),
                        ),
                      ),
                      // Red Progress Line Overlay
                      if (entry.positionMs > 2000)
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            height: 3.5,
                            color: Colors.black45,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: (entry.watchProgressPercentage > 0 ? (entry.watchProgressPercentage / 100.0) : 0.35).clamp(0.04, 1.0),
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

              // Info
              Expanded(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        link.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.access_time_rounded,
                              size: 11,
                              color: Color(0xFF8E9BAE)),
                          const SizedBox(width: 4),
                          Text(
                            timeStr,
                            style: const TextStyle(
                              color: Color(0xFF8E9BAE),
                              fontSize: 10.5,
                            ),
                          ),
                          const SizedBox(width: 6),
                          // Time Slot Pill
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0E1621),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: const Color(0xFF232E3C),
                                  width: 0.8),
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
                          if (entry.positionMs > 2000) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4), width: 0.8),
                              ),
                              child: Text(
                                entry.totalDurationMs > 0
                                    ? "${entry.watchProgressPercentage.round()}%"
                                    : "▶ ${(entry.positionMs ~/ 60000)}:${((entry.positionMs ~/ 1000) % 60).toString().padLeft(2, '0')}",
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Delete Button & Arrow
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Color(0xFF8E9BAE), size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: onDelete,
                    tooltip: "Remove from History",
                  ),
                  const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(Icons.chevron_right_rounded,
                        color: Color(0xFF8E9BAE), size: 20),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
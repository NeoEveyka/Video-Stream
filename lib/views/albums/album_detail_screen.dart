import 'dart:math';


import 'package:flutter/material.dart';

import 'package:flutter/rendering.dart';

import 'package:flutter/services.dart';

import 'package:provider/provider.dart';

import 'package:cached_network_image/cached_network_image.dart';

import '../../models/album_model.dart';

import '../../models/link_model.dart';

import '../../models/coupon_model.dart';

import '../../providers/album_provider.dart';

import '../../providers/auth_provider.dart';

import '../../providers/link_provider.dart';

import '../../providers/wallet_provider.dart';

import '../../providers/coupon_provider.dart';

import '../../services/razorpay_service.dart';

import '../../services/url_extractor_service.dart';

import '../../services/cloudflare_db_service.dart';

import '../../services/playback_settings_service.dart';

import '../../utils/constants.dart';

import '../../utils/content_filter_util.dart';

import '../../services/duplicate_detector_service.dart';

import '../../widgets/duplicate_video_dialog.dart';

import '../../widgets/link_card.dart';

import '../../widgets/custom_button.dart';

import '../../widgets/custom_text_field.dart';

import '../../widgets/in_app_notification.dart';

import '../../widgets/bulk_extract_dialog.dart';

import '../../widgets/create_album_dialog.dart';

import '../../widgets/delete_album_dialog.dart';

import '../../widgets/edit_link_dialog.dart';

import '../../widgets/skeleton_loader.dart';

import '../../widgets/fast_network_image.dart';

import '../../widgets/album_card.dart';

import '../../widgets/reorder_album_items_sheet.dart';

import '../profile/public_profile_screen.dart';

import '../player/image_viewer_screen.dart';



class AlbumDetailScreen extends StatefulWidget {

  final AlbumModel album;



  const AlbumDetailScreen({super.key, required this.album});



  @override

  State<AlbumDetailScreen> createState() => _AlbumDetailScreenState();

}



class _AlbumDetailScreenState extends State<AlbumDetailScreen> {

  late AlbumModel _currentAlbum;

  late Future<List<LinkModel>> _fetchLinksFuture;

  late Future<List<AlbumModel>> _subAlbumsFuture;

  final ScrollController _scrollController = ScrollController();

  final TextEditingController _albumSearchController = TextEditingController();

  String _albumSearchQuery = '';

  int _selectedCategoryFilter = 0; // 0 = All, 1 = Sub Albums, 2 = Videos, 3 = Images

  String _currentSortMode = 'random';

  int _randomSeed = DateTime.now().millisecondsSinceEpoch;

  final Set<String> _deletedLinkIdsLocally = {};



  // Progressive On-Demand Lazy Loading Limits (Instant Open + Load on Demand)

  int _visibleVideoCount = 10;

  int _visibleImageCount = 12;

  int _visibleSubAlbumCount = 10;

  final bool _isLoadingMore = false;



  int _parseDurationSeconds(String? dur) {

    if (dur == null || dur.trim().isEmpty) return 0;

    final parts = dur.trim().split(':').map((p) => int.tryParse(p) ?? 0).toList();

    if (parts.length == 3) {

      return parts[0] * 3600 + parts[1] * 60 + parts[2];

    } else if (parts.length == 2) {

      return parts[0] * 60 + parts[1];

    } else if (parts.length == 1) {

      return parts[0];

    }

    return 0;

  }



  void _showSortFilterBottomSheet() {

    final sortOptions = [

      {

        'id': 'random',

        'title': 'Random / Shuffle (Default)',

        'subtitle': 'Randomized mix of videos and images',

        'icon': Icons.shuffle_rounded,

        'color': Colors.deepOrangeAccent,

      },

      {

        'id': 'default',

        'title': 'Owner Sequence',

        'subtitle': 'Original order set by album creator',

        'icon': Icons.push_pin_rounded,

        'color': AppColors.primaryLight,

      },

      {

        'id': 'date_desc',

        'title': 'Date (Newest First)',

        'subtitle': 'Recently uploaded items at top',

        'icon': Icons.calendar_month_rounded,

        'color': Colors.cyanAccent,

      },

      {

        'id': 'date_asc',

        'title': 'Date (Oldest First)',

        'subtitle': 'First uploaded items at top',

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

        'id': 'duration_desc',

        'title': 'Duration (Longest First)',

        'subtitle': 'Longest videos at top',

        'icon': Icons.timer_rounded,

        'color': Colors.purpleAccent,

      },

      {

        'id': 'duration_asc',

        'title': 'Duration (Shortest First)',

        'subtitle': 'Shortest videos at top',

        'icon': Icons.shutter_speed_rounded,

        'color': Colors.pinkAccent,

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

                        color: AppColors.primary.withValues(alpha: 0.2),

                        shape: BoxShape.circle,

                      ),

                      child: Icon(Icons.tune_rounded, color: AppColors.primaryLight, size: 20),

                    ),

                    const SizedBox(width: 12),

                    Expanded(

                      child: Column(

                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [

                          Text(

                            "Sort & Filter Album Items",

                            style: TextStyle(

                              fontSize: 17,

                              fontWeight: FontWeight.bold,

                              color: AppColors.textPrimary,

                            ),

                          ),

                          Text(

                            "Default is owner defined sequence",

                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),

                          ),

                        ],

                      ),

                    ),

                  ],

                ),

                const SizedBox(height: 16),

                Flexible(

                  child: ListView.separated(

                    shrinkWrap: true,

                    itemCount: sortOptions.length,

                    separatorBuilder: (_, _) => const SizedBox(height: 8),

                    itemBuilder: (ctx, idx) {

                      final opt = sortOptions[idx];

                      final String id = opt['id'] as String;

                      final String title = opt['title'] as String;

                      final String subtitle = opt['subtitle'] as String;

                      final IconData icon = opt['icon'] as IconData;

                      final Color color = opt['color'] as Color;

                      final bool isSelected = _currentSortMode == id;



                      return GestureDetector(

                        onTap: () {

                          setState(() {

                            _currentSortMode = id;

                            if (id == 'random') {

                              _randomSeed = DateTime.now().millisecondsSinceEpoch;

                            }

                          });

                          Navigator.pop(ctx);

                        },

                        child: Container(

                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),

                          decoration: BoxDecoration(

                            color: isSelected

                                ? AppColors.primary.withValues(alpha: 0.2)

                                : const Color(0xFF161922),

                            borderRadius: BorderRadius.circular(14),

                            border: Border.all(

                              color: isSelected

                                  ? AppColors.primaryLight

                                  : AppColors.glassBorder,

                              width: isSelected ? 1.2 : 0.8,

                            ),

                          ),

                          child: Row(

                            children: [

                              Icon(icon, color: isSelected ? AppColors.primaryLight : color, size: 20),

                              const SizedBox(width: 12),

                              Expanded(

                                child: Column(

                                  crossAxisAlignment: CrossAxisAlignment.start,

                                  children: [

                                    Text(

                                      title,

                                      style: TextStyle(

                                        color: isSelected ? AppColors.primaryLight : AppColors.textPrimary,

                                        fontSize: 14,

                                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,

                                      ),

                                    ),

                                    const SizedBox(height: 2),

                                    Text(

                                      subtitle,

                                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),

                                    ),

                                  ],

                                ),

                              ),

                              if (isSelected)

                                Icon(Icons.check_circle_rounded, color: AppColors.primaryLight, size: 20),

                            ],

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



  Widget _buildFilterPillsBar(int subAlbumsCount, int videosCount, int imagesCount) {

    final filters = [

      {'id': 0, 'label': 'All', 'count': subAlbumsCount + videosCount + imagesCount, 'icon': Icons.apps_rounded},

      {'id': 1, 'label': 'Sub Albums', 'count': subAlbumsCount, 'icon': Icons.folder_copy_rounded},

      {'id': 2, 'label': 'Videos', 'count': videosCount, 'icon': Icons.movie_creation_rounded},

      {'id': 3, 'label': 'Images', 'count': imagesCount, 'icon': Icons.photo_library_rounded},

    ];



    return Column(

      mainAxisSize: MainAxisSize.min,

      children: [

        // ── IN-ALBUM GLASSMORPHIC SEARCH BAR & SORT FILTER BUTTON ──────────────────

        Padding(

          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),

          child: Row(

            children: [

              Expanded(

                child: Container(

                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),

                  decoration: BoxDecoration(

                    color: const Color(0xFF161922),

                    borderRadius: BorderRadius.circular(16),

                    border: Border.all(

                      color: _albumSearchQuery.isNotEmpty

                          ? AppColors.primaryLight

                          : AppColors.glassBorder,

                      width: _albumSearchQuery.isNotEmpty ? 1.2 : 0.8,

                    ),

                    boxShadow: [

                      BoxShadow(

                        color: _albumSearchQuery.isNotEmpty

                            ? AppColors.primary.withValues(alpha: 0.25)

                            : Colors.black.withValues(alpha: 0.2),

                        blurRadius: 10,

                        offset: const Offset(0, 3),

                      ),

                    ],

                  ),

                  child: Row(

                    children: [

                      Icon(

                        Icons.search_rounded,

                        color: _albumSearchQuery.isNotEmpty ? AppColors.primaryLight : AppColors.textMuted,

                        size: 20,

                      ),

                      const SizedBox(width: 10),

                      Expanded(

                        child: TextField(

                          controller: _albumSearchController,

                          onChanged: (val) {

                            setState(() {

                              _albumSearchQuery = val;

                            });

                          },

                          style: const TextStyle(color: Colors.white, fontSize: 13.5),

                          decoration: InputDecoration(

                            hintText: "Search items inside this album...",

                            hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),

                            border: InputBorder.none,

                            isDense: true,

                            contentPadding: EdgeInsets.symmetric(vertical: 10),

                          ),

                        ),

                      ),

                      if (_albumSearchQuery.isNotEmpty)

                        GestureDetector(

                          onTap: () {

                            _albumSearchController.clear();

                            setState(() {

                              _albumSearchQuery = '';

                            });

                          },

                          child: Container(

                            padding: const EdgeInsets.all(4),

                            decoration: BoxDecoration(

                              color: Colors.white.withValues(alpha: 0.15),

                              shape: BoxShape.circle,

                            ),

                            child: const Icon(Icons.close_rounded, color: Colors.white, size: 14),

                          ),

                        ),

                    ],

                  ),

                ),

              ),



              const SizedBox(width: 8),



              // 🚀 Glassmorphic Sort / Filter Button

              GestureDetector(

                onTap: _showSortFilterBottomSheet,

                child: Container(

                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),

                  decoration: BoxDecoration(

                    color: _currentSortMode != 'random'

                        ? AppColors.primary.withValues(alpha: 0.25)

                        : const Color(0xFF161922),

                    borderRadius: BorderRadius.circular(16),

                    border: Border.all(

                      color: _currentSortMode != 'random'

                          ? AppColors.primaryLight

                          : AppColors.glassBorder,

                      width: _currentSortMode != 'random' ? 1.2 : 0.8,

                    ),

                    boxShadow: [

                      BoxShadow(

                        color: _currentSortMode != 'random'

                            ? AppColors.primary.withValues(alpha: 0.3)

                            : Colors.black.withValues(alpha: 0.2),

                        blurRadius: 10,

                        offset: const Offset(0, 3),

                      ),

                    ],

                  ),

                  child: Row(

                    mainAxisSize: MainAxisSize.min,

                    children: [

                      Icon(

                        Icons.swap_vert_rounded,

                        color: _currentSortMode != 'random' ? AppColors.primaryLight : AppColors.textMuted,

                        size: 20,

                      ),

                      if (_currentSortMode != 'random') ...[

                        const SizedBox(width: 4),

                        Container(

                          width: 6,

                          height: 6,

                          decoration: BoxDecoration(

                            color: AppColors.primaryLight,

                            shape: BoxShape.circle,

                          ),

                        ),

                      ],

                    ],

                  ),

                ),

              ),

            ],

          ),

        ),



        // ── CATEGORY FILTER PILLS ──────────────────────────────

        Container(

          height: 42,

          margin: const EdgeInsets.fromLTRB(16, 2, 16, 10),

          child: ListView.separated(

            scrollDirection: Axis.horizontal,

            itemCount: filters.length,

            separatorBuilder: (_, _) => const SizedBox(width: 8),

            itemBuilder: (context, index) {

              final f = filters[index];

              final int id = f['id'] as int;

              final String label = f['label'] as String;

              final int count = f['count'] as int;

              final IconData icon = f['icon'] as IconData;

              final bool isSelected = _selectedCategoryFilter == id;



              return GestureDetector(

                onTap: () {

                  setState(() {

                    _selectedCategoryFilter = id;

                  });

                },

                child: AnimatedContainer(

                  duration: const Duration(milliseconds: 200),

                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),

                  decoration: BoxDecoration(

                    color: isSelected ? AppColors.primary : AppColors.cardBg,

                    borderRadius: BorderRadius.circular(20),

                    border: Border.all(

                      color: isSelected

                          ? AppColors.primaryLight

                          : AppColors.glassBorder,

                      width: isSelected ? 1.2 : 0.8,

                    ),

                    boxShadow: isSelected

                        ? [

                            BoxShadow(

                              color: AppColors.primary.withValues(alpha: 0.4),

                              blurRadius: 8,

                              offset: const Offset(0, 2),

                            ),

                          ]

                        : [],

                  ),

                  child: Row(

                    mainAxisSize: MainAxisSize.min,

                    children: [

                      Icon(

                        icon,

                        size: 15,

                        color: isSelected ? Colors.white : AppColors.primaryLight,

                      ),

                      const SizedBox(width: 6),

                      Text(

                        label,

                        style: TextStyle(

                          color: isSelected ? Colors.white : AppColors.textPrimary,

                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,

                          fontSize: 12.5,

                        ),

                      ),

                      if (count > 0) ...[

                        const SizedBox(width: 6),

                        Container(

                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),

                          decoration: BoxDecoration(

                            color: isSelected

                                ? Colors.white.withValues(alpha: 0.25)

                                : AppColors.primary.withValues(alpha: 0.2),

                            borderRadius: BorderRadius.circular(10),

                          ),

                          child: Text(

                            "$count",

                            style: TextStyle(

                              color: isSelected ? Colors.white : AppColors.primaryLight,

                              fontWeight: FontWeight.bold,

                              fontSize: 10.5,

                            ),

                          ),

                        ),

                      ],

                    ],

                  ),

                ),

              );

            },

          ),

        ),

      ],

    );

  }



  @override

  void initState() {

    super.initState();

    _currentAlbum = widget.album;

    _scrollController.addListener(_onScrollAutoLoadMore);



    final albumProvider = context.read<AlbumProvider>();

    final linkProvider = context.read<LinkProvider>();



    final cachedLinks = albumProvider.getCachedLinks(_currentAlbum.id);

    final seenMemIds = <String>{};
    final inMemoryLinks = <LinkModel>[];
    final targetTitleLower = _currentAlbum.title.trim().toLowerCase();
    for (final l in [
      ...linkProvider.allRawLinks,
      ...linkProvider.savedLinks,
      ...linkProvider.uploadedLinks,
      ...linkProvider.publicLinks,
      ...?cachedLinks,
    ]) {
      final matchesAlbum =
          l.albumId == _currentAlbum.id ||
          _currentAlbum.linkIds.contains(l.id) ||
          (targetTitleLower.isNotEmpty &&
              l.albumName != null &&
              l.albumName!.trim().toLowerCase() == targetTitleLower);
      if (matchesAlbum && seenMemIds.add(l.id)) {
        inMemoryLinks.add(l);
      }
    }



    final inMemorySubAlbums = albumProvider.accessibleAlbums

        .where((a) => a.parentAlbumId == _currentAlbum.id || _currentAlbum.subAlbumIds.contains(a.id))

        .toList();



    // 0ms instant display from in-memory cache

    _fetchLinksFuture = inMemoryLinks.isNotEmpty

        ? Future.value(inMemoryLinks)

        : CloudflareDbService.instance.getLinksForAlbum(_currentAlbum);

    _subAlbumsFuture = inMemorySubAlbums.isNotEmpty

        ? Future.value(inMemorySubAlbums)

        : CloudflareDbService.instance.fetchSubAlbumsForParent(_currentAlbum);



    // Silently fetch and update fresh data in the background (merging with in-memory links)

    CloudflareDbService.instance.getLinksForAlbum(_currentAlbum).then((links) {

      if (mounted && (links.isNotEmpty || inMemoryLinks.isNotEmpty)) {
        final mergedMap = <String, LinkModel>{
          for (final l in inMemoryLinks) l.id: l,
          for (final l in links) l.id: l,
        };
        final mergedList = mergedMap.values.toList();
        albumProvider.cacheAlbumLinks(_currentAlbum.id, mergedList);

        setState(() {

          _fetchLinksFuture = Future.value(mergedList);

        });

      }

      return links;

    });



    CloudflareDbService.instance.fetchSubAlbumsForParent(_currentAlbum).then((subs) {

      if (mounted && subs.isNotEmpty) {

        setState(() {

          _subAlbumsFuture = Future.value(subs);

        });

      }

      return subs;

    });

  }



  void _onScrollAutoLoadMore() {

    if (!_scrollController.hasClients) return;

    final maxScroll = _scrollController.position.maxScrollExtent;

    final currentScroll = _scrollController.position.pixels;

    if (currentScroll >= maxScroll - 350) {

      _loadMoreItems();

    }

  }



  void _loadMoreItems() {

    if (_isLoadingMore) return;

    setState(() {

      _visibleVideoCount += 10;

      _visibleImageCount += 12;

      _visibleSubAlbumCount += 8;

    });

  }



  @override

  void dispose() {

    _scrollController.removeListener(_onScrollAutoLoadMore);

    _scrollController.dispose();

    _albumSearchController.dispose();

    super.dispose();

  }



  void _refreshAlbumData() {

    if (!mounted) return;

    final updated = context.read<AlbumProvider>().getAlbumById(_currentAlbum.id);

    setState(() {

      if (updated != null) _currentAlbum = updated;

      _subAlbumsFuture = CloudflareDbService.instance.fetchSubAlbumsForParent(_currentAlbum);

      _fetchLinksFuture = CloudflareDbService.instance.getLinksForAlbum(_currentAlbum).then((links) {

        if (mounted && links.isNotEmpty) {

          context.read<AlbumProvider>().cacheAlbumLinks(_currentAlbum.id, links);

        }

        return links;

      });

    });

  }



  void _showEditDialog() async {

    final updated = await showCreateAlbumDialog(context, albumToEdit: _currentAlbum);

    if (updated != null && mounted) {

      setState(() => _currentAlbum = updated);

    }

  }



  void _showConvertOnSaleDialog() {

    Map<String, double> existingTiers = Map<String, double>.from(_currentAlbum.tierPrices);

    if (existingTiers.isEmpty && _currentAlbum.price > 0) {

      final key = _currentAlbum.saleType == 'subscription' ? _currentAlbum.subscriptionDuration : 'lifetime';

      existingTiers[key] = _currentAlbum.price;

    }



    final lifetimeCtrl = TextEditingController(text: (existingTiers['lifetime'] ?? 499.0).toInt().toString());

    final oneDayCtrl = TextEditingController(text: (existingTiers['1_day'] ?? 29.0).toInt().toString());

    final sevenDayCtrl = TextEditingController(text: (existingTiers['7_days'] ?? 99.0).toInt().toString());

    final oneMonthCtrl = TextEditingController(text: (existingTiers['1_month'] ?? 199.0).toInt().toString());

    final oneYearCtrl = TextEditingController(text: (existingTiers['1_year'] ?? 599.0).toInt().toString());



    bool lifetimeEnabled = existingTiers.containsKey('lifetime') || existingTiers.isEmpty;

    bool oneDayEnabled = existingTiers.containsKey('1_day');

    bool sevenDayEnabled = existingTiers.containsKey('7_days');

    bool oneMonthEnabled = existingTiers.containsKey('1_month');

    bool oneYearEnabled = existingTiers.containsKey('1_year');



    bool isPaid = _currentAlbum.isPaid;

    bool isSaving = false;



    showModalBottomSheet(

      context: context,

      isScrollControlled: true,

      backgroundColor: AppColors.surface,

      shape: const RoundedRectangleBorder(

        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),

      ),

      builder: (ctx) {

        return StatefulBuilder(

          builder: (modalCtx, setModalState) {

            return Padding(

              padding: EdgeInsets.only(

                bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,

                top: 16,

                left: 20,

                right: 20,

              ),

              child: SingleChildScrollView(

                child: Column(

                  mainAxisSize: MainAxisSize.min,

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [

                    Center(

                      child: Container(

                        width: 36,

                        height: 4,

                        margin: const EdgeInsets.only(bottom: 12),

                        decoration: BoxDecoration(

                          color: AppColors.glassBorder,

                          borderRadius: BorderRadius.circular(2),

                        ),

                      ),

                    ),

                    Row(

                      children: [

                        Container(

                          padding: const EdgeInsets.all(10),

                          decoration: BoxDecoration(

                            color: Colors.amber.withValues(alpha: 0.2),

                            shape: BoxShape.circle,

                          ),

                          child: const Icon(Icons.monetization_on_rounded, color: Colors.amber, size: 24),

                        ),

                        const SizedBox(width: 12),

                        Expanded(

                          child: Column(

                            crossAxisAlignment: CrossAxisAlignment.start,

                            children: [

                              Text(

                                isPaid ? "Edit Album Pricing Plans" : "Publish Album for Sale",

                                style: TextStyle(

                                  color: AppColors.textPrimary,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 17,

                                ),

                              ),

                              const SizedBox(height: 2),

                              Text(

                                "Monetize this album. Users can purchase lifetime or subscription access.",

                                style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),

                              ),

                            ],

                          ),

                        ),

                      ],

                    ),

                    const SizedBox(height: 18),

                    Container(

                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),

                      decoration: BoxDecoration(

                        color: AppColors.background,

                        borderRadius: BorderRadius.circular(14),

                        border: Border.all(color: isPaid ? Colors.amber.withValues(alpha: 0.5) : AppColors.glassBorder),

                      ),

                      child: SwitchListTile(

                        value: isPaid,

                        activeThumbColor: Colors.amber,

                        title: Text(

                          "Put Album On Sale (Paid Album)",

                          style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 13.5),

                        ),

                        subtitle: Text(

                          isPaid ? "Album is published for sale" : "Album is currently free/unpaid",

                          style: TextStyle(color: isPaid ? Colors.amber : AppColors.textMuted, fontSize: 11),

                        ),

                        onChanged: (val) {

                          setModalState(() => isPaid = val);

                        },

                      ),

                    ),

                    if (isPaid) ...[

                      _buildMultiTierPricingSection(

                        context: context,

                        setModalState: setModalState,

                        lifetimeCtrl: lifetimeCtrl,

                        oneDayCtrl: oneDayCtrl,

                        sevenDayCtrl: sevenDayCtrl,

                        oneMonthCtrl: oneMonthCtrl,

                        oneYearCtrl: oneYearCtrl,

                        lifetimeEnabled: lifetimeEnabled,

                        oneDayEnabled: oneDayEnabled,

                        sevenDayEnabled: sevenDayEnabled,

                        oneMonthEnabled: oneMonthEnabled,

                        oneYearEnabled: oneYearEnabled,

                        onToggleTier: (key, val) {

                          setModalState(() {

                            if (key == 'lifetime') lifetimeEnabled = val;

                            if (key == '1_day') oneDayEnabled = val;

                            if (key == '7_days') sevenDayEnabled = val;

                            if (key == '1_month') oneMonthEnabled = val;

                            if (key == '1_year') oneYearEnabled = val;

                          });

                        },

                      ),

                    ],

                    const SizedBox(height: 20),

                    SizedBox(

                      width: double.infinity,

                      child: ElevatedButton.icon(

                        icon: isSaving

                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))

                            : const Icon(Icons.check_circle_rounded, color: Colors.black),

                        label: Text(

                          isSaving ? "Saving..." : (isPaid ? "Save Pricing Plans" : "Save as Free Album"),

                          style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14),

                        ),

                        style: ElevatedButton.styleFrom(

                          backgroundColor: isPaid ? Colors.amber : AppColors.primaryLight,

                          padding: const EdgeInsets.symmetric(vertical: 14),

                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),

                        ),

                        onPressed: isSaving

                            ? null

                            : () async {

                                setModalState(() => isSaving = true);

                                final Map<String, double> updatedTiers = {};

                                if (isPaid) {

                                  if (lifetimeEnabled) {

                                    final v = double.tryParse(lifetimeCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['lifetime'] = v;

                                  }

                                  if (oneDayEnabled) {

                                    final v = double.tryParse(oneDayCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['1_day'] = v;

                                  }

                                  if (sevenDayEnabled) {

                                    final v = double.tryParse(sevenDayCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['7_days'] = v;

                                  }

                                  if (oneMonthEnabled) {

                                    final v = double.tryParse(oneMonthCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['1_month'] = v;

                                  }

                                  if (oneYearEnabled) {

                                    final v = double.tryParse(oneYearCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['1_year'] = v;

                                  }

                                }

                                final double lowestPrice = updatedTiers.isEmpty ? 0.0 : updatedTiers.values.reduce((a, b) => a < b ? a : b);

                                final updated = _currentAlbum.copyWith(

                                  isPublic: true,

                                  isPaid: isPaid,

                                  price: isPaid ? lowestPrice : 0.0,

                                  saleType: updatedTiers.length == 1 && updatedTiers.containsKey('lifetime') ? 'lifetime' : 'multi',

                                  subscriptionDuration: '1_month',

                                  tierPrices: updatedTiers,

                                );

                                await context.read<AlbumProvider>().updateAlbum(updated);

                                if (modalCtx.mounted) {

                                  Navigator.pop(modalCtx);

                                }

                                if (mounted) {

                                  setState(() => _currentAlbum = updated);

                                  ScaffoldMessenger.of(context).showSnackBar(

                                    SnackBar(

                                      content: Text(

                                        isPaid

                                            ? "✅ Album pricing plans updated successfully!"

                                            : "✅ Album updated as Free Public Album.",

                                      ),

                                    ),

                                  );

                                }

                              },

                      ),

                    ),

                  ],

                ),

              ),

            );

          },

        );

      },

    );

  }



  Widget _buildMultiTierPricingSection({

    required BuildContext context,

    required Function setModalState,

    required TextEditingController lifetimeCtrl,

    required TextEditingController oneDayCtrl,

    required TextEditingController sevenDayCtrl,

    required TextEditingController oneMonthCtrl,

    required TextEditingController oneYearCtrl,

    required bool lifetimeEnabled,

    required bool oneDayEnabled,

    required bool sevenDayEnabled,

    required bool oneMonthEnabled,

    required bool oneYearEnabled,

    required Function(String, bool) onToggleTier,

  }) {

    return Column(

      crossAxisAlignment: CrossAxisAlignment.start,

      children: [

        const SizedBox(height: 16),

        const Text("PRICING TIERS", style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 10, letterSpacing: 0.8)),

        const SizedBox(height: 8),

        _buildEditTierRow(context, setModalState, "Lifetime Access", lifetimeCtrl, lifetimeEnabled, (v) => onToggleTier('lifetime', v)),

        _buildEditTierRow(context, setModalState, "1 Day Access", oneDayCtrl, oneDayEnabled, (v) => onToggleTier('1_day', v)),

        _buildEditTierRow(context, setModalState, "7 Days Access", sevenDayCtrl, sevenDayEnabled, (v) => onToggleTier('7_days', v)),

        _buildEditTierRow(context, setModalState, "1 Month Access", oneMonthCtrl, oneMonthEnabled, (v) => onToggleTier('1_month', v)),

        _buildEditTierRow(context, setModalState, "1 Year Access", oneYearCtrl, oneYearEnabled, (v) => onToggleTier('1_year', v)),

      ],

    );

  }



  Widget _buildEditTierRow(BuildContext context, Function setModalState, String label, TextEditingController ctrl, bool enabled, Function(bool) onToggle) {

    return Container(

      margin: const EdgeInsets.only(bottom: 8),

      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12), border: Border.all(color: enabled ? Colors.amber.withValues(alpha: 0.5) : AppColors.glassBorder)),

      child: Row(

        children: [

          Checkbox(value: enabled, activeColor: Colors.amber, onChanged: (v) => onToggle(v ?? false)),

          Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),

          SizedBox(

            width: 80,

            child: TextField(

              controller: ctrl,

              enabled: enabled,

              keyboardType: TextInputType.number,

              decoration: const InputDecoration(prefixText: "₹ ", border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 8)),

              style: const TextStyle(fontSize: 13),

            ),

          ),

        ],

      ),

    );

  }



  void _confirmDeleteLink(BuildContext context, LinkModel link) {

    showDialog(

      context: context,

      builder: (ctx) => AlertDialog(

        backgroundColor: AppColors.surface,

        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),

        title: const Row(

          children: [

            Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 22),

            SizedBox(width: 8),

            Text("Delete Link", style: TextStyle(color: Colors.white)),

          ],

        ),

        content: Text(

          "Are you sure you want to delete '${link.title}'?",

          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),

        ),

        actions: [

          TextButton(

            onPressed: () => Navigator.pop(ctx),

            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),

          ),

          ElevatedButton(

            style: ElevatedButton.styleFrom(

              backgroundColor: AppColors.danger,

              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),

            ),

            onPressed: () {

              Navigator.pop(ctx);



              final linkId = link.id;

              final linkTitle = link.title;



              setState(() {

                _deletedLinkIdsLocally.add(linkId);

                _currentAlbum = _currentAlbum.copyWith(

                  linkIds: _currentAlbum.linkIds.where((id) => id != linkId).toList(),

                );

              });



              context.read<LinkProvider>().deleteLink(linkId);

              context.read<AlbumProvider>().removeCachedLinkFromAlbums(linkId);



              ScaffoldMessenger.of(context).showSnackBar(

                SnackBar(

                  content: Text("'$linkTitle' deleted."),

                  backgroundColor: AppColors.textMuted,

                  duration: const Duration(seconds: 2),

                  behavior: SnackBarBehavior.floating,

                ),

              );

            },

            child: const Text("Delete", style: TextStyle(color: Colors.white)),

          ),

        ],

      ),

    );

  }



  void _showPurchaseBottomSheet(BuildContext context, AlbumModel album) {

    AlbumModel targetAlbum = album;

    if ((!targetAlbum.isPaid || targetAlbum.getAvailableTiers().isEmpty) &&

        targetAlbum.parentAlbumId != null &&

        targetAlbum.parentAlbumId!.trim().isNotEmpty) {

      final parent = context.read<AlbumProvider>().getAlbumById(targetAlbum.parentAlbumId!);

      if (parent != null) {

        targetAlbum = parent;

      }

    }



    bool isProcessing = false;

    final couponController = TextEditingController();

    CouponModel? appliedCoupon;

    String? couponMsg;



    final availableTiers = targetAlbum.getAvailableTiers();

    String selectedPlanKey = availableTiers.isNotEmpty ? availableTiers.keys.first : 'lifetime';

    double basePrice = availableTiers[selectedPlanKey] ?? targetAlbum.price;

    double currentPrice = basePrice;



    // Payment method choice: 'wallet' or 'razorpay'

    String selectedPaymentMethod = 'wallet';



    showModalBottomSheet(

      context: context,

      isScrollControlled: true,

      backgroundColor: AppColors.surface,

      shape: const RoundedRectangleBorder(

        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),

      ),

      builder: (ctx) {

        return StatefulBuilder(

          builder: (context, setModalState) {

            final walletProvider = context.watch<WalletProvider>();

            final couponProvider = context.watch<CouponProvider>();

            final albumProvider = context.watch<AlbumProvider>();

            final linkProvider = context.watch<LinkProvider>();



            final subAlbumsList = albumProvider.getSubAlbums(targetAlbum.id);

            final subCount = subAlbumsList.length;



            final Set<String> visitedAlbumIds = {targetAlbum.id};

            final List<AlbumModel> targetAlbums = [targetAlbum];

            int idx = 0;

            while (idx < targetAlbums.length) {

              final curr = targetAlbums[idx];

              final subs = albumProvider.getSubAlbums(curr.id);

              for (final s in subs) {

                if (!visitedAlbumIds.contains(s.id)) {

                  visitedAlbumIds.add(s.id);

                  targetAlbums.add(s);

                }

              }

              idx++;

            }



            final Set<String> targetAlbumIds = targetAlbums.map((a) => a.id).toSet();

            final Set<String> targetLinkIds = targetAlbums.expand((a) => a.linkIds).toSet();



            final List<LinkModel> allRawLinks = [

              ...linkProvider.savedLinks,

              ...linkProvider.uploadedLinks,

              ...linkProvider.publicLinks,

            ];



            final Set<String> seenLinkIds = {};

            int totalVideos = 0;

            int totalPhotos = 0;

            for (final l in allRawLinks) {

              if (!seenLinkIds.contains(l.id)) {

                if ((l.albumId != null && targetAlbumIds.contains(l.albumId)) || targetLinkIds.contains(l.id)) {

                  seenLinkIds.add(l.id);

                  if (l.isImage) {

                    totalPhotos++;

                  } else {

                    totalVideos++;

                  }

                }

              }

            }



            final balance = walletProvider.balance;

            final hasEnoughWallet = balance >= currentPrice;



            final Map<String, Map<String, dynamic>> planMeta = {

              'lifetime': {'label': 'Lifetime', 'sub': 'Forever Access', 'icon': Icons.all_inclusive_rounded},

              '1_day': {'label': '24 Hours', 'sub': '1 Day Access', 'icon': Icons.wb_sunny_rounded},

              '7_days': {'label': '7 Days', 'sub': '1 Week Access', 'icon': Icons.date_range_rounded},

              '1_month': {'label': '1 Month', 'sub': '30 Days Access', 'icon': Icons.calendar_month_rounded},

              '1_year': {'label': '1 Year', 'sub': '365 Days Access', 'icon': Icons.stars_rounded},

            };



            return Padding(

              padding: EdgeInsets.only(

                bottom: MediaQuery.of(context).viewInsets.bottom + 20,

                top: 16,

                left: 20,

                right: 20,

              ),

              child: SingleChildScrollView(

                child: Column(

                  mainAxisSize: MainAxisSize.min,

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [

                    // Handle Bar

                    Center(

                      child: Container(

                        width: 40,

                        height: 4,

                        decoration: BoxDecoration(

                          color: AppColors.glassBorder,

                          borderRadius: BorderRadius.circular(2),

                        ),

                      ),

                    ),

                    const SizedBox(height: 16),



                    // Header Card with Album Preview & Item Counts

                    Container(

                      padding: const EdgeInsets.all(12),

                      decoration: BoxDecoration(

                        gradient: LinearGradient(

                          colors: [

                            Colors.amber.withValues(alpha: 0.15),

                            AppColors.surfaceLight.withValues(alpha: 0.3),

                          ],

                          begin: Alignment.topLeft,

                          end: Alignment.bottomRight,

                        ),

                        borderRadius: BorderRadius.circular(16),

                        border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),

                      ),

                      child: Column(

                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [

                          Row(

                            children: [

                              ClipRRect(

                                borderRadius: BorderRadius.circular(10),

                                child: targetAlbum.coverUrl.isNotEmpty

                                    ? Image.network(targetAlbum.coverUrl, width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(width: 48, height: 48, color: Colors.amber.withValues(alpha: 0.2), child: const Icon(Icons.folder_special_rounded, color: Colors.amber)))

                                    : Container(width: 48, height: 48, color: Colors.amber.withValues(alpha: 0.2), child: const Icon(Icons.folder_special_rounded, color: Colors.amber)),

                              ),

                              const SizedBox(width: 12),

                              Expanded(

                                child: Column(

                                  crossAxisAlignment: CrossAxisAlignment.start,

                                  children: [

                                    Text(

                                      targetAlbum.title,

                                      maxLines: 1,

                                      overflow: TextOverflow.ellipsis,

                                      style: TextStyle(

                                        color: AppColors.textPrimary,

                                        fontWeight: FontWeight.bold,

                                        fontSize: 15.5,

                                      ),

                                    ),

                                    const SizedBox(height: 2),

                                    Text(

                                      "Creator: ${targetAlbum.userName}",

                                      style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),

                                    ),

                                  ],

                                ),

                              ),

                              Container(

                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),

                                decoration: BoxDecoration(

                                  color: Colors.amber,

                                  borderRadius: BorderRadius.circular(8),

                                ),

                                child: const Row(

                                  children: [

                                    Icon(Icons.lock_open_rounded, color: Colors.black, size: 13),

                                    SizedBox(width: 4),

                                    Text(

                                      "UNLOCK",

                                      style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 10.5),

                                    ),

                                  ],

                                ),

                              ),

                            ],

                          ),

                          const SizedBox(height: 10),

                          // 3 Metric Badges in Purchase Sheet

                          Row(

                            children: [

                              Container(

                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),

                                decoration: BoxDecoration(

                                  color: Colors.black.withValues(alpha: 0.4),

                                  borderRadius: BorderRadius.circular(8),

                                  border: Border.all(color: Colors.white12),

                                ),

                                child: Row(

                                  children: [

                                    Icon(Icons.video_library_rounded, color: AppColors.primaryLight, size: 11.5),

                                    const SizedBox(width: 4),

                                    Text(

                                      "$totalVideos Videos",

                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),

                                    ),

                                  ],

                                ),

                              ),

                              const SizedBox(width: 6),

                              Container(

                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),

                                decoration: BoxDecoration(

                                  color: Colors.black.withValues(alpha: 0.4),

                                  borderRadius: BorderRadius.circular(8),

                                  border: Border.all(color: Colors.white12),

                                ),

                                child: Row(

                                  children: [

                                    Icon(Icons.photo_library_rounded, color: AppColors.success, size: 11.5),

                                    const SizedBox(width: 4),

                                    Text(

                                      "$totalPhotos Photos",

                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),

                                    ),

                                  ],

                                ),

                              ),

                              const SizedBox(width: 6),

                              Container(

                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),

                                decoration: BoxDecoration(

                                  color: Colors.black.withValues(alpha: 0.4),

                                  borderRadius: BorderRadius.circular(8),

                                  border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),

                                ),

                                child: Row(

                                  children: [

                                    const Icon(Icons.folder_copy_rounded, color: Colors.amber, size: 11.5),

                                    const SizedBox(width: 4),

                                    Text(

                                      "$subCount Sub-Albums",

                                      style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold),

                                    ),

                                  ],

                                ),

                              ),

                            ],

                          ),

                          if (subAlbumsList.isNotEmpty) ...[

                            const SizedBox(height: 10),

                            const Text(

                              "INCLUDED SUB-ALBUMS / FOLDERS:",

                              style: TextStyle(

                                color: Colors.amber,

                                fontSize: 10,

                                fontWeight: FontWeight.bold,

                                letterSpacing: 0.5,

                              ),

                            ),

                            const SizedBox(height: 6),

                            SizedBox(

                              height: 30,

                              child: ListView.builder(

                                scrollDirection: Axis.horizontal,

                                itemCount: subAlbumsList.length,

                                itemBuilder: (ctx, i) {

                                  final sub = subAlbumsList[i];

                                  return Container(

                                    margin: const EdgeInsets.only(right: 6),

                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),

                                    decoration: BoxDecoration(

                                      color: AppColors.surface,

                                      borderRadius: BorderRadius.circular(8),

                                      border: Border.all(color: AppColors.glassBorder),

                                    ),

                                    child: Row(

                                      mainAxisSize: MainAxisSize.min,

                                      children: [

                                        const Icon(Icons.folder_rounded, color: Colors.amber, size: 13),

                                        const SizedBox(width: 4),

                                        Text(

                                          sub.title,

                                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),

                                        ),

                                      ],

                                    ),

                                  );

                                },

                              ),

                            ),

                          ],

                        ],

                      ),

                    ),

                    const SizedBox(height: 18),



                    // 1. SELECT DURATION PLAN

                    Text(

                      "1. CHOOSE ACCESS PLAN",

                      style: TextStyle(

                        color: AppColors.primaryLight,

                        fontSize: 11,

                        fontWeight: FontWeight.bold,

                        letterSpacing: 0.8,

                      ),

                    ),

                    const SizedBox(height: 10),

                    SingleChildScrollView(

                      scrollDirection: Axis.horizontal,

                      child: Row(

                        children: availableTiers.entries.map((entry) {

                          final isSelected = selectedPlanKey == entry.key;

                          final meta = planMeta[entry.key] ?? {'label': AlbumModel.getDurationLabel(entry.key), 'sub': 'Rental Access', 'icon': Icons.schedule_rounded};

                          final icon = meta['icon'] as IconData;



                          return GestureDetector(

                            onTap: () {

                              setModalState(() {

                                selectedPlanKey = entry.key;

                                basePrice = entry.value;

                                currentPrice = appliedCoupon != null

                                    ? appliedCoupon!.calculateDiscountedPrice(basePrice)

                                    : basePrice;

                              });

                            },

                            child: AnimatedContainer(

                              duration: const Duration(milliseconds: 200),

                              margin: const EdgeInsets.only(right: 10),

                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),

                              constraints: const BoxConstraints(minWidth: 110),

                              decoration: BoxDecoration(

                                color: isSelected ? Colors.amber.withValues(alpha: 0.18) : AppColors.cardBg,

                                borderRadius: BorderRadius.circular(14),

                                border: Border.all(

                                  color: isSelected ? Colors.amber : AppColors.glassBorder,

                                  width: isSelected ? 1.8 : 1,

                                ),

                                boxShadow: isSelected

                                    ? [BoxShadow(color: Colors.amber.withValues(alpha: 0.2), blurRadius: 8, offset: const Offset(0, 2))]

                                    : [],

                              ),

                              child: Column(

                                crossAxisAlignment: CrossAxisAlignment.start,

                                children: [

                                  Row(

                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,

                                    children: [

                                      Icon(icon, color: isSelected ? Colors.amber : AppColors.textMuted, size: 18),

                                      if (isSelected)

                                        const Icon(Icons.check_circle_rounded, color: Colors.amber, size: 14),

                                    ],

                                  ),

                                  const SizedBox(height: 8),

                                  Text(

                                    meta['label'] as String,

                                    style: TextStyle(

                                      color: isSelected ? Colors.white : AppColors.textPrimary,

                                      fontWeight: FontWeight.bold,

                                      fontSize: 13,

                                    ),

                                  ),

                                  const SizedBox(height: 2),

                                  Text(

                                    "₹${entry.value.toStringAsFixed(0)}",

                                    style: TextStyle(

                                      color: isSelected ? Colors.amber : AppColors.textSecondary,

                                      fontWeight: FontWeight.w800,

                                      fontSize: 14,

                                    ),

                                  ),

                                ],

                              ),

                            ),

                          );

                        }).toList(),

                      ),

                    ),

                    const SizedBox(height: 18),



                    // 2. COUPON PROMO

                    Row(

                      children: [

                        Expanded(

                          child: Container(

                            height: 44,

                            padding: const EdgeInsets.symmetric(horizontal: 12),

                            decoration: BoxDecoration(

                              color: AppColors.background,

                              borderRadius: BorderRadius.circular(12),

                              border: Border.all(color: AppColors.glassBorder),

                            ),

                            child: Row(

                              children: [

                                const Icon(Icons.local_offer_rounded, color: Colors.amber, size: 18),

                                const SizedBox(width: 8),

                                Expanded(

                                  child: TextField(

                                    controller: couponController,

                                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13),

                                    decoration: InputDecoration(

                                      hintText: "Enter Coupon Code (e.g. US50OFF)",

                                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),

                                      border: InputBorder.none,

                                      isDense: true,

                                    ),

                                  ),

                                ),

                              ],

                            ),

                          ),

                        ),

                        const SizedBox(width: 8),

                        SizedBox(

                          height: 44,

                          child: ElevatedButton(

                            onPressed: () async {

                              final code = couponController.text.trim();

                              if (code.isEmpty) return;

                              final result = await couponProvider.validateCoupon(code: code, album: album);

                              setModalState(() {

                                if (result.error != null) {

                                  couponMsg = result.error;

                                  appliedCoupon = null;

                                  currentPrice = basePrice;

                                } else if (result.coupon != null) {

                                  appliedCoupon = result.coupon;

                                  currentPrice = result.coupon!.calculateDiscountedPrice(basePrice);

                                  couponMsg = "Coupon '${result.coupon!.code}' Applied!";

                                }

                              });

                            },

                            style: ElevatedButton.styleFrom(

                              backgroundColor: AppColors.primary,

                              foregroundColor: Colors.white,

                              elevation: 0,

                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),

                            ),

                            child: const Text("Apply", style: TextStyle(fontWeight: FontWeight.bold)),

                          ),

                        ),

                      ],

                    ),

                    if (couponMsg != null) ...[

                      const SizedBox(height: 6),

                      Text(

                        couponMsg!,

                        style: TextStyle(

                          color: appliedCoupon != null ? AppColors.successGreen : AppColors.danger,

                          fontSize: 11.5,

                          fontWeight: FontWeight.bold,

                        ),

                      ),

                    ],

                    const SizedBox(height: 18),



                    // 3. PAYMENT METHOD SELECTION

                    Text(

                      "2. SELECT PAYMENT METHOD",

                      style: TextStyle(

                        color: AppColors.primaryLight,

                        fontSize: 11,

                        fontWeight: FontWeight.bold,

                        letterSpacing: 0.8,

                      ),

                    ),

                    const SizedBox(height: 10),



                    // Option A & B in RadioGroup

                    RadioGroup<String>(

                      groupValue: selectedPaymentMethod,

                      onChanged: (v) => setModalState(() => selectedPaymentMethod = v ?? 'wallet'),

                      child: Column(

                        children: [

                          // Option A: Wallet Balance

                          GestureDetector(

                            onTap: () => setModalState(() => selectedPaymentMethod = 'wallet'),

                            child: AnimatedContainer(

                              duration: const Duration(milliseconds: 200),

                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),

                              decoration: BoxDecoration(

                                color: selectedPaymentMethod == 'wallet' ? AppColors.primary.withValues(alpha: 0.12) : AppColors.cardBg,

                                borderRadius: BorderRadius.circular(14),

                                border: Border.all(

                                  color: selectedPaymentMethod == 'wallet' ? AppColors.primary : AppColors.glassBorder,

                                  width: selectedPaymentMethod == 'wallet' ? 1.8 : 1,

                                ),

                              ),

                              child: Row(

                                children: [

                                  Radio<String>(

                                    value: 'wallet',

                                    activeColor: AppColors.primaryLight,

                                  ),

                                  Icon(Icons.account_balance_wallet_rounded, color: AppColors.primaryLight, size: 22),

                                  const SizedBox(width: 10),

                                  Expanded(

                                    child: Column(

                                      crossAxisAlignment: CrossAxisAlignment.start,

                                      children: [

                                        Text("Pay via In-App Wallet", style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 13.5)),

                                        Text(

                                          "Balance: ₹${balance.toStringAsFixed(2)} ${!hasEnoughWallet ? '(Insufficient Balance)' : ''}",

                                          style: TextStyle(

                                            color: hasEnoughWallet ? AppColors.successGreen : AppColors.danger,

                                            fontSize: 11.5,

                                            fontWeight: FontWeight.w600,

                                          ),

                                        ),

                                      ],

                                    ),

                                  ),

                                ],

                              ),

                            ),

                          ),

                          const SizedBox(height: 8),



                          // Option B: Razorpay Gateway

                          GestureDetector(

                            onTap: () => setModalState(() => selectedPaymentMethod = 'razorpay'),

                            child: AnimatedContainer(

                              duration: const Duration(milliseconds: 200),

                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),

                              decoration: BoxDecoration(

                                color: selectedPaymentMethod == 'razorpay' ? Colors.amber.withValues(alpha: 0.12) : AppColors.cardBg,

                                borderRadius: BorderRadius.circular(14),

                                border: Border.all(

                                  color: selectedPaymentMethod == 'razorpay' ? Colors.amber : AppColors.glassBorder,

                                  width: selectedPaymentMethod == 'razorpay' ? 1.8 : 1,

                                ),

                              ),

                              child: Row(

                                children: [

                                  Radio<String>(

                                    value: 'razorpay',

                                    activeColor: Colors.amber,

                                  ),

                                  const Icon(Icons.payment_rounded, color: Colors.amber, size: 22),

                                  const SizedBox(width: 10),

                                  Expanded(

                                    child: Column(

                                      crossAxisAlignment: CrossAxisAlignment.start,

                                      children: [

                                        Text("Pay via Razorpay / UPI", style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 13.5)),

                                        Text("GPay, PhonePe, Paytm, Cards & NetBanking", style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),

                                      ],

                                    ),

                                  ),

                                ],

                              ),

                            ),

                          ),

                        ],

                      ),

                    ),

                    const SizedBox(height: 20),



                    // UNIFIED BIG ACTION BUTTON

                    SizedBox(

                      width: double.infinity,

                      height: 52,

                      child: ElevatedButton(

                        onPressed: isProcessing

                            ? null

                            : () async {

                                final user = context.read<AuthProvider>().userModel;

                                final messenger = ScaffoldMessenger.of(context);

                                final navigator = Navigator.of(ctx);



                                if (selectedPaymentMethod == 'wallet') {

                                  if (!hasEnoughWallet) {

                                    InAppNotification.show(

                                      context,

                                      title: "Insufficient Balance",

                                      message: "Please recharge your wallet or choose Razorpay / UPI.",

                                      type: NotificationType.warning,

                                    );

                                    return;

                                  }

                                  setModalState(() => isProcessing = true);

                                  final ok = await walletProvider.purchaseAlbumWithWallet(

                                    targetAlbum,

                                    user.uid,

                                    user.displayName,

                                    selectedPrice: currentPrice,

                                    selectedPlanKey: selectedPlanKey,

                                  );

                                  if (ok && mounted) {

                                    if (appliedCoupon != null) {

                                      await couponProvider.incrementCouponUses(appliedCoupon!.code);

                                    }

                                    navigator.pop();

                                    setState(() {

                                      _currentAlbum = _currentAlbum.copyWith(

                                        purchasedUserIds: [..._currentAlbum.purchasedUserIds, user.uid],

                                      );

                                    });

                                    messenger.showSnackBar(

                                      SnackBar(

                                        content: Text("🎉 Album unlocked & added to your collection!"),

                                        backgroundColor: AppColors.primary,

                                        behavior: SnackBarBehavior.floating,

                                      ),

                                    );

                                  }

                                } else {

                                  // Razorpay flow

                                  final config = await RazorpayService.getConfig();

                                  if (!mounted || !context.mounted) return;

                                  if (!config.isEnabled || !config.isValid) {

                                    InAppNotification.show(

                                      context,

                                      title: "Razorpay Unavailable",

                                      message: "Razorpay Gateway is disabled. Pay via Wallet.",

                                      type: NotificationType.warning,

                                    );

                                    return;

                                  }



                                  final checkoutResult = await RazorpayService.processPayment(

                                    amount: currentPrice,

                                    userEmail: user.email,

                                    userName: user.displayName,

                                    description: "Album Unlock: ${targetAlbum.title}",

                                    purpose: 'album_purchase',

                                    albumId: targetAlbum.id,

                                    albumTitle: targetAlbum.title,

                                    creatorId: targetAlbum.userId,

                                  );



                                  if (!mounted || !context.mounted) return;



                                  if (checkoutResult.success) {

                                    setModalState(() => isProcessing = true);

                                    final ok = await walletProvider.purchaseAlbumWithRazorpay(

                                      targetAlbum,

                                      user.uid,

                                      user.displayName,

                                      selectedPrice: currentPrice,

                                      selectedPlanKey: selectedPlanKey,

                                    );

                                    if (!mounted || !context.mounted) return;

                                    if (ok) {

                                      if (appliedCoupon != null) {

                                        await couponProvider.incrementCouponUses(appliedCoupon!.code);

                                      }

                                      navigator.pop();

                                      setState(() {

                                        _currentAlbum = _currentAlbum.copyWith(

                                          purchasedUserIds: [..._currentAlbum.purchasedUserIds, user.uid],

                                        );

                                      });

                                      if (!mounted || !context.mounted) return;

                                      InAppNotification.show(

                                        context,

                                        title: "Payment Successful! 🎉",

                                        message: "Album unlocked successfully!",

                                        type: NotificationType.success,

                                      );

                                    }

                                  } else if (!checkoutResult.success && checkoutResult.message != "Payment cancelled by user.") {

                                    if (!mounted || !context.mounted) return;

                                    InAppNotification.show(

                                      context,

                                      title: "Payment Error",

                                      message: checkoutResult.message,

                                      type: NotificationType.error,

                                    );

                                  }

                                }

                              },

                        style: ElevatedButton.styleFrom(

                          backgroundColor: Colors.amber,

                          foregroundColor: Colors.black,

                          elevation: 2,

                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),

                        ),

                        child: isProcessing

                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black))

                            : Row(

                                mainAxisAlignment: MainAxisAlignment.center,

                                children: [

                                  const Icon(Icons.lock_open_rounded, color: Colors.black, size: 20),

                                  const SizedBox(width: 8),

                                  Text(

                                    "Unlock Now • ₹${currentPrice.toStringAsFixed(0)}",

                                    style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 16),

                                  ),

                                ],

                              ),

                      ),

                    ),

                    const SizedBox(height: 10),

                  ],

                ),

              ),

            );

          },

        );

      },

    );

  }



  void _showAddLinksOptionSheet() {

    showModalBottomSheet(

      context: context,

      backgroundColor: AppColors.surface,

      isScrollControlled: true,

      shape: const RoundedRectangleBorder(

        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),

      ),

      builder: (ctx) {

        return Padding(

          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),

          child: Column(

            mainAxisSize: MainAxisSize.min,

            crossAxisAlignment: CrossAxisAlignment.start,

            children: [

              Center(

                child: Container(

                  width: 44,

                  height: 5,

                  decoration: BoxDecoration(

                    color: Colors.white.withValues(alpha: 0.2),

                    borderRadius: BorderRadius.circular(3),

                  ),

                ),

              ),

              const SizedBox(height: 18),

              Row(

                children: [

                  Container(

                    padding: const EdgeInsets.all(8),

                    decoration: BoxDecoration(

                      color: AppColors.primary.withValues(alpha: 0.15),

                      borderRadius: BorderRadius.circular(12),

                    ),

                    child: Icon(Icons.add_link_rounded, color: AppColors.primaryLight, size: 22),

                  ),

                  const SizedBox(width: 12),

                  Column(

                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [

                      Text(

                        "Add Media Links to Album",

                        style: TextStyle(

                          color: AppColors.textPrimary,

                          fontWeight: FontWeight.bold,

                          fontSize: 18,

                          letterSpacing: 0.2,

                        ),

                      ),

                      SizedBox(height: 2),

                      Text(

                        "Choose how you would like to add video links to this album",

                        style: TextStyle(color: AppColors.textMuted, fontSize: 12),

                      ),

                    ],

                  ),

                ],

              ),

              const SizedBox(height: 22),



              // Option 1: Bulk Extract Album / Web Gallery

              InkWell(

                onTap: () {

                  Navigator.pop(ctx);

                  _showAddDirectLinkSheet(isBulkMode: true);

                },

                borderRadius: BorderRadius.circular(18),

                child: Container(

                  padding: const EdgeInsets.all(16),

                  decoration: BoxDecoration(

                    color: Colors.purple.withValues(alpha: 0.08),

                    borderRadius: BorderRadius.circular(18),

                    border: Border.all(

                      color: Colors.purpleAccent.withValues(alpha: 0.35),

                      width: 1,

                    ),

                    boxShadow: [

                      BoxShadow(

                        color: Colors.purpleAccent.withValues(alpha: 0.05),

                        blurRadius: 16,

                        spreadRadius: 0,

                      ),

                    ],

                  ),

                  child: Row(

                    children: [

                      Container(

                        padding: const EdgeInsets.all(12),

                        decoration: BoxDecoration(

                          gradient: const LinearGradient(

                            colors: [Colors.purpleAccent, Colors.deepPurpleAccent],

                            begin: Alignment.topLeft,

                            end: Alignment.bottomRight,

                          ),

                          borderRadius: BorderRadius.circular(14),

                          boxShadow: [

                            BoxShadow(

                              color: Colors.purpleAccent.withValues(alpha: 0.3),

                              blurRadius: 8,

                              offset: const Offset(0, 2),

                            ),

                          ],

                        ),

                        child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 22),

                      ),

                      const SizedBox(width: 14),

                      Expanded(

                        child: Column(

                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [

                            Text(

                              "⚡ Bulk Extract Album / Web Gallery",

                              style: TextStyle(

                                color: AppColors.textPrimary,

                                fontWeight: FontWeight.bold,

                                fontSize: 15,

                              ),

                            ),

                            SizedBox(height: 4),

                            Text(

                              "Extract all images, videos & sub-albums automatically",

                              style: TextStyle(

                                color: AppColors.textMuted,

                                fontSize: 11.5,

                              ),

                            ),

                          ],

                        ),

                      ),

                      Icon(Icons.arrow_forward_ios_rounded,

                          color: AppColors.textMuted.withValues(alpha: 0.7), size: 15),

                    ],

                  ),

                ),

              ),

              const SizedBox(height: 12),



              // Option 2: Add New Direct Link URL

              InkWell(

                onTap: () {

                  Navigator.pop(ctx);

                  _showAddDirectLinkSheet(isBulkMode: false);

                },

                borderRadius: BorderRadius.circular(18),

                child: Container(

                  padding: const EdgeInsets.all(16),

                  decoration: BoxDecoration(

                    color: AppColors.primary.withValues(alpha: 0.08),

                    borderRadius: BorderRadius.circular(18),

                    border: Border.all(

                      color: AppColors.primaryLight.withValues(alpha: 0.35),

                      width: 1,

                    ),

                    boxShadow: [

                      BoxShadow(

                        color: AppColors.primary.withValues(alpha: 0.05),

                        blurRadius: 16,

                        spreadRadius: 0,

                      ),

                    ],

                  ),

                  child: Row(

                    children: [

                      Container(

                        padding: const EdgeInsets.all(12),

                        decoration: BoxDecoration(

                          gradient: LinearGradient(

                            colors: [AppColors.primary, AppColors.primaryLight],

                            begin: Alignment.topLeft,

                            end: Alignment.bottomRight,

                          ),

                          borderRadius: BorderRadius.circular(14),

                          boxShadow: [

                            BoxShadow(

                              color: AppColors.primary.withValues(alpha: 0.3),

                              blurRadius: 8,

                              offset: const Offset(0, 2),

                            ),

                          ],

                        ),

                        child: const Icon(Icons.link_rounded, color: Colors.white, size: 22),

                      ),

                      const SizedBox(width: 14),

                      Expanded(

                        child: Column(

                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [

                            Text(

                              "Add Single Direct Link / Stream URL",

                              style: TextStyle(

                                color: AppColors.textPrimary,

                                fontWeight: FontWeight.bold,

                                fontSize: 15,

                              ),

                            ),

                            SizedBox(height: 4),

                            Text(

                              "Paste a new video link or stream URL to add directly",

                              style: TextStyle(

                                color: AppColors.textMuted,

                                fontSize: 11.5,

                              ),

                            ),

                          ],

                        ),

                      ),

                      Icon(Icons.arrow_forward_ios_rounded,

                          color: AppColors.textMuted.withValues(alpha: 0.7), size: 15),

                    ],

                  ),

                ),

              ),

              const SizedBox(height: 12),



              // Option 3: Select from Existing Saved Links

              InkWell(

                onTap: () {

                  Navigator.pop(ctx);

                  _showSelectExistingLinksSheet();

                },

                borderRadius: BorderRadius.circular(18),

                child: Container(

                  padding: const EdgeInsets.all(16),

                  decoration: BoxDecoration(

                    color: AppColors.successGreen.withValues(alpha: 0.08),

                    borderRadius: BorderRadius.circular(18),

                    border: Border.all(

                      color: AppColors.successGreen.withValues(alpha: 0.35),

                      width: 1,

                    ),

                    boxShadow: [

                      BoxShadow(

                        color: AppColors.successGreen.withValues(alpha: 0.05),

                        blurRadius: 16,

                        spreadRadius: 0,

                      ),

                    ],

                  ),

                  child: Row(

                    children: [

                      Container(

                        padding: const EdgeInsets.all(12),

                        decoration: BoxDecoration(

                          gradient: LinearGradient(

                            colors: [AppColors.successGreen, Color(0xFF34D399)],

                            begin: Alignment.topLeft,

                            end: Alignment.bottomRight,

                          ),

                          borderRadius: BorderRadius.circular(14),

                          boxShadow: [

                            BoxShadow(

                              color: AppColors.successGreen.withValues(alpha: 0.3),

                              blurRadius: 8,

                              offset: const Offset(0, 2),

                            ),

                          ],

                        ),

                        child: const Icon(Icons.playlist_add_check_rounded,

                            color: Colors.white, size: 22),

                      ),

                      const SizedBox(width: 14),

                      Expanded(

                        child: Column(

                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [

                            Text(

                              "Select from Existing Saved Links",

                              style: TextStyle(

                                color: AppColors.textPrimary,

                                fontWeight: FontWeight.bold,

                                fontSize: 15,

                              ),

                            ),

                            SizedBox(height: 4),

                            Text(

                              "Pick from links you have already saved or uploaded",

                              style: TextStyle(

                                color: AppColors.textMuted,

                                fontSize: 11.5,

                              ),

                            ),

                          ],

                        ),

                      ),

                      Icon(Icons.arrow_forward_ios_rounded,

                          color: AppColors.textMuted.withValues(alpha: 0.7), size: 15),

                    ],

                  ),

                ),

              ),

              const SizedBox(height: 8),

            ],

          ),

        );

      },

    );

  }



  void _showSelectExistingLinksSheet() {

    final linkProvider = context.read<LinkProvider>();

    final currentUserId = context.read<AuthProvider>().userModel.uid;



    final Set<String> seenIds = {};

    final List<LinkModel> availableLinks = [];

    for (final l in [...linkProvider.uploadedLinks, ...linkProvider.savedLinks]) {

      if (l.userId == currentUserId && !seenIds.contains(l.id)) {

        seenIds.add(l.id);

        availableLinks.add(l);

      }

    }



    final Set<String> selectedLinkIds = Set<String>.from(_currentAlbum.linkIds);

    bool isSaving = false;



    showModalBottomSheet(

      context: context,

      isScrollControlled: true,

      backgroundColor: AppColors.surface,

      shape: const RoundedRectangleBorder(

        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),

      ),

      builder: (ctx) {

        return StatefulBuilder(

          builder: (context, setModalState) {

            return Container(

              height: MediaQuery.of(context).size.height * 0.75,

              padding: const EdgeInsets.all(20),

              child: Column(

                crossAxisAlignment: CrossAxisAlignment.start,

                children: [

                  Center(

                    child: Container(

                      width: 36,

                      height: 4,

                      decoration: BoxDecoration(

                        color: AppColors.glassBorder,

                        borderRadius: BorderRadius.circular(2),

                      ),

                    ),

                  ),

                  const SizedBox(height: 16),

                  Row(

                    mainAxisAlignment: MainAxisAlignment.spaceBetween,

                    children: [

                      Row(

                        children: [

                          Icon(Icons.playlist_add_check_rounded,

                              color: AppColors.primaryLight, size: 22),

                          SizedBox(width: 8),

                          Text(

                            "Select Links to Add",

                            style: TextStyle(

                              color: AppColors.textPrimary,

                              fontWeight: FontWeight.bold,

                              fontSize: 17,

                            ),

                          ),

                        ],

                      ),

                      Text(

                        "${selectedLinkIds.length} Selected",

                        style: TextStyle(

                            color: AppColors.primaryLight,

                            fontWeight: FontWeight.bold,

                            fontSize: 13),

                      ),

                    ],

                  ),

                  const SizedBox(height: 4),

                  Text(

                    "Check existing links you want to include in this album",

                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),

                  ),

                  const SizedBox(height: 14),



                  Expanded(

                    child: availableLinks.isEmpty

                        ? Center(

                            child: Text(

                              "No saved or uploaded links found.",

                              style: TextStyle(color: AppColors.textMuted),

                            ),

                          )

                        : ListView.builder(

                            itemCount: availableLinks.length,

                            itemBuilder: (context, index) {

                              final link = availableLinks[index];

                              final isSelected =

                                  selectedLinkIds.contains(link.id);



                              return CheckboxListTile(

                                value: isSelected,

                                activeColor: AppColors.primary,

                                checkColor: Colors.white,

                                title: Text(

                                  link.title,

                                  maxLines: 1,

                                  overflow: TextOverflow.ellipsis,

                                  style: TextStyle(

                                    color: AppColors.textPrimary,

                                    fontWeight: FontWeight.bold,

                                    fontSize: 14,

                                  ),

                                ),

                                subtitle: Text(

                                  link.originalUrl,

                                  maxLines: 1,

                                  overflow: TextOverflow.ellipsis,

                                  style: TextStyle(

                                      color: AppColors.textMuted, fontSize: 11),

                                ),

                                secondary: ClipRRect(

                                  borderRadius: BorderRadius.circular(8),

                                  child: link.thumbnailUrl.isNotEmpty

                                      ? Image.network(

                                          link.thumbnailUrl,

                                          headers: AppConstants.imageHeaders,

                                          width: 40,

                                          height: 40,

                                          fit: BoxFit.cover,

                                          errorBuilder: (context, error, stackTrace) =>

                                              Icon(Icons.link_rounded,

                                                  color: AppColors.primaryLight),

                                        )

                                      : Icon(Icons.link_rounded,

                                          color: AppColors.primaryLight),

                                ),

                                onChanged: (val) {

                                  setModalState(() {

                                    if (val == true) {

                                      selectedLinkIds.add(link.id);

                                    } else {

                                      selectedLinkIds.remove(link.id);

                                    }

                                  });

                                },

                              );

                            },

                          ),

                  ),

                  const SizedBox(height: 14),



                  PrimaryGradientButton(

                    text: "Save Album Links (${selectedLinkIds.length})",

                    icon: Icons.check_circle_rounded,

                    isLoading: isSaving,

                    onPressed: () async {

                      setModalState(() => isSaving = true);

                      final albumProvider = context.read<AlbumProvider>();

                      final messenger = ScaffoldMessenger.of(context);

                      final navigator = Navigator.of(ctx);



                      final updatedAlbum = _currentAlbum.copyWith(

                        linkIds: selectedLinkIds.toList(),

                      );



                      await albumProvider.updateAlbum(updatedAlbum);



                      if (mounted) {

                        setState(() {

                          _currentAlbum = updatedAlbum;

                        });

                        navigator.pop();

                        messenger.showSnackBar(

                          SnackBar(

                            content: Text("Album links updated successfully!"),

                            backgroundColor: AppColors.primary,

                            behavior: SnackBarBehavior.floating,

                          ),

                        );

                      }

                    },

                  ),

                ],

              ),

            );

          },

        );

      },

    );

  }



  void _showAddDirectLinkSheet({bool isBulkMode = false}) {

    final titleController = TextEditingController();

    final urlController = TextEditingController();

    final categoryController = TextEditingController(text: "General");

    String selectedCategory = "General";

    bool isExtracting = false;

    bool isExtracted = false;

    bool isSaving = false;

    bool bulkMode = isBulkMode;

    bool isPublicLink = PlaybackSettingsService.defaultLinkIsPublic;

    String? extractedMp4Url;

    String? extractedThumbnail;

    String? extractMsg;



    showModalBottomSheet(

      context: context,

      isScrollControlled: true,

      backgroundColor: AppColors.surface,

      shape: const RoundedRectangleBorder(

        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),

      ),

      builder: (ctx) {

        return StatefulBuilder(

          builder: (context, setModalState) {

            return Padding(

              padding: EdgeInsets.only(

                bottom: MediaQuery.of(context).viewInsets.bottom + 12,

                top: 16,

                left: 18,

                right: 18,

              ),

              child: SingleChildScrollView(

                child: Column(

                  mainAxisSize: MainAxisSize.min,

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [

                    Center(

                      child: Container(

                        width: 36,

                        height: 4,

                        decoration: BoxDecoration(

                          color: AppColors.glassBorder,

                          borderRadius: BorderRadius.circular(2),

                        ),

                      ),

                    ),

                    const SizedBox(height: 12),



                    // Ultra-Modern Segmented Tab Bar Switcher

                    Container(

                      padding: const EdgeInsets.all(4),

                      decoration: BoxDecoration(

                        color: AppColors.background,

                        borderRadius: BorderRadius.circular(16),

                        border: Border.all(

                          color: AppColors.glassBorder,

                          width: 1,

                        ),

                      ),

                      child: Row(

                        children: [

                          Expanded(

                            child: GestureDetector(

                              onTap: () => setModalState(() => bulkMode = false),

                              child: AnimatedContainer(

                                duration: const Duration(milliseconds: 200),

                                padding: const EdgeInsets.symmetric(vertical: 11),

                                decoration: BoxDecoration(

                                  gradient: !bulkMode

                                      ? LinearGradient(

                                          colors: [AppColors.primary, AppColors.primaryLight],

                                          begin: Alignment.topLeft,

                                          end: Alignment.bottomRight,

                                        )

                                      : null,

                                  color: !bulkMode ? null : Colors.transparent,

                                  borderRadius: BorderRadius.circular(12),

                                  boxShadow: !bulkMode

                                      ? [

                                          BoxShadow(

                                            color: AppColors.primary.withValues(alpha: 0.35),

                                            blurRadius: 10,

                                            offset: const Offset(0, 3),

                                          ),

                                        ]

                                      : [],

                                ),

                                child: Row(

                                  mainAxisAlignment: MainAxisAlignment.center,

                                  children: [

                                    Icon(

                                      Icons.link_rounded,

                                      size: 16,

                                      color: !bulkMode ? Colors.white : AppColors.textMuted,

                                    ),

                                    const SizedBox(width: 6),

                                    Text(

                                      "Single Direct Link",

                                      style: TextStyle(

                                        color: !bulkMode ? Colors.white : AppColors.textMuted,

                                        fontWeight: !bulkMode ? FontWeight.bold : FontWeight.w500,

                                        fontSize: 12.5,

                                      ),

                                    ),

                                  ],

                                ),

                              ),

                            ),

                          ),

                          const SizedBox(width: 4),

                          Expanded(

                            child: GestureDetector(

                              onTap: () => setModalState(() => bulkMode = true),

                              child: AnimatedContainer(

                                duration: const Duration(milliseconds: 200),

                                padding: const EdgeInsets.symmetric(vertical: 11),

                                decoration: BoxDecoration(

                                  gradient: bulkMode

                                      ? const LinearGradient(

                                          colors: [Colors.purpleAccent, Colors.deepPurpleAccent],

                                          begin: Alignment.topLeft,

                                          end: Alignment.bottomRight,

                                        )

                                      : null,

                                  color: bulkMode ? null : Colors.transparent,

                                  borderRadius: BorderRadius.circular(12),

                                  boxShadow: bulkMode

                                      ? [

                                          BoxShadow(

                                            color: Colors.purpleAccent.withValues(alpha: 0.35),

                                            blurRadius: 10,

                                            offset: const Offset(0, 3),

                                          ),

                                        ]

                                      : [],

                                ),

                                child: Row(

                                  mainAxisAlignment: MainAxisAlignment.center,

                                  children: [

                                    Icon(

                                      Icons.bolt_rounded,

                                      size: 16,

                                      color: bulkMode ? Colors.white : AppColors.textMuted,

                                    ),

                                    const SizedBox(width: 6),

                                    Text(

                                      "⚡ Bulk Web Extractor",

                                      style: TextStyle(

                                        color: bulkMode ? Colors.white : AppColors.textMuted,

                                        fontWeight: bulkMode ? FontWeight.bold : FontWeight.w500,

                                        fontSize: 12.5,

                                      ),

                                    ),

                                  ],

                                ),

                              ),

                            ),

                          ),

                        ],

                      ),

                    ),

                    const SizedBox(height: 16),



                    Row(

                      children: [

                        Container(

                          padding: const EdgeInsets.all(8),

                          decoration: BoxDecoration(

                            color: bulkMode

                                ? Colors.purpleAccent.withValues(alpha: 0.15)

                                : AppColors.primary.withValues(alpha: 0.15),

                            borderRadius: BorderRadius.circular(12),

                          ),

                          child: Icon(

                            bulkMode ? Icons.flash_on_rounded : Icons.add_link_rounded,

                            color: bulkMode ? Colors.purpleAccent : AppColors.primaryLight,

                            size: 20,

                          ),

                        ),

                        const SizedBox(width: 10),

                        Expanded(

                          child: Text(

                            bulkMode

                                ? "Bulk Extract Album / Multi-Links"

                                : "Add Direct Link to Album",

                            style: TextStyle(

                              color: AppColors.textPrimary,

                              fontWeight: FontWeight.bold,

                              fontSize: 16.5,

                            ),

                          ),

                        ),

                      ],

                    ),

                    const SizedBox(height: 4),

                    Text(

                      bulkMode

                          ? "Paste Web Album URL (e.g. hotpic.me/album/...) or paste multiple links line-by-line"

                          : "Paste a URL and extract media details before adding it to this album",

                      style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),

                    ),

                    const SizedBox(height: 14),



                    // URL Input Field + Paste Button

                    Row(

                      crossAxisAlignment: CrossAxisAlignment.center,

                      children: [

                        Expanded(

                          child: CustomTextField(

                            controller: urlController,

                            label: bulkMode

                                ? "Album URL or Multi-Links"

                                : "Video / Stream URL",

                            hint: bulkMode

                                ? "https://hotpic.me/album/KIFVezTfNJqC5..."

                                : "https://... (Paste single video link)",

                            prefixIcon: bulkMode

                                ? Icons.collections_bookmark_rounded

                                : Icons.link_rounded,

                            maxLines: bulkMode ? 3 : 2,

                          ),

                        ),

                        const SizedBox(width: 8),

                        Padding(

                          padding: const EdgeInsets.only(top: 22),

                          child: Container(

                            decoration: BoxDecoration(

                              color: AppColors.primary.withValues(alpha: 0.12),

                              borderRadius: BorderRadius.circular(14),

                              border: Border.all(

                                color: AppColors.primaryLight.withValues(alpha: 0.25),

                              ),

                            ),

                            child: IconButton(

                              onPressed: () async {

                                final data =

                                    await Clipboard.getData(Clipboard.kTextPlain);

                                if (data != null &&

                                    data.text != null &&

                                    data.text!.trim().isNotEmpty) {

                                  urlController.text = data.text!.trim();

                                }

                              },

                              icon: Icon(Icons.content_paste_rounded,

                                  color: AppColors.primaryLight, size: 20),

                              tooltip: "Paste from Clipboard",

                            ),

                          ),

                        ),

                      ],

                    ),

                    const SizedBox(height: 12),



                    // Extract Stream Button (If not extracted yet)

                    if (!isExtracted) ...[

                      PrimaryGradientButton(

                        text: bulkMode

                            ? "Extract All Album Images & Videos"

                            : "Extract Video Stream & Details",

                        icon: Icons.flash_on_rounded,

                        isLoading: isExtracting,

                        onPressed: () async {

                          final rawUrl = urlController.text.trim();

                          if (rawUrl.isEmpty) {

                            ScaffoldMessenger.of(context).showSnackBar(

                              const SnackBar(

                                content: Text("Please enter a valid URL first"),

                                backgroundColor: AppColors.danger,

                              ),

                            );

                            return;

                          }



                          // 🔍 Deep Duplicate Video Analysis & Pop-up

                          final duplicateMatch = await DuplicateDetectorService.detectDuplicate(

                            context,

                            rawUrl,

                          );



                          if (!mounted || !context.mounted) return;



                          if (duplicateMatch != null) {

                            final proceed = await DuplicateVideoDialog.show(

                              context,

                              match: duplicateMatch,

                              inputUrl: rawUrl,

                            );

                            if (!mounted || !context.mounted) return;

                            if (!proceed) {

                              setModalState(() => isExtracting = false);

                              return;

                            }

                          }



                          setModalState(() {

                            isExtracting = true;

                            extractMsg = "Extracting video stream & metadata...";

                          });



                          // 🚀 Multi-Link / Bulk Upload Detection

                          final parsedUrls = UrlExtractorService.extractAllUrlsFromText(rawUrl);

                          if (parsedUrls.length > 1) {

                            setModalState(() => isExtracting = false);

                            if (ctx.mounted) {

                              Navigator.pop(ctx);

                            }

                            if (!mounted || !context.mounted) return;

                            final bulkResult = UrlExtractorService.createBulkResultFromUrls(

                              parsedUrls,

                              defaultTitle: _currentAlbum.title,

                            );

                            await BulkExtractDialog.show(

                              context,

                              result: bulkResult,

                              originalUrl: parsedUrls.first,

                              targetAlbum: _currentAlbum,

                            );

                            if (mounted) {

                              _refreshAlbumData();

                            }

                            return;

                          }



                          if (rawUrl.contains('/album/') ||

                              rawUrl.contains('/user/') ||

                              rawUrl.contains('/gallery/') ||

                              rawUrl.contains('hotpic') ||

                              bulkMode) {

                            final bulkResult = await UrlExtractorService.extractBulkAlbum(rawUrl);

                            setModalState(() => isExtracting = false);

                            if (ctx.mounted) {

                              Navigator.pop(ctx);

                            }

                            if (mounted && context.mounted) {

                              await BulkExtractDialog.show(

                                context,

                                result: bulkResult,

                                originalUrl: rawUrl,

                                targetAlbum: _currentAlbum,

                              );

                              if (mounted) {

                                _refreshAlbumData();

                              }

                            }

                            return;

                          }



                          final result =

                              await UrlExtractorService.extractMediaUrl(rawUrl);



                          if (!mounted) return;



                          setModalState(() {

                            isExtracting = false;

                            isExtracted = true;

                            extractedMp4Url = result.extractedMp4Url;

                            extractedThumbnail = result.thumbnailUrl;

                            if (result.title != null &&

                                result.title!.isNotEmpty) {

                              titleController.text = result.title!;

                            } else {

                              titleController.text =

                                  UrlExtractorService.extractTitleFromUrl(

                                      rawUrl);

                            }



                            // Smart Category Detection

                            String autoCat = (result.category != null &&

                                    result.category!.trim().isNotEmpty &&

                                    result.category != "Direct Media" &&

                                    result.category != "Video")

                                ? result.category!.trim()

                                : UrlExtractorService.detectCategory(rawUrl, titleController.text);

                            final validPresets = AppConstants.categories.where((c) => c != "All").toList();

                            if (!validPresets.contains(autoCat)) {

                              autoCat = validPresets.contains('General') ? 'General' : validPresets.first;

                            }

                            selectedCategory = autoCat;

                            categoryController.text = autoCat;



                            extractMsg = result.extractedMp4Url != null

                                ? "Direct video stream extracted successfully!"

                                : "Metadata extracted successfully!";

                          });

                        },

                      ),

                    ],



                    // After Extraction: Show Extracted Preview, Title/Category inputs, and Add Link to Album button

                    if (isExtracted) ...[

                      Container(

                        padding: const EdgeInsets.all(12),

                        decoration: BoxDecoration(

                          color: AppColors.background,

                          borderRadius: BorderRadius.circular(14),

                          border: Border.all(color: AppColors.primaryLight),

                        ),

                        child: Column(

                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [

                            Row(

                              children: [

                                Icon(Icons.check_circle_rounded,

                                    color: AppColors.successGreen, size: 20),

                                const SizedBox(width: 8),

                                Expanded(

                                  child: Text(

                                    extractMsg ?? "Extracted Successfully!",

                                    style: TextStyle(

                                      color: AppColors.successGreen,

                                      fontWeight: FontWeight.bold,

                                      fontSize: 12.5,

                                    ),

                                  ),

                                ),

                              ],

                            ),

                            if (extractedThumbnail != null &&

                                extractedThumbnail!.isNotEmpty) ...[

                              const SizedBox(height: 10),

                              ClipRRect(

                                borderRadius: BorderRadius.circular(10),

                                child: Image.network(

                                  extractedThumbnail!,

                                  height: 120,

                                  width: double.infinity,

                                  fit: BoxFit.cover,

                                  errorBuilder: (context, error, stackTrace) =>

                                      const SizedBox.shrink(),

                                ),

                              ),

                            ],

                          ],

                        ),

                      ),

                      const SizedBox(height: 14),



                      CustomTextField(

                        controller: titleController,

                        label: "Link Title",

                        hint: "Enter link title",

                        prefixIcon: Icons.title_rounded,

                      ),

                      const SizedBox(height: 14),



                      // ── CATEGORY SELECTION SYSTEM (Matching AddLinkScreen) ──

                      Container(

                        padding: const EdgeInsets.all(14),

                        decoration: BoxDecoration(

                          color: AppColors.cardBg,

                          borderRadius: BorderRadius.circular(16),

                          border: Border.all(color: AppColors.glassBorder),

                        ),

                        child: Column(

                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [

                            // Category Label & Selected Badge

                            Row(

                              mainAxisAlignment: MainAxisAlignment.spaceBetween,

                              children: [

                                Text(

                                  "Select Category",

                                  style: TextStyle(

                                    color: AppColors.textPrimary,

                                    fontWeight: FontWeight.bold,

                                    fontSize: 13.5,

                                  ),

                                ),

                                Container(

                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),

                                  decoration: BoxDecoration(

                                    color: AppColors.primary.withValues(alpha: 0.15),

                                    borderRadius: BorderRadius.circular(6),

                                  ),

                                  child: Text(

                                    "Selected: $selectedCategory",

                                    style: TextStyle(

                                      color: AppColors.primaryLight,

                                      fontSize: 10.5,

                                      fontWeight: FontWeight.bold,

                                    ),

                                  ),

                                ),

                              ],

                            ),

                            const SizedBox(height: 8),



                            // Category Dropdown

                            Builder(

                              builder: (context) {

                                final presetList = AppConstants.categories

                                    .where((c) => c != "All")

                                    .toList();

                                final currentVal = presetList.contains(selectedCategory)

                                    ? selectedCategory

                                    : presetList.first;



                                return Container(

                                  padding: const EdgeInsets.symmetric(horizontal: 14),

                                  decoration: BoxDecoration(

                                    color: AppColors.surface,

                                    borderRadius: BorderRadius.circular(12),

                                    border: Border.all(color: AppColors.glassBorder),

                                  ),

                                  child: DropdownButtonHideUnderline(

                                    child: DropdownButton<String>(

                                      value: currentVal,

                                      isExpanded: true,

                                      dropdownColor: AppColors.surface,

                                      icon: Icon(Icons.keyboard_arrow_down_rounded,

                                          color: AppColors.primaryLight),

                                      items: presetList.map((cat) {

                                        return DropdownMenuItem<String>(

                                          value: cat,

                                          child: Row(

                                            children: [

                                              Icon(

                                                cat == "18+ / Adult"

                                                    ? Icons.explicit_rounded

                                                    : Icons.category_rounded,

                                                color: cat == "18+ / Adult"

                                                    ? AppColors.danger

                                                    : AppColors.primaryLight,

                                                size: 18,

                                              ),

                                              const SizedBox(width: 10),

                                              Text(

                                                cat,

                                                style: TextStyle(

                                                  color: cat == "18+ / Adult"

                                                      ? AppColors.danger

                                                      : AppColors.textPrimary,

                                                  fontSize: 13.5,

                                                  fontWeight: FontWeight.w500,

                                                ),

                                              ),

                                            ],

                                          ),

                                        );

                                      }).toList(),

                                      onChanged: (val) {

                                        if (val != null) {

                                          setModalState(() {

                                            selectedCategory = val;

                                            categoryController.text = val;

                                          });

                                        }

                                      },

                                    ),

                                  ),

                                );

                              },

                            ),

                            const SizedBox(height: 10),



                            // Quick Category Chips

                            SizedBox(

                              height: 36,

                              child: ListView(

                                scrollDirection: Axis.horizontal,

                                children: AppConstants.categories

                                    .where((c) => c != "All")

                                    .map((cat) {

                                  final isSelected = selectedCategory == cat;

                                  return GestureDetector(

                                    onTap: () => setModalState(() {

                                      selectedCategory = cat;

                                      categoryController.text = cat;

                                    }),

                                    child: Container(

                                      margin: const EdgeInsets.only(right: 8),

                                      padding: const EdgeInsets.symmetric(

                                          horizontal: 12, vertical: 7),

                                      decoration: BoxDecoration(

                                        color: isSelected

                                            ? (cat == "18+ / Adult"

                                                ? AppColors.danger

                                                : AppColors.primary)

                                            : AppColors.surface,

                                        borderRadius: BorderRadius.circular(20),

                                        border: Border.all(

                                          color: isSelected

                                              ? (cat == "18+ / Adult"

                                                  ? AppColors.danger

                                                  : AppColors.primaryLight)

                                              : AppColors.glassBorder,

                                          width: isSelected ? 1.2 : 0.8,

                                        ),

                                      ),

                                      child: Text(

                                        cat,

                                        style: TextStyle(

                                          color: isSelected

                                              ? Colors.white

                                              : AppColors.textSecondary,

                                          fontSize: 12,

                                          fontWeight: isSelected

                                              ? FontWeight.bold

                                              : FontWeight.normal,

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

                      const SizedBox(height: 14),



                      Container(

                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),

                        decoration: BoxDecoration(

                          color: AppColors.surface,

                          borderRadius: BorderRadius.circular(12),

                          border: Border.all(color: AppColors.glassBorder),

                        ),

                        child: Row(

                          mainAxisAlignment: MainAxisAlignment.spaceBetween,

                          children: [

                            Expanded(

                              child: Row(

                                children: [

                                  Icon(

                                    isPublicLink

                                        ? Icons.public_rounded

                                        : Icons.lock_outline_rounded,

                                    color: isPublicLink

                                        ? AppColors.primaryLight

                                        : AppColors.warningYellow,

                                    size: 20,

                                  ),

                                  const SizedBox(width: 10),

                                  Expanded(

                                    child: Column(

                                      crossAxisAlignment: CrossAxisAlignment.start,

                                      children: [

                                        Text(

                                          isPublicLink ? "Public Feed" : "Private Link",

                                          style: TextStyle(

                                            color: AppColors.textPrimary,

                                            fontWeight: FontWeight.bold,

                                            fontSize: 13.5,

                                          ),

                                        ),

                                        Text(

                                          isPublicLink

                                              ? "Visible to everyone on Home screen"

                                              : "Only visible in your private collection",

                                          maxLines: 1,

                                          overflow: TextOverflow.ellipsis,

                                          style: TextStyle(

                                            color: AppColors.textMuted,

                                            fontSize: 11,

                                          ),

                                        ),

                                      ],

                                    ),

                                  ),

                                ],

                              ),

                            ),

                            Switch(

                              value: isPublicLink,

                              activeThumbColor: AppColors.primaryLight,

                              onChanged: (val) {

                                setModalState(() => isPublicLink = val);

                              },

                            ),

                          ],

                        ),

                      ),

                      const SizedBox(height: 20),



                      PrimaryGradientButton(

                        text: "Add Link to Album",

                        icon: Icons.check_circle_rounded,

                        isLoading: isSaving,

                        onPressed: () async {

                          final rawUrl = urlController.text.trim();

                          if (rawUrl.isEmpty) return;



                          final parsedUrls = UrlExtractorService.extractAllUrlsFromText(rawUrl);

                          if (parsedUrls.length > 1) {

                            Navigator.pop(ctx);

                            final bulkResult = UrlExtractorService.createBulkResultFromUrls(

                              parsedUrls,

                              defaultTitle: _currentAlbum.title,

                            );

                            await BulkExtractDialog.show(

                              context,

                              result: bulkResult,

                              originalUrl: parsedUrls.first,

                              targetAlbum: _currentAlbum,

                            );

                            _refreshAlbumData();

                            return;

                          }



                          setModalState(() => isSaving = true);

                          final user = context.read<AuthProvider>().userModel;

                          final linkProvider = context.read<LinkProvider>();

                          final albumProvider = context.read<AlbumProvider>();

                          final messenger = ScaffoldMessenger.of(context);

                          final navigator = Navigator.of(ctx);



                          String finalTitle = titleController.text.trim();

                          if (finalTitle.isEmpty) {

                            finalTitle =

                                UrlExtractorService.extractTitleFromUrl(rawUrl);

                          }



                          final validPresets = AppConstants.categories.where((c) => c != "All").toList();

                          final finalCategory = validPresets.contains(selectedCategory)

                              ? selectedCategory

                              : (categoryController.text.trim().isNotEmpty

                                  ? categoryController.text.trim()

                                  : "General");



                          final newLink = LinkModel(

                            id: DateTime.now().millisecondsSinceEpoch.toString(),

                            userId: user.uid,

                            title: finalTitle,

                            originalUrl: rawUrl,

                            extractedMp4Url: extractedMp4Url,

                            thumbnailUrl: extractedThumbnail ?? '',

                            category: finalCategory,

                            createdAt: DateTime.now(),

                            isPublic: isPublicLink,

                            albumId: _currentAlbum.id,

                          );



                          final ok = await linkProvider.addLink(newLink);

                          if (ok) {

                            await albumProvider.addLinkToAlbum(

                                _currentAlbum.id, newLink.id);

                            _refreshAlbumData();

                          }



                          if (mounted) {

                            setModalState(() => isSaving = false);

                            navigator.pop();

                            messenger.showSnackBar(

                              SnackBar(

                                content: Text("Extracted link added to album!"),

                                backgroundColor: AppColors.primary,

                                behavior: SnackBarBehavior.floating,

                              ),

                            );

                          }

                        },

                      ),

                    ],

                  ],

                ),

              ),

            );

          },

        );

      },

    );

  }



  void _showDeleteAlbumOptionsDialog() {

    DeleteAlbumDialog.showOptions(

      context,

      album: _currentAlbum,

      onDeletedSuccess: () {

        if (mounted) {

          Navigator.pop(context); // Exit AlbumDetailScreen

        }

      },

    );

  }



  void _showManageAlbumBottomSheet() {

    bool isPublic = _currentAlbum.isPublic;

    bool isPaid = _currentAlbum.isPaid;

    bool is18Plus = ContentFilterUtil.albumHas18PlusContent(_currentAlbum, context.read<LinkProvider>().allRawLinks);

    bool isSaving = false;



    Map<String, double> existingTiers = Map<String, double>.from(_currentAlbum.tierPrices);

    if (existingTiers.isEmpty && _currentAlbum.price > 0) {

      final key = _currentAlbum.saleType == 'subscription' ? _currentAlbum.subscriptionDuration : 'lifetime';

      existingTiers[key] = _currentAlbum.price;

    }



    final lifetimeCtrl = TextEditingController(text: (existingTiers['lifetime'] ?? 499.0).toInt().toString());

    final oneDayCtrl = TextEditingController(text: (existingTiers['1_day'] ?? 29.0).toInt().toString());

    final sevenDayCtrl = TextEditingController(text: (existingTiers['7_days'] ?? 99.0).toInt().toString());

    final oneMonthCtrl = TextEditingController(text: (existingTiers['1_month'] ?? 199.0).toInt().toString());

    final oneYearCtrl = TextEditingController(text: (existingTiers['1_year'] ?? 599.0).toInt().toString());



    bool lifetimeEnabled = existingTiers.containsKey('lifetime') || existingTiers.isEmpty;

    bool oneDayEnabled = existingTiers.containsKey('1_day');

    bool sevenDayEnabled = existingTiers.containsKey('7_days');

    bool oneMonthEnabled = existingTiers.containsKey('1_month');

    bool oneYearEnabled = existingTiers.containsKey('1_year');



    showModalBottomSheet(

      context: context,

      isScrollControlled: true,

      backgroundColor: AppColors.cardBg,

      shape: const RoundedRectangleBorder(

        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),

      ),

      builder: (ctx) {

        return StatefulBuilder(

          builder: (modalCtx, setModalState) {

            return Padding(

              padding: EdgeInsets.only(

                bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,

                top: 16,

                left: 20,

                right: 20,

              ),

              child: SingleChildScrollView(

                child: Column(

                  mainAxisSize: MainAxisSize.min,

                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [

                    // Handle Bar

                    Center(

                      child: Container(

                        width: 40,

                        height: 4,

                        margin: const EdgeInsets.only(bottom: 16),

                        decoration: BoxDecoration(

                          color: AppColors.glassBorder,

                          borderRadius: BorderRadius.circular(2),

                        ),

                      ),

                    ),



                    // Header

                    Row(

                      children: [

                        Container(

                          padding: const EdgeInsets.all(10),

                          decoration: BoxDecoration(

                            color: AppColors.primary.withValues(alpha: 0.15),

                            shape: BoxShape.circle,

                          ),

                          child: Icon(Icons.tune_rounded, color: AppColors.primaryLight, size: 22),

                        ),

                        const SizedBox(width: 12),

                        Expanded(

                          child: Column(

                            crossAxisAlignment: CrossAxisAlignment.start,

                            children: [

                              Text(

                                "Manage Album Settings",

                                style: TextStyle(

                                  color: AppColors.textPrimary,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 17,

                                ),

                              ),

                              Text(

                                _currentAlbum.title,

                                maxLines: 1,

                                overflow: TextOverflow.ellipsis,

                                style: TextStyle(color: AppColors.textMuted, fontSize: 12),

                              ),

                            ],

                          ),

                        ),

                      ],

                    ),

                    const SizedBox(height: 16),

                    Divider(color: AppColors.glassBorder),

                    const SizedBox(height: 12),



                    // ── 0. EDIT TITLE, COVER & DESCRIPTION OPTION ──────────

                    InkWell(

                      onTap: () {

                        Navigator.pop(ctx);

                        _showEditDialog();

                      },

                      borderRadius: BorderRadius.circular(14),

                      child: Container(

                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),

                        decoration: BoxDecoration(

                          color: AppColors.primary.withValues(alpha: 0.15),

                          borderRadius: BorderRadius.circular(14),

                          border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.5)),

                        ),

                        child: Row(

                          children: [

                            Icon(Icons.edit_note_rounded, color: AppColors.primaryLight, size: 22),

                            SizedBox(width: 12),

                            Expanded(

                              child: Column(

                                crossAxisAlignment: CrossAxisAlignment.start,

                                children: [

                                  Text(

                                    "Edit Title, Cover Image & Details",

                                    style: TextStyle(

                                      color: AppColors.textPrimary,

                                      fontWeight: FontWeight.bold,

                                      fontSize: 14,

                                    ),

                                  ),

                                  SizedBox(height: 2),

                                  Text(

                                    "Change collection name, thumbnail cover or description",

                                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),

                                  ),

                                ],

                              ),

                            ),

                            Icon(Icons.chevron_right_rounded, color: AppColors.primaryLight, size: 20),

                          ],

                        ),

                      ),

                    ),

                    const SizedBox(height: 12),



                    // ── 1. PUBLIC / PRIVATE SWITCH ────────────────────────

                    Container(

                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),

                      decoration: BoxDecoration(

                        color: AppColors.background,

                        borderRadius: BorderRadius.circular(14),

                        border: Border.all(color: AppColors.glassBorder),

                      ),

                      child: Row(

                        mainAxisAlignment: MainAxisAlignment.spaceBetween,

                        children: [

                          Row(

                            children: [

                              Icon(

                                isPublic ? Icons.public_rounded : Icons.lock_rounded,

                                color: isPublic ? AppColors.primaryLight : Colors.purpleAccent,

                                size: 20,

                              ),

                              const SizedBox(width: 12),

                              Column(

                                crossAxisAlignment: CrossAxisAlignment.start,

                                children: [

                                  Text(

                                    isPublic ? "Public Collection" : "Private Collection",

                                    style: TextStyle(

                                      color: AppColors.textPrimary,

                                      fontWeight: FontWeight.bold,

                                      fontSize: 14,

                                    ),

                                  ),

                                  Text(

                                    isPublic

                                        ? "Visible in Search & Explore Feed"

                                        : "Only visible to you in your library",

                                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),

                                  ),

                                ],

                              ),

                            ],

                          ),

                          Switch(

                            value: isPublic,

                            activeThumbColor: AppColors.primaryLight,

                            onChanged: (val) {

                              setModalState(() {

                                isPublic = val;

                                if (!isPublic) {

                                  isPaid = false; // Cannot be paid if private

                                }

                              });

                            },

                          ),

                        ],

                      ),

                    ),

                    const SizedBox(height: 12),



                    // ── 2. PUT ON SALE SWITCH (Only if Public) ────────────

                    Container(

                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),

                      decoration: BoxDecoration(

                        color: AppColors.background,

                        borderRadius: BorderRadius.circular(14),

                        border: Border.all(

                          color: isPaid ? Colors.amber.withValues(alpha: 0.6) : AppColors.glassBorder,

                        ),

                      ),

                      child: Column(

                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [

                          Row(

                            mainAxisAlignment: MainAxisAlignment.spaceBetween,

                            children: [

                              Row(

                                children: [

                                  Icon(

                                    Icons.monetization_on_rounded,

                                    color: isPublic ? Colors.amber : AppColors.textMuted,

                                    size: 20,

                                  ),

                                  const SizedBox(width: 12),

                                  Column(

                                    crossAxisAlignment: CrossAxisAlignment.start,

                                    children: [

                                      Text(

                                        "Put Collection On Sale",

                                        style: TextStyle(

                                          color: isPublic ? AppColors.textPrimary : AppColors.textMuted,

                                          fontWeight: FontWeight.bold,

                                          fontSize: 14,

                                        ),

                                      ),

                                      Text(

                                        isPublic

                                            ? "Monetize & charge users for access"

                                            : "Must enable Public first to monetize",

                                        style: TextStyle(color: AppColors.textMuted, fontSize: 11),

                                      ),

                                    ],

                                  ),

                                ],

                              ),

                              Switch(

                                value: isPaid,

                                activeThumbColor: Colors.amber,

                                onChanged: isPublic

                                    ? (val) {

                                        setModalState(() {

                                          isPaid = val;

                                        });

                                      }

                                    : null,

                              ),

                            ],

                          ),



                          // ── Multi-Tier Pricing Plans (If Sale is ON) ──────────

                          if (isPaid && isPublic) ...[

                            _buildMultiTierPricingSection(

                              context: context,

                              setModalState: setModalState,

                              lifetimeCtrl: lifetimeCtrl,

                              oneDayCtrl: oneDayCtrl,

                              sevenDayCtrl: sevenDayCtrl,

                              oneMonthCtrl: oneMonthCtrl,

                              oneYearCtrl: oneYearCtrl,

                              lifetimeEnabled: lifetimeEnabled,

                              oneDayEnabled: oneDayEnabled,

                              sevenDayEnabled: sevenDayEnabled,

                              oneMonthEnabled: oneMonthEnabled,

                              oneYearEnabled: oneYearEnabled,

                              onToggleTier: (key, val) {

                                setModalState(() {

                                  if (key == 'lifetime') lifetimeEnabled = val;

                                  if (key == '1_day') oneDayEnabled = val;

                                  if (key == '7_days') sevenDayEnabled = val;

                                  if (key == '1_month') oneMonthEnabled = val;

                                  if (key == '1_year') oneYearEnabled = val;

                                });

                              },

                            ),

                          ],

                        ],

                      ),

                    ),

                    const SizedBox(height: 12),



                    // ── 18+ Adult Content Tag Switch ───────────────────────

                    Container(

                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),

                      decoration: BoxDecoration(

                        color: AppColors.cardBg,

                        borderRadius: BorderRadius.circular(12),

                        border: Border.all(color: is18Plus ? Colors.amber : AppColors.glassBorder),

                      ),

                      child: SwitchListTile(

                        value: is18Plus,

                        activeThumbColor: Colors.amber,

                        title: Row(

                          children: [

                            Icon(Icons.explicit_rounded, color: Colors.amber, size: 20),

                            SizedBox(width: 8),

                            Expanded(

                              child: Text(

                                "Mark as 18+ / Adult Collection",

                                style: TextStyle(

                                  color: AppColors.textPrimary,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 13.5,

                                ),

                              ),

                            ),

                          ],

                        ),

                        subtitle: Text(

                          "Tag this album as adult content so it hides when 18+ filter is active.",

                          style: TextStyle(color: AppColors.textMuted, fontSize: 11),

                        ),

                        onChanged: (val) {

                          setModalState(() => is18Plus = val);

                        },

                      ),

                    ),

                    const SizedBox(height: 16),



                    // ── 3. SAVE CHANGES BUTTON ───────────────────────────

                    SizedBox(

                      width: double.infinity,

                      height: 48,

                      child: ElevatedButton.icon(

                        onPressed: isSaving

                            ? null

                            : () async {

                                setModalState(() => isSaving = true);

                                String desc = _currentAlbum.description;

                                if (is18Plus && !desc.contains('[18+]')) {

                                  desc = '$desc [18+]'.trim();

                                } else if (!is18Plus && desc.contains('[18+]')) {

                                  desc = desc.replaceAll('[18+]', '').trim();

                                }



                                final Map<String, double> updatedTiers = {};

                                if (isPublic && isPaid) {

                                  if (lifetimeEnabled) {

                                    final v = double.tryParse(lifetimeCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['lifetime'] = v;

                                  }

                                  if (oneDayEnabled) {

                                    final v = double.tryParse(oneDayCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['1_day'] = v;

                                  }

                                  if (sevenDayEnabled) {

                                    final v = double.tryParse(sevenDayCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['7_days'] = v;

                                  }

                                  if (oneMonthEnabled) {

                                    final v = double.tryParse(oneMonthCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['1_month'] = v;

                                  }

                                  if (oneYearEnabled) {

                                    final v = double.tryParse(oneYearCtrl.text.trim());

                                    if (v != null && v > 0) updatedTiers['1_year'] = v;

                                  }

                                }

                                final double lowestPrice = updatedTiers.isEmpty ? 0.0 : updatedTiers.values.reduce((a, b) => a < b ? a : b);



                                final updated = _currentAlbum.copyWith(

                                  description: desc,

                                  isPublic: isPublic,

                                  isPaid: isPublic ? isPaid : false,

                                  price: (isPublic && isPaid) ? lowestPrice : 0.0,

                                  saleType: updatedTiers.length == 1 && updatedTiers.containsKey('lifetime') ? 'lifetime' : 'multi',

                                  subscriptionDuration: '1_month',

                                  tierPrices: updatedTiers,

                                );



                                await context.read<AlbumProvider>().updateAlbum(updated);

                                if (modalCtx.mounted) {

                                  Navigator.pop(modalCtx);

                                }

                                if (mounted) {

                                  setState(() {

                                    _currentAlbum = updated;

                                  });

                                  ScaffoldMessenger.of(context).showSnackBar(

                                    SnackBar(

                                      content: Text("Album settings saved successfully!"),

                                      backgroundColor: AppColors.primary,

                                      behavior: SnackBarBehavior.floating,

                                    ),

                                  );

                                }

                              },

                        icon: isSaving

                            ? const SizedBox(

                                width: 18,

                                height: 18,

                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),

                              )

                            : const Icon(Icons.check_circle_rounded, color: Colors.white),

                        label: Text(

                          isSaving ? "Saving..." : "Save Settings",

                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),

                        ),

                        style: ElevatedButton.styleFrom(

                          backgroundColor: AppColors.primary,

                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),

                        ),

                      ),

                    ),

                    const SizedBox(height: 12),



                    // ── 3.5. SEQUENCE & REORDER ITEMS BUTTON ─────────────

                    SizedBox(

                      width: double.infinity,

                      height: 46,

                      child: OutlinedButton.icon(

                        onPressed: () async {

                          Navigator.pop(modalCtx);

                          final subAlbums = await _subAlbumsFuture;

                          final links = await _fetchLinksFuture;

                          if (mounted) {

                            ReorderAlbumItemsSheet.show(

                              context,

                              album: _currentAlbum,

                              subAlbums: subAlbums,

                              albumLinks: links,

                              onOrderUpdated: _refreshAlbumData,

                            );

                          }

                        },

                        icon: Icon(Icons.swap_vert_rounded, color: AppColors.primaryLight, size: 20),

                        label: Text(

                          "Sequence & Rearrange Order 🔀",

                          style: TextStyle(color: AppColors.primaryLight, fontWeight: FontWeight.bold),

                        ),

                        style: OutlinedButton.styleFrom(

                          side: BorderSide(color: AppColors.primaryLight, width: 1.2),

                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),

                        ),

                      ),

                    ),

                    const SizedBox(height: 12),



                    // ── 4. DELETE ALBUM BUTTON ───────────────────────────

                    SizedBox(

                      width: double.infinity,

                      height: 44,

                      child: OutlinedButton.icon(

                        onPressed: () {

                          Navigator.pop(modalCtx);

                          _showDeleteAlbumOptionsDialog();

                        },

                        icon: const Icon(Icons.delete_forever_rounded, color: Colors.redAccent, size: 20),

                        label: const Text(

                          "Delete Collection Options",

                          style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold),

                        ),

                        style: OutlinedButton.styleFrom(

                          side: const BorderSide(color: Colors.redAccent),

                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),

                        ),

                      ),

                    ),

                  ],

                ),

              ),

            );

          },

        );

      },

    );

  }



  @override

  Widget build(BuildContext context) {

    final linkProvider = context.watch<LinkProvider>();

    final currentUserId = context.watch<AuthProvider>().userModel.uid;

    final isOwner = _currentAlbum.userId == currentUserId;

    final albumProvider = context.watch<AlbumProvider>();

    final isUnlocked = albumProvider.isAlbumUnlocked(_currentAlbum, currentUserId);



    if (!ContentFilterUtil.isAlbumVisible(_currentAlbum, linkProvider.allRawLinks, isPublicContext: _currentAlbum.isPublic && !isOwner, currentUserId: currentUserId, allAlbums: albumProvider.accessibleAlbums)) {



      return Scaffold(

        backgroundColor: AppColors.background,

        appBar: AppBar(

          title: const Text("Album Restricted"),

          backgroundColor: AppColors.surface,

          elevation: 0,

        ),

        body: Center(

          child: Padding(

            padding: EdgeInsets.all(24),

            child: Column(

              mainAxisAlignment: MainAxisAlignment.center,

              children: [

                Icon(Icons.explicit_rounded, size: 64, color: Colors.amber),

                SizedBox(height: 16),

                Text(

                  "18+ Album Hidden",

                  style: TextStyle(

                    color: AppColors.textPrimary,

                    fontWeight: FontWeight.bold,

                    fontSize: 18,

                  ),

                ),

                SizedBox(height: 8),

                Text(

                  "This album contains 18+ content and is hidden by your current content filter settings.",

                  style: TextStyle(color: AppColors.textMuted, fontSize: 13),

                  textAlign: TextAlign.center,

                ),

              ],

            ),

          ),

        ),

      );

    }



    // Combine all user and public links, then filter by albumId or linkIds

    final Set<String> seen = {};

    final List<LinkModel> allLinks = [

      ...linkProvider.savedLinks,

      ...linkProvider.uploadedLinks,

      ...linkProvider.publicLinks,

    ];



    final List<LinkModel> albumLinks = [];

    for (final l in allLinks) {

      if (!seen.contains(l.id)) {

        if (l.albumId == _currentAlbum.id || _currentAlbum.linkIds.contains(l.id)) {

          seen.add(l.id);

          albumLinks.add(l);

        }

      }

    }



    final bool isBookmarked = _currentAlbum.isSavedBy(currentUserId);



    return Scaffold(

      backgroundColor: AppColors.background,

      appBar: AppBar(

        title: Text(_currentAlbum.title),

        actions: [

          IconButton(

            icon: Icon(

              isBookmarked

                  ? Icons.bookmark_rounded

                  : Icons.bookmark_outline_rounded,

              color: isBookmarked

                  ? AppColors.primaryLight

                  : AppColors.textMuted,

            ),

            tooltip: isBookmarked ? "Remove Bookmark" : "Bookmark Album",

            onPressed: () async {

              if (currentUserId.isEmpty) return;

              final albumProvider = context.read<AlbumProvider>();

              final messenger = ScaffoldMessenger.of(context);

              await albumProvider.toggleBookmarkAlbum(

                  currentUserId, _currentAlbum);

              final updated = albumProvider.getAlbumById(_currentAlbum.id);

              if (updated != null && mounted) {

                setState(() => _currentAlbum = updated);

                messenger.showSnackBar(

                  SnackBar(

                    content: Text(

                      isBookmarked

                          ? "Removed from Bookmarked Albums"

                          : "Saved to Bookmarked Albums!",

                    ),

                    backgroundColor:

                        isBookmarked ? AppColors.textMuted : AppColors.primary,

                    behavior: SnackBarBehavior.floating,

                    duration: const Duration(seconds: 2),

                  ),

                );

              }

            },

          ),

          if (isOwner) ...[

            IconButton(

              icon: Icon(Icons.swap_vert_rounded, color: AppColors.primaryLight),

              tooltip: "Sequence Album Items",

              onPressed: () async {

                final subAlbums = await _subAlbumsFuture;

                final links = await _fetchLinksFuture;

                if (!mounted || !context.mounted) return;

                ReorderAlbumItemsSheet.show(

                  context,

                  album: _currentAlbum,

                  subAlbums: subAlbums,

                  albumLinks: links,

                  onOrderUpdated: _refreshAlbumData,

                );

              },

            ),

            IconButton(

              icon: Icon(Icons.tune_rounded, color: AppColors.textPrimary),

              tooltip: "Manage Album Settings",

              onPressed: _showManageAlbumBottomSheet,

            ),

          ],

          const SizedBox(width: 8),

        ],

      ),

      floatingActionButton: null,

      body: FutureBuilder<List<LinkModel>>(

        future: _fetchLinksFuture,

        builder: (context, snapshot) {

          final albumProvider = context.watch<AlbumProvider>();

          final cachedAlbumLinks = albumProvider.getCachedLinks(_currentAlbum.id) ?? [];



          final localLinks = [

            ...linkProvider.savedLinks,

            ...linkProvider.uploadedLinks,

            ...linkProvider.publicLinks,

            ...cachedAlbumLinks,

          ].where((l) => l.albumId == _currentAlbum.id || _currentAlbum.linkIds.contains(l.id)).toList();



          final bool isMediaLoading = snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData && localLinks.isEmpty;

          final fetchedAlbumLinks = snapshot.data ?? [];



          final Map<String, LinkModel> liveLinkMap = {

            for (final l in [

              ...linkProvider.uploadedLinks,

              ...linkProvider.savedLinks,

              ...linkProvider.publicLinks,

              ...linkProvider.watchHistoryLinks,

              ...cachedAlbumLinks,

            ])

              l.id: l

          };



          final List<LinkModel> rawSourceLinks = fetchedAlbumLinks.isNotEmpty

              ? fetchedAlbumLinks

              : (cachedAlbumLinks.isNotEmpty ? cachedAlbumLinks : localLinks);



          final Set<String> seen = {};

          final List<LinkModel> albumLinks = [];



          for (final raw in rawSourceLinks) {

            if (linkProvider.isLinkDeleted(raw.id) || _deletedLinkIdsLocally.contains(raw.id)) continue;

            if (raw.albumId == _currentAlbum.id || _currentAlbum.linkIds.contains(raw.id)) {

              if (!seen.contains(raw.id)) {

                seen.add(raw.id);

                albumLinks.add(liveLinkMap[raw.id] ?? raw);

              }

            }

          }



          for (final local in localLinks) {

            if (linkProvider.isLinkDeleted(local.id) || _deletedLinkIdsLocally.contains(local.id)) continue;

            if (local.albumId == _currentAlbum.id || _currentAlbum.linkIds.contains(local.id)) {

              if (!seen.contains(local.id)) {

                seen.add(local.id);

                albumLinks.add(liveLinkMap[local.id] ?? local);

              }

            }

          }



          return SafeArea(

            child: CustomScrollView(

              scrollCacheExtent: const ScrollCacheExtent.pixels(1200.0),

              key: const PageStorageKey('album_detail_scroll_view'),

              controller: _scrollController,

              physics: const BouncingScrollPhysics(),

              slivers: [

            // ── 1. Ultra-Modern Full-Thumbnail Backdrop Header Card ────────────────

            SliverToBoxAdapter(

              child: Builder(

                builder: (context) {

                  final coverUrl = _currentAlbum.getEffectiveCoverUrl(albumLinks);



                  return Container(

                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),

                    decoration: BoxDecoration(

                      color: AppColors.surface,

                      borderRadius: BorderRadius.circular(24),

                      border: Border.all(

                        color: _currentAlbum.isPaid

                            ? Colors.amber.withValues(alpha: 0.85)

                            : AppColors.primaryLight.withValues(alpha: 0.65),

                        width: 1.5,

                      ),

                      boxShadow: [

                        BoxShadow(

                          color: Colors.black.withValues(alpha: 0.5),

                          blurRadius: 20,

                          spreadRadius: 1,

                          offset: const Offset(0, 8),

                        ),

                      ],

                    ),

                    child: ClipRRect(

                      borderRadius: BorderRadius.circular(22.5),

                      child: Stack(

                      children: [

                        // ── 1. FULL THUMBNAIL BACKDROP (Covers Entire Top Card!) ──

                        Positioned.fill(

                          child: coverUrl.isNotEmpty

                              ? FastNetworkImage(

                                  imageUrl: coverUrl,

                                  fit: BoxFit.cover,

                                  memCacheWidth: 800,

                                )

                              : Container(

                                  decoration: BoxDecoration(

                                    gradient: LinearGradient(

                                      colors: [AppColors.primary, AppColors.primaryLight],

                                      begin: Alignment.topLeft,

                                      end: Alignment.bottomRight,

                                    ),

                                  ),

                                  child: const Center(

                                    child: Icon(

                                      Icons.folder_special_rounded,

                                      color: Colors.white24,

                                      size: 100,

                                    ),

                                  ),

                                ),

                        ),



                        // ── 2. ELEGANT DARK GRADIENT OVERLAY FOR CRISP READABILITY ──

                        Positioned.fill(

                          child: Container(

                            decoration: BoxDecoration(

                              gradient: LinearGradient(

                                colors: [

                                  Colors.black.withValues(alpha: 0.45),

                                  Colors.black.withValues(alpha: 0.78),

                                  Colors.black.withValues(alpha: 0.92),

                                ],

                                begin: Alignment.topCenter,

                                end: Alignment.bottomCenter,

                              ),

                            ),

                          ),

                        ),



                        // ── 3. CARD CONTENT (Badges, Title, Creator, Metrics & Actions) ──

                        Padding(

                          padding: const EdgeInsets.all(16),

                          child: Column(

                            crossAxisAlignment: CrossAxisAlignment.start,

                            children: [

                              // Top Badges & Owner Action Button Row

                              Row(

                                mainAxisAlignment: MainAxisAlignment.spaceBetween,

                                children: [

                                  // Badges: Public/Private & Paid/Free Access

                                  Row(

                                    children: [

                                      // 1. Privacy Badge (Public vs Private)

                                      Container(

                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),

                                        decoration: BoxDecoration(

                                          color: Colors.black.withValues(alpha: 0.6),

                                          borderRadius: BorderRadius.circular(20),

                                          border: Border.all(

                                            color: _currentAlbum.isPublic

                                                ? AppColors.primaryLight.withValues(alpha: 0.7)

                                                : AppColors.warningYellow.withValues(alpha: 0.7),

                                            width: 1,

                                          ),

                                        ),

                                        child: Row(

                                          mainAxisSize: MainAxisSize.min,

                                          children: [

                                            Icon(

                                              _currentAlbum.isPublic ? Icons.public_rounded : Icons.lock_outline_rounded,

                                              size: 12,

                                              color: _currentAlbum.isPublic ? AppColors.primaryLight : AppColors.warningYellow,

                                            ),

                                            const SizedBox(width: 5),

                                            Text(

                                              _currentAlbum.isPublic ? "Public" : "Private",

                                              style: TextStyle(

                                                color: _currentAlbum.isPublic ? AppColors.primaryLight : AppColors.warningYellow,

                                                fontSize: 11,

                                                fontWeight: FontWeight.bold,

                                              ),

                                            ),

                                          ],

                                        ),

                                      ),

                                      // 2. Free Access / Paid Sale Badge (Free Access ONLY shown if isPublic == true!)

                                      if (_currentAlbum.isPaid || _currentAlbum.isPublic) ...[

                                        const SizedBox(width: 8),

                                        Container(

                                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),

                                          decoration: BoxDecoration(

                                            color: Colors.black.withValues(alpha: 0.6),

                                            borderRadius: BorderRadius.circular(20),

                                            border: Border.all(

                                              color: (isOwner || !_currentAlbum.isPaid || isUnlocked)

                                                  ? AppColors.successGreen.withValues(alpha: 0.7)

                                                  : Colors.amber.withValues(alpha: 0.8),

                                              width: 1,

                                            ),

                                          ),

                                          child: Row(

                                            mainAxisSize: MainAxisSize.min,

                                            children: [

                                              Icon(

                                                isOwner

                                                    ? Icons.verified_user_rounded

                                                    : (!_currentAlbum.isPaid || isUnlocked)

                                                        ? Icons.check_circle_rounded

                                                        : Icons.workspace_premium_rounded,

                                                size: 12,

                                                color: (isOwner || !_currentAlbum.isPaid || isUnlocked)

                                                    ? AppColors.successGreen

                                                    : Colors.amber,

                                              ),

                                              const SizedBox(width: 5),

                                              Text(

                                                isOwner

                                                    ? "Owner"

                                                    : !_currentAlbum.isPaid

                                                        ? "Free Access"

                                                        : isUnlocked

                                                            ? "Unlocked"

                                                            : "₹${_currentAlbum.price.toStringAsFixed(0)} Premium",

                                                style: TextStyle(

                                                  color: (isOwner || !_currentAlbum.isPaid || isUnlocked)

                                                      ? AppColors.successGreen

                                                      : Colors.amber,

                                                  fontSize: 11,

                                                  fontWeight: FontWeight.bold,

                                                ),

                                              ),

                                            ],

                                          ),

                                        ),

                                      ],

                                    ],

                                  ),



                                  // Owner Action Button: Convert to Sale / Edit Cover

                                  if (isOwner)

                                    Row(

                                      children: [

                                        // "Put On Sale" / "Edit Sale" Converter Button for Admin/Owner

                                        GestureDetector(

                                          onTap: _showConvertOnSaleDialog,

                                          child: Container(

                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),

                                            decoration: BoxDecoration(

                                              gradient: const LinearGradient(

                                                colors: [Colors.amber, Color(0xFFF59E0B)],

                                                begin: Alignment.topLeft,

                                                end: Alignment.bottomRight,

                                              ),

                                              borderRadius: BorderRadius.circular(20),

                                              boxShadow: [

                                                BoxShadow(

                                                  color: Colors.amber.withValues(alpha: 0.35),

                                                  blurRadius: 10,

                                                  offset: const Offset(0, 2),

                                                ),

                                              ],

                                            ),

                                            child: Row(

                                              mainAxisSize: MainAxisSize.min,

                                              children: [

                                                const Icon(Icons.monetization_on_rounded, color: Colors.black87, size: 13),

                                                const SizedBox(width: 5),

                                                Text(

                                                  _currentAlbum.isPaid

                                                      ? "Sale: ₹${_currentAlbum.price.toInt()}"

                                                      : "Put On Sale",

                                                  style: const TextStyle(

                                                    color: Colors.black87,

                                                    fontSize: 11.5,

                                                    fontWeight: FontWeight.w800,

                                                  ),

                                                ),

                                              ],

                                            ),

                                          ),

                                        ),

                                      ],

                                    ),

                                ],

                              ),

                              const SizedBox(height: 16),



                              // Album Title

                              Text(

                                _currentAlbum.title,

                                maxLines: 1,

                                overflow: TextOverflow.ellipsis,

                                style: const TextStyle(

                                  color: Colors.white,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 22,

                                  height: 1.25,

                                  letterSpacing: 0.2,

                                  shadows: [

                                    Shadow(

                                      color: Colors.black54,

                                      blurRadius: 8,

                                      offset: Offset(0, 2),

                                    ),

                                  ],

                                ),

                              ),



                              // Creator Info Pill with Profile Avatar

                              if (_currentAlbum.userName.isNotEmpty) ...[

                                const SizedBox(height: 8),

                                Row(

                                  children: [

                                    GestureDetector(

                                      onTap: () {

                                        PublicProfileScreen.open(

                                          context,

                                          userId: _currentAlbum.userId,

                                          userName: _currentAlbum.userName,

                                          userAvatar: _currentAlbum.userAvatar,

                                        );

                                      },

                                      child: Container(

                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),

                                        decoration: BoxDecoration(

                                          color: Colors.black.withValues(alpha: 0.55),

                                          borderRadius: BorderRadius.circular(20),

                                          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),

                                        ),

                                        child: Row(

                                          mainAxisSize: MainAxisSize.min,

                                          children: [

                                            CircleAvatar(

                                              radius: 9,

                                              backgroundColor: AppColors.primaryLight,

                                              backgroundImage: _currentAlbum.userAvatar.isNotEmpty

                                                  ? CachedNetworkImageProvider(_currentAlbum.userAvatar)

                                                  : null,

                                              onBackgroundImageError: _currentAlbum.userAvatar.isNotEmpty ? (_, _) {} : null,

                                              child: _currentAlbum.userAvatar.isEmpty

                                                  ? Text(

                                                      _currentAlbum.userName.isNotEmpty

                                                          ? _currentAlbum.userName[0].toUpperCase()

                                                          : 'U',

                                                      style: const TextStyle(

                                                        color: Colors.white,

                                                        fontSize: 8.5,

                                                        fontWeight: FontWeight.bold,

                                                      ),

                                                    )

                                                  : null,

                                            ),

                                            const SizedBox(width: 6),

                                            Text(

                                              "by ${_currentAlbum.userName}",

                                              style: const TextStyle(

                                                color: Colors.white,

                                                fontSize: 11.5,

                                                fontWeight: FontWeight.w600,

                                              ),

                                            ),

                                          ],

                                        ),

                                      ),

                                    ),

                                  ],

                                ),

                              ],

                              const SizedBox(height: 16),



                              // 3-Column Glassmorphic Metrics Counter Cards

                              Builder(

                                builder: (context) {

                                  final int displayVideos = albumLinks.where((l) => !l.isImage).length;

                                  final int displayPhotos = albumLinks.where((l) => l.isImage).length;

                                  final directSubs = albumProvider.getSubAlbums(_currentAlbum.id);

                                  final int subCount = directSubs.isNotEmpty

                                      ? directSubs.length

                                      : (_currentAlbum.subAlbumIds.isNotEmpty

                                          ? _currentAlbum.subAlbumIds.length

                                          : (_currentAlbum.subAlbumCount > 0 ? _currentAlbum.subAlbumCount : 0));



                                  final bool isCounterLoading = snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData && localLinks.isEmpty;



                                  return Row(

                                    children: [

                                      // Metric 1: Videos Count (Self + Sub-Albums)

                                      Expanded(

                                        child: Container(

                                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),

                                          decoration: BoxDecoration(

                                            color: Colors.black.withValues(alpha: 0.45),

                                            borderRadius: BorderRadius.circular(16),

                                            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),

                                          ),

                                          child: Column(

                                            children: [

                                              Container(

                                                padding: const EdgeInsets.all(6),

                                                decoration: BoxDecoration(

                                                  color: AppColors.primary.withValues(alpha: 0.2),

                                                  shape: BoxShape.circle,

                                                ),

                                                child: Icon(Icons.video_library_rounded, color: AppColors.primaryLight, size: 16),

                                              ),

                                              const SizedBox(height: 6),

                                              isCounterLoading

                                                  ? const ShimmerBox(width: 50, height: 14, borderRadius: 6)

                                                  : Text(

                                                      "$displayVideos Videos",

                                                      style: const TextStyle(

                                                        color: Colors.white,

                                                        fontSize: 12,

                                                        fontWeight: FontWeight.bold,

                                                      ),

                                                    ),

                                            ],

                                          ),

                                        ),

                                      ),

                                      const SizedBox(width: 8),



                                      // Metric 2: Photos Count (Self + Sub-Albums)

                                      Expanded(

                                        child: Container(

                                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),

                                          decoration: BoxDecoration(

                                            color: Colors.black.withValues(alpha: 0.45),

                                            borderRadius: BorderRadius.circular(16),

                                            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),

                                          ),

                                          child: Column(

                                            children: [

                                              Container(

                                                padding: const EdgeInsets.all(6),

                                                decoration: BoxDecoration(

                                                  color: AppColors.successGreen.withValues(alpha: 0.2),

                                                  shape: BoxShape.circle,

                                                ),

                                                child: Icon(Icons.photo_library_rounded, color: AppColors.successGreen, size: 16),

                                              ),

                                              const SizedBox(height: 6),

                                              isCounterLoading

                                                  ? const ShimmerBox(width: 50, height: 14, borderRadius: 6)

                                                  : Text(

                                                      "$displayPhotos Photos",

                                                      style: const TextStyle(

                                                        color: Colors.white,

                                                        fontSize: 12,

                                                        fontWeight: FontWeight.bold,

                                                      ),

                                                    ),

                                            ],

                                          ),

                                        ),

                                      ),

                                      const SizedBox(width: 8),



                                      // Metric 3: Sub-Albums Count (Replaced Price Card)

                                      Expanded(

                                        child: Container(

                                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),

                                          decoration: BoxDecoration(

                                            color: Colors.black.withValues(alpha: 0.45),

                                            borderRadius: BorderRadius.circular(16),

                                            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),

                                          ),

                                          child: Column(

                                            children: [

                                              Container(

                                                padding: const EdgeInsets.all(6),

                                                decoration: BoxDecoration(

                                                  color: Colors.amber.withValues(alpha: 0.2),

                                                  shape: BoxShape.circle,

                                                ),

                                                child: const Icon(Icons.folder_copy_rounded, color: Colors.amber, size: 16),

                                              ),

                                              const SizedBox(height: 6),

                                              isCounterLoading

                                                  ? const ShimmerBox(width: 50, height: 14, borderRadius: 6)

                                                  : Text(

                                                      "$subCount Folders",

                                                      style: const TextStyle(

                                                        color: Colors.amber,

                                                        fontSize: 12,

                                                        fontWeight: FontWeight.bold,

                                                      ),

                                                      maxLines: 1,

                                                      overflow: TextOverflow.ellipsis,

                                                    ),

                                            ],

                                          ),

                                        ),

                                      ),

                                    ],

                                  );

                                },

                              ),



                              // Album Description Box

                              Builder(

                                builder: (context) {

                                  final cleanDesc = _currentAlbum.description.replaceAll('[18+]', '').trim();

                                  if (cleanDesc.isEmpty) return const SizedBox.shrink();



                                  return Column(

                                    mainAxisSize: MainAxisSize.min,

                                    children: [

                                      const SizedBox(height: 12),

                                      Container(

                                        width: double.infinity,

                                        padding: const EdgeInsets.all(12),

                                        decoration: BoxDecoration(

                                          color: Colors.black.withValues(alpha: 0.45),

                                          borderRadius: BorderRadius.circular(12),

                                          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),

                                        ),

                                        child: Row(

                                          crossAxisAlignment: CrossAxisAlignment.start,

                                          children: [

                                            const Icon(Icons.notes_rounded, color: Colors.white70, size: 16),

                                            const SizedBox(width: 8),

                                            Expanded(

                                              child: Text(

                                                cleanDesc,

                                                style: const TextStyle(

                                                  color: Colors.white70,

                                                  fontSize: 12.5,

                                                  height: 1.35,

                                                ),

                                              ),

                                            ),

                                          ],

                                        ),

                                      ),

                                    ],

                                  );

                                },

                              ),



                              // Action Buttons Bar

                              if (isOwner || (!isUnlocked && _currentAlbum.isPaid)) ...[

                                const SizedBox(height: 16),

                                Row(

                                  children: [

                                    if (isOwner) ...[

                                      Expanded(

                                        child: Container(

                                          decoration: BoxDecoration(

                                            gradient: LinearGradient(

                                              colors: [AppColors.primary, AppColors.primaryLight],

                                              begin: Alignment.topLeft,

                                              end: Alignment.bottomRight,

                                            ),

                                            borderRadius: BorderRadius.circular(16),

                                            boxShadow: [

                                              BoxShadow(

                                                color: AppColors.primary.withValues(alpha: 0.35),

                                                blurRadius: 10,

                                                offset: const Offset(0, 3),

                                              ),

                                            ],

                                          ),

                                          child: Material(

                                            color: Colors.transparent,

                                            child: InkWell(

                                              onTap: _showAddLinksOptionSheet,

                                              borderRadius: BorderRadius.circular(16),

                                              child: const Padding(

                                                padding: EdgeInsets.symmetric(vertical: 12),

                                                child: Row(

                                                  mainAxisAlignment: MainAxisAlignment.center,

                                                  children: [

                                                    Icon(Icons.add_rounded, color: Colors.white, size: 20),

                                                    SizedBox(width: 6),

                                                    Text(

                                                      "Add Links",

                                                      style: TextStyle(

                                                        color: Colors.white,

                                                        fontWeight: FontWeight.bold,

                                                        fontSize: 14,

                                                      ),

                                                    ),

                                                  ],

                                                ),

                                              ),

                                            ),

                                          ),

                                        ),

                                      ),

                                      const SizedBox(width: 10),

                                      Expanded(

                                        child: Container(

                                          decoration: BoxDecoration(

                                            color: Colors.black.withValues(alpha: 0.5),

                                            borderRadius: BorderRadius.circular(16),

                                            border: Border.all(

                                              color: Colors.amber.withValues(alpha: 0.6),

                                              width: 1.2,

                                            ),

                                            boxShadow: [

                                              BoxShadow(

                                                color: Colors.amber.withValues(alpha: 0.15),

                                                blurRadius: 10,

                                                offset: const Offset(0, 3),

                                              ),

                                            ],

                                          ),

                                          child: Material(

                                            color: Colors.transparent,

                                            child: InkWell(

                                              onTap: () => showCreateAlbumDialog(

                                                context,

                                                parentAlbumId: _currentAlbum.id,

                                                parentAlbumTitle: _currentAlbum.title,

                                              ),

                                              borderRadius: BorderRadius.circular(16),

                                              child: const Padding(

                                                padding: EdgeInsets.symmetric(vertical: 12),

                                                child: Row(

                                                  mainAxisAlignment: MainAxisAlignment.center,

                                                  children: [

                                                    Icon(Icons.create_new_folder_rounded, color: Colors.amber, size: 19),

                                                    SizedBox(width: 6),

                                                    Text(

                                                      "+ Sub-Album",

                                                      style: TextStyle(

                                                        color: Colors.amber,

                                                        fontWeight: FontWeight.bold,

                                                        fontSize: 14,

                                                      ),

                                                    ),

                                                  ],

                                                ),

                                              ),

                                            ),

                                          ),

                                        ),

                                      ),

                                    ] else if (!isUnlocked && _currentAlbum.isPaid)

                                      Expanded(

                                        child: ElevatedButton.icon(

                                          onPressed: () => _showPurchaseBottomSheet(context, _currentAlbum),

                                          icon: const Icon(Icons.workspace_premium_rounded, size: 18),

                                          label: Text("Unlock Full Album Access (₹${_currentAlbum.price.toStringAsFixed(0)})"),

                                          style: ElevatedButton.styleFrom(

                                            backgroundColor: Colors.amber,

                                            foregroundColor: Colors.black,

                                            elevation: 3,

                                            padding: const EdgeInsets.symmetric(vertical: 12),

                                            textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),

                                            shape: RoundedRectangleBorder(

                                              borderRadius: BorderRadius.circular(14),

                                            ),

                                          ),

                                        ),

                                      ),

                                  ],

                                ),

                              ],

                            ],

                          ),

                        ),

                      ],

                    ),

                  ),

                );

                },

              ),

            ),



            // ── 1.25. Sub-Albums Stream & Filter Pills Bar (All, Sub Albums, Videos, Images) ─────

            // ── 1.25. Sub-Albums & Categorized Content Sections (4-Item Load More Pagination) ─────

            FutureBuilder<List<AlbumModel>>(

              future: _subAlbumsFuture,

              builder: (context, subSnap) {

                final albumProvider = context.read<AlbumProvider>();

                final fetchedSubs = subSnap.data ?? [];

                final providerSubs = albumProvider.getSubAlbums(_currentAlbum.id);



                final Set<String> seenSubIds = {};

                List<AlbumModel> subAlbums = [];

                for (final s in [...fetchedSubs, ...providerSubs]) {

                  if (!seenSubIds.contains(s.id)) {

                    seenSubIds.add(s.id);

                    subAlbums.add(s);

                  }

                }



                List<LinkModel> videoLinks = albumLinks.where((l) => !l.isImage).toList();

                List<LinkModel> imageLinks = albumLinks.where((l) => l.isImage).toList();



                if (_albumSearchQuery.trim().isNotEmpty) {

                  final q = _albumSearchQuery.trim().toLowerCase();

                  subAlbums = subAlbums.where((s) => s.title.toLowerCase().contains(q)).toList();

                  videoLinks = videoLinks.where((l) => l.title.toLowerCase().contains(q) || l.category.toLowerCase().contains(q) || l.originalUrl.toLowerCase().contains(q)).toList();

                  imageLinks = imageLinks.where((l) => l.title.toLowerCase().contains(q) || l.category.toLowerCase().contains(q) || l.originalUrl.toLowerCase().contains(q)).toList();

                }



                // ── Apply Sort Mode ─────────────────────────────────

                if (_currentSortMode == 'random') {

                  subAlbums.shuffle(Random(_randomSeed));

                  videoLinks.shuffle(Random(_randomSeed));

                  imageLinks.shuffle(Random(_randomSeed));

                } else if (_currentSortMode == 'date_desc') {

                  subAlbums.sort((a, b) => b.createdAt.compareTo(a.createdAt));

                  videoLinks.sort((a, b) => b.createdAt.compareTo(a.createdAt));

                  imageLinks.sort((a, b) => b.createdAt.compareTo(a.createdAt));

                } else if (_currentSortMode == 'date_asc') {

                  subAlbums.sort((a, b) => a.createdAt.compareTo(b.createdAt));

                  videoLinks.sort((a, b) => a.createdAt.compareTo(b.createdAt));

                  imageLinks.sort((a, b) => a.createdAt.compareTo(b.createdAt));

                } else if (_currentSortMode == 'name_asc') {

                  subAlbums.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

                  videoLinks.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

                  imageLinks.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

                } else if (_currentSortMode == 'name_desc') {

                  subAlbums.sort((a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()));

                  videoLinks.sort((a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()));

                  imageLinks.sort((a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()));

                } else if (_currentSortMode == 'duration_desc') {

                  videoLinks.sort((a, b) => _parseDurationSeconds(b.duration).compareTo(_parseDurationSeconds(a.duration)));

                } else if (_currentSortMode == 'duration_asc') {

                  videoLinks.sort((a, b) => _parseDurationSeconds(a.duration).compareTo(_parseDurationSeconds(b.duration)));

                } else {

                  // Default: Owner defined sequence with fast O(1) Map index lookup

                  if (_currentAlbum.subAlbumIds.isNotEmpty) {

                    final Map<String, int> subMap = {

                      for (int i = 0; i < _currentAlbum.subAlbumIds.length; i++) _currentAlbum.subAlbumIds[i]: i

                    };

                    subAlbums.sort((a, b) {

                      final aIdx = subMap[a.id] ?? -1;

                      final bIdx = subMap[b.id] ?? -1;

                      if (aIdx != -1 && bIdx != -1) return aIdx.compareTo(bIdx);

                      if (aIdx != -1) return -1;

                      if (bIdx != -1) return 1;

                      return a.sortOrder.compareTo(b.sortOrder);

                    });

                  }



                  if (_currentAlbum.linkIds.isNotEmpty) {

                    final Map<String, int> linkMap = {

                      for (int i = 0; i < _currentAlbum.linkIds.length; i++) _currentAlbum.linkIds[i]: i

                    };

                    videoLinks.sort((a, b) {

                      final aIdx = linkMap[a.id] ?? -1;

                      final bIdx = linkMap[b.id] ?? -1;

                      if (aIdx != -1 && bIdx != -1) return aIdx.compareTo(bIdx);

                      if (aIdx != -1) return -1;

                      if (bIdx != -1) return 1;

                      return b.createdAt.compareTo(a.createdAt);

                    });



                    imageLinks.sort((a, b) {

                      final aIdx = linkMap[a.id] ?? -1;

                      final bIdx = linkMap[b.id] ?? -1;

                      if (aIdx != -1 && bIdx != -1) return aIdx.compareTo(bIdx);

                      if (aIdx != -1) return -1;

                      if (bIdx != -1) return 1;

                      return b.createdAt.compareTo(a.createdAt);

                    });

                  }

                }



                final bool showSubAlbums = subAlbums.isNotEmpty && (_selectedCategoryFilter == 0 || _selectedCategoryFilter == 1);

                final bool showVideos = videoLinks.isNotEmpty && (_selectedCategoryFilter == 0 || _selectedCategoryFilter == 2);

                final bool showImages = imageLinks.isNotEmpty && (_selectedCategoryFilter == 0 || _selectedCategoryFilter == 3);



                bool isEmpty = false;

                if (_selectedCategoryFilter == 0) {

                  isEmpty = subAlbums.isEmpty && albumLinks.isEmpty;

                } else if (_selectedCategoryFilter == 1) {

                  isEmpty = subAlbums.isEmpty;

                } else if (_selectedCategoryFilter == 2) {

                  isEmpty = videoLinks.isEmpty;

                } else if (_selectedCategoryFilter == 3) {

                  isEmpty = imageLinks.isEmpty;

                }



                final displayedSubs = (_selectedCategoryFilter == 1 || _albumSearchQuery.isNotEmpty)

                    ? subAlbums

                    : subAlbums.take(_visibleSubAlbumCount).toList();

                final displayedVideos = (_selectedCategoryFilter == 2 && _albumSearchQuery.isNotEmpty)

                    ? videoLinks

                    : videoLinks.take(_visibleVideoCount).toList();

                final displayedImages = (_selectedCategoryFilter == 3 && _albumSearchQuery.isNotEmpty)

                    ? imageLinks

                    : imageLinks.take(_visibleImageCount).toList();



                final int remainingVideos = videoLinks.length - displayedVideos.length;

                final int remainingImages = imageLinks.length - displayedImages.length;

                final int remainingSubs = subAlbums.length - displayedSubs.length;

                final int totalRemaining = (showVideos ? remainingVideos : 0) +

                    (showImages ? remainingImages : 0) +

                    (showSubAlbums ? remainingSubs : 0);



                if (isMediaLoading) {

                  return SliverPadding(

                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),

                    sliver: SliverList(

                      delegate: SliverChildBuilderDelegate(

                        (context, index) => const SkeletonLinkCard(),

                        childCount: 4,

                      ),

                    ),

                  );

                }



                return SliverMainAxisGroup(

                  slivers: [

                    // Filter Pills Bar (Top - Always Visible!)

                    SliverToBoxAdapter(

                      child: _buildFilterPillsBar(subAlbums.length, videoLinks.length, imageLinks.length),

                    ),



                    if (isEmpty)

                      SliverToBoxAdapter(

                        child: Padding(

                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),

                          child: Column(

                            mainAxisAlignment: MainAxisAlignment.center,

                            children: [

                              Icon(

                                _albumSearchQuery.isNotEmpty

                                    ? Icons.search_off_rounded

                                    : (_selectedCategoryFilter == 1

                                        ? Icons.folder_open_rounded

                                        : (_selectedCategoryFilter == 2

                                            ? Icons.movie_filter_rounded

                                            : (_selectedCategoryFilter == 3

                                                ? Icons.photo_library_outlined

                                                : Icons.folder_special_outlined))),

                                size: 54,

                                color: AppColors.textMuted.withValues(alpha: 0.6),

                              ),

                              const SizedBox(height: 14),

                              Text(

                                _albumSearchQuery.isNotEmpty

                                    ? "No matches found"

                                    : (_selectedCategoryFilter == 1

                                        ? "No sub-albums added"

                                        : (_selectedCategoryFilter == 2

                                            ? "No videos in this album"

                                            : (_selectedCategoryFilter == 3

                                                ? "No images in this album"

                                                : "This album is empty"))),

                                style: TextStyle(

                                  color: AppColors.textPrimary,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 16,

                                ),

                              ),

                              const SizedBox(height: 6),

                              Text(

                                _albumSearchQuery.isNotEmpty

                                    ? "Try searching for a different keyword."

                                    : "Add videos, images, or sub-albums to organize your collection.",

                                textAlign: TextAlign.center,

                                style: TextStyle(

                                  color: AppColors.textMuted,

                                  fontSize: 12.5,

                                ),

                              ),

                            ],

                          ),

                        ),

                      )

                    else ...[



                    // ── 1. SUB-ALBUMS SECTION ──────────────────────────────

                    if (showSubAlbums) ...[

                      SliverToBoxAdapter(

                        child: Padding(

                          padding: const EdgeInsets.only(left: 16, right: 16, top: 12, bottom: 8),

                          child: Row(

                            children: [

                              const Icon(Icons.folder_copy_rounded, color: Colors.amber, size: 18),

                              const SizedBox(width: 6),

                              Text(

                                "Sub-Albums",

                                style: TextStyle(

                                  color: AppColors.textPrimary,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 15,

                                ),

                              ),

                              const SizedBox(width: 6),

                              Container(

                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),

                                decoration: BoxDecoration(

                                  color: Colors.amber.withValues(alpha: 0.2),

                                  borderRadius: BorderRadius.circular(10),

                                ),

                                child: Text(

                                  "${subAlbums.length}",

                                  style: const TextStyle(

                                    color: Colors.amber,

                                    fontWeight: FontWeight.bold,

                                    fontSize: 12,

                                  ),

                                ),

                              ),

                            ],

                          ),

                        ),

                      ),

                      SliverPadding(

                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),

                        sliver: SliverGrid(

                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(

                            crossAxisCount: 2,

                            crossAxisSpacing: 12,

                            mainAxisSpacing: 12,

                            childAspectRatio: 0.75,

                          ),

                          delegate: SliverChildBuilderDelegate(

                            (context, index) {

                              final subAlbum = displayedSubs[index];

                              return RepaintBoundary(

                                key: ValueKey(subAlbum.id),

                                child: AlbumCard(

                                  album: subAlbum,

                                  isHorizontal: true,

                                ),

                              );

                            },

                            childCount: displayedSubs.length,

                            addRepaintBoundaries: true,

                            addAutomaticKeepAlives: true,

                          ),

                        ),

                      ),

                    ],



                    // ── 2. VIDEOS SECTION ─────────────────────────────────

                    if (showVideos) ...[

                      SliverToBoxAdapter(

                        child: Padding(

                          padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 8),

                          child: Row(

                            children: [

                              Icon(Icons.movie_creation_rounded, color: AppColors.primaryLight, size: 18),

                              const SizedBox(width: 6),

                              Text(

                                "Videos in Album",

                                style: TextStyle(

                                  color: AppColors.textPrimary,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 15,

                                ),

                              ),

                              const SizedBox(width: 6),

                              Container(

                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),

                                decoration: BoxDecoration(

                                  color: AppColors.primary.withValues(alpha: 0.2),

                                  borderRadius: BorderRadius.circular(10),

                                ),

                                child: Text(

                                  "${videoLinks.length}",

                                  style: TextStyle(

                                    color: AppColors.primaryLight,

                                    fontWeight: FontWeight.bold,

                                    fontSize: 12,

                                  ),

                                ),

                              ),

                            ],

                          ),

                        ),

                      ),

                      SliverPadding(

                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),

                        sliver: SliverList(

                          delegate: SliverChildBuilderDelegate(

                            (context, index) {

                              final item = displayedVideos[index];

                              final bool isItemOwner = (item.userId == currentUserId || _currentAlbum.userId == currentUserId);

                              final isItemDemo = _currentAlbum.isDemoLink(item.id);

                              final isItemLocked = !isUnlocked && !isItemDemo;



                              return RepaintBoundary(

                                key: ValueKey(item.id),

                                child: Padding(

                                  padding: const EdgeInsets.only(bottom: 12),

                                  child: LinkCard(

                                    link: item,

                                    playlist: videoLinks,

                                    playlistIndex: index,

                                    isOwner: isItemOwner,

                                    onEditTap: isItemOwner ? () => showEditLinkDialog(context, item) : null,

                                    onDeleteTap: isItemOwner ? () => _confirmDeleteLink(context, item) : null,

                                    isDemo: isItemDemo,

                                    isLocked: isItemLocked,

                                    onLockedTap: () => _showPurchaseBottomSheet(context, _currentAlbum),

                                    showDemoToggle: isItemOwner && _currentAlbum.isPaid,

                                    isDemoSelected: isItemDemo,

                                    showSetCoverOption: isItemOwner,

                                    onSetCoverTap: () async {

                                      final thumbUrl = item.thumbnailUrl;

                                      if (thumbUrl.isEmpty) return;

                                      final albumProvider = context.read<AlbumProvider>();

                                      final messenger = ScaffoldMessenger.of(context);

                                      final updated = _currentAlbum.copyWith(coverUrl: thumbUrl);

                                      await albumProvider.updateAlbum(updated);

                                      if (mounted) {

                                        setState(() => _currentAlbum = updated);

                                        messenger.showSnackBar(

                                          const SnackBar(

                                            content: Text("🖼️ Set thumbnail as Album Cover!"),

                                            backgroundColor: AppColors.successGreen,

                                            behavior: SnackBarBehavior.floating,

                                          ),

                                        );

                                      }

                                    },

                                    onToggleDemo: () async {

                                      final albumProvider = context.read<AlbumProvider>();

                                      await albumProvider.toggleDemoLink(_currentAlbum.id, item.id);

                                      final updated = albumProvider.getAlbumById(_currentAlbum.id);

                                      if (updated != null && mounted) {

                                        setState(() => _currentAlbum = updated);

                                      }

                                    },

                                  ),

                                ),

                              );

                            },

                            childCount: displayedVideos.length,

                            addRepaintBoundaries: true,

                            addAutomaticKeepAlives: true,

                          ),

                        ),

                      ),

                    ],



                    // ── 3. PHOTOS SECTION ─────────────────────────────────

                    if (showImages) ...[

                      SliverToBoxAdapter(

                        child: Padding(

                          padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 8),

                          child: Row(

                            children: [

                              Icon(Icons.photo_library_rounded, color: AppColors.success, size: 18),

                              const SizedBox(width: 6),

                              Text(

                                "Images in Album",

                                style: TextStyle(

                                  color: AppColors.textPrimary,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 15,

                                ),

                              ),

                              const SizedBox(width: 6),

                              Container(

                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),

                                decoration: BoxDecoration(

                                  color: AppColors.success.withValues(alpha: 0.2),

                                  borderRadius: BorderRadius.circular(10),

                                ),

                                child: Text(

                                  "${imageLinks.length}",

                                  style: TextStyle(

                                    color: AppColors.success,

                                    fontWeight: FontWeight.bold,

                                    fontSize: 12,

                                  ),

                                ),

                              ),

                            ],

                          ),

                        ),

                      ),

                      SliverPadding(

                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),

                        sliver: SliverGrid(

                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(

                            crossAxisCount: 2,

                            crossAxisSpacing: 10,

                            mainAxisSpacing: 10,

                            childAspectRatio: 0.75,

                          ),

                          delegate: SliverChildBuilderDelegate(

                            (context, index) {

                              final item = displayedImages[index];

                              return RepaintBoundary(

                                key: ValueKey(item.id),

                                child: _buildPhotoTile(context, item, currentUserId),

                              );

                            },

                            childCount: displayedImages.length,

                            addRepaintBoundaries: true,

                            addAutomaticKeepAlives: true,

                          ),

                        ),

                      ),

                    ],

                    ],



                    // ── 4. PROGRESSIVE LOAD MORE BUTTON ───────────────────

                    if (totalRemaining > 0)

                      SliverToBoxAdapter(

                        child: _buildCleanLoadMoreButton(

                          onTap: _loadMoreItems,

                          accentColor: AppColors.primaryLight,

                          remainingCount: totalRemaining,

                          itemTypeLabel: "Items ($totalRemaining remaining)",

                          isLoading: _isLoadingMore,

                        ),

                      ),



                    const SliverToBoxAdapter(

                      child: SizedBox(height: 90),

                    ),

                  ],

                );

              },

            ),

          ],

        ),

      );

    },

  ),

);

  }



  Widget _buildPhotoTile(BuildContext context, LinkModel item, String currentUserId) {

    final rawUrl = item.thumbnailUrl.isNotEmpty
        ? item.thumbnailUrl
        : ((item.extractedMp4Url != null && item.extractedMp4Url!.isNotEmpty)
            ? item.extractedMp4Url!
            : item.originalUrl);
    final displayUrl = DomainResolverService.isHotPicUrl(rawUrl)
        ? DomainResolverService.buildHotPicFullUrl(rawUrl)
        : rawUrl;

    final bool isOwner = (_currentAlbum.userId == currentUserId);

    final bool isUnlocked = context.read<AlbumProvider>().isAlbumUnlocked(_currentAlbum, currentUserId);

    final bool isItemOwner = (item.userId == currentUserId || isOwner);

    final bool isItemDemo = _currentAlbum.isDemoLink(item.id);

    final bool isItemLocked = _currentAlbum.isPaid && !isOwner && !isUnlocked && !isItemDemo;



    return GestureDetector(

      onTap: () {

        if (isItemLocked) {

          _showPurchaseBottomSheet(context, _currentAlbum);

          return;

        }

        Navigator.push(

          context,

          MaterialPageRoute(

            builder: (_) => ImageViewerScreen(

              imageUrl: displayUrl,

              title: item.title,

              originalUrl: item.originalUrl,

            ),

          ),

        );

      },

      child: Container(

        decoration: BoxDecoration(

          borderRadius: BorderRadius.circular(14),

          boxShadow: [

            BoxShadow(

              color: Colors.black.withValues(alpha: 0.3),

              blurRadius: 8,

              offset: const Offset(0, 4),

            ),

          ],

        ),

        child: ClipRRect(

          borderRadius: BorderRadius.circular(14),

          child: Stack(

            fit: StackFit.expand,

            children: [

              FastNetworkImage(
                imageUrl: displayUrl,
                fit: BoxFit.cover,
                memCacheWidth: 480,
              ),

              if (isItemLocked)

                Positioned.fill(

                  child: Container(

                    color: Colors.black.withValues(alpha: 0.35),

                      child: Center(

                        child: Column(

                          mainAxisAlignment: MainAxisAlignment.center,

                          children: [

                            Container(

                              padding: const EdgeInsets.all(8),

                              decoration: BoxDecoration(

                                color: Colors.amber.withValues(alpha: 0.25),

                                shape: BoxShape.circle,

                                border: Border.all(color: Colors.amber, width: 1.5),

                              ),

                              child: const Icon(

                                Icons.lock_rounded,

                                color: Colors.amber,

                                size: 20,

                              ),

                            ),

                            const SizedBox(height: 5),

                            Container(

                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),

                              decoration: BoxDecoration(

                                color: Colors.amber,

                                borderRadius: BorderRadius.circular(10),

                              ),

                              child: const Text(

                                "Unlock",

                                style: TextStyle(

                                  color: Colors.black,

                                  fontWeight: FontWeight.bold,

                                  fontSize: 10,

                                ),

                              ),

                            ),

                          ],

                        ),

                      ),

                    ),

                ),

              if (isItemDemo && _currentAlbum.isPaid)

                Positioned(

                  top: 4,

                  left: 4,

                  child: Container(

                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),

                    decoration: BoxDecoration(

                      color: AppColors.successGreen,

                      borderRadius: BorderRadius.circular(8),

                    ),

                    child: const Text(

                      "DEMO",

                      style: TextStyle(

                        color: Colors.black,

                        fontWeight: FontWeight.bold,

                        fontSize: 9.5,

                      ),

                    ),

                  ),

                ),

              Positioned(

                top: 4,

                right: 4,

                child: Row(

                  mainAxisSize: MainAxisSize.min,

                  children: [

                    GestureDetector(

                      onTap: () {

                        final authProvider = context.read<AuthProvider>();

                        final currentUserId = authProvider.userModel.uid;

                        context.read<LinkProvider>().toggleBookmarkLink(currentUserId, item);

                        final isBookmarkedNow = item.isSavedBy(currentUserId);

                        InAppNotification.show(

                          context,

                          title: isBookmarkedNow ? "Bookmark Saved 📌" : "Removed Bookmark 🔖",

                          message: isBookmarkedNow ? "Photo saved to My Saved Links!" : "Photo removed from My Saved Links.",

                          type: isBookmarkedNow ? NotificationType.success : NotificationType.info,

                        );

                      },

                      child: Container(

                        padding: const EdgeInsets.all(5),

                        decoration: BoxDecoration(

                          color: item.isSavedBy(context.read<AuthProvider>().userModel.uid)

                              ? AppColors.primary

                              : Colors.black.withValues(alpha: 0.65),

                          shape: BoxShape.circle,

                          border: Border.all(

                            color: item.isSavedBy(context.read<AuthProvider>().userModel.uid)

                                ? AppColors.primaryLight

                                : Colors.white30,

                            width: 0.8,

                          ),

                          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],

                        ),

                        child: Icon(

                          item.isSavedBy(context.read<AuthProvider>().userModel.uid)

                              ? Icons.bookmark_rounded

                              : Icons.bookmark_outline_rounded,

                          color: Colors.white,

                          size: 14,

                        ),

                      ),

                    ),

                    if (isItemOwner) ...[

                      const SizedBox(width: 4),

                      Theme(

                        data: Theme.of(context).copyWith(cardColor: AppColors.surface),

                        child: PopupMenuButton<String>(

                          icon: Container(

                            padding: const EdgeInsets.all(5),

                            decoration: BoxDecoration(

                              color: Colors.black.withValues(alpha: 0.65),

                              shape: BoxShape.circle,

                              border: Border.all(color: Colors.white30, width: 0.8),

                            ),

                            child: const Icon(Icons.more_vert_rounded, color: Colors.white, size: 16),

                          ),

                          padding: EdgeInsets.zero,

                          offset: const Offset(0, 32),

                          shape: RoundedRectangleBorder(

                            borderRadius: BorderRadius.circular(12),

                            side: BorderSide(color: AppColors.glassBorder),

                          ),

                          onSelected: (val) async {

                            if (val == 'set_cover') {

                              final albumProvider = context.read<AlbumProvider>();

                              final messenger = ScaffoldMessenger.of(context);

                              final updated = _currentAlbum.copyWith(coverUrl: displayUrl);

                              await albumProvider.updateAlbum(updated);

                              if (mounted) {

                                setState(() => _currentAlbum = updated);

                                messenger.showSnackBar(

                                  const SnackBar(

                                    content: Text("🖼️ Set photo as Album Cover!"),

                                    backgroundColor: AppColors.successGreen,

                                    behavior: SnackBarBehavior.floating,

                                  ),

                                );

                              }

                            } else if (val == 'edit') {

                              showEditLinkDialog(context, item);

                            } else if (val == 'delete') {

                              _confirmDeleteLink(context, item);

                            } else if (val == 'toggle_demo') {

                              final albumProvider = context.read<AlbumProvider>();

                              await albumProvider.toggleDemoLink(_currentAlbum.id, item.id);

                              final updated = albumProvider.getAlbumById(_currentAlbum.id);

                              if (updated != null && mounted) {

                                setState(() => _currentAlbum = updated);

                              }

                            }

                          },

                          itemBuilder: (ctx) => [

                            const PopupMenuItem(

                              value: 'set_cover',

                              child: Row(

                                children: [

                                  Icon(Icons.collections_rounded, color: Colors.cyanAccent, size: 18),

                                  SizedBox(width: 8),

                                  Text('Set as Album Cover', style: TextStyle(color: Colors.white, fontSize: 13)),

                                ],

                              ),

                            ),

                            if (_currentAlbum.isPaid)

                              PopupMenuItem(

                                value: 'toggle_demo',

                                child: Row(

                                  children: [

                                    Icon(

                                      isItemDemo ? Icons.star_rounded : Icons.star_border_rounded,

                                      color: Colors.amber,

                                      size: 18,

                                    ),

                                    const SizedBox(width: 8),

                                    Text(

                                      isItemDemo ? 'Remove Free Demo' : 'Set as Free Demo',

                                      style: const TextStyle(color: Colors.white, fontSize: 13),

                                    ),

                                  ],

                                ),

                              ),

                            PopupMenuItem(

                              value: 'edit',

                              child: Row(

                                children: [

                                  Icon(Icons.edit_rounded, color: AppColors.secondary, size: 18),

                                  SizedBox(width: 8),

                                  Text('Edit Photo Details', style: TextStyle(color: Colors.white, fontSize: 13)),

                                ],

                              ),

                            ),

                            const PopupMenuItem(

                              value: 'delete',

                              child: Row(

                                children: [

                                  Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 18),

                                  SizedBox(width: 8),

                                  Text('Delete Photo', style: TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.bold)),

                                ],

                              ),

                            ),

                          ],

                        ),

                      ),

                    ],

                  ],

                ),

              ),

            ],

          ),

        ),

      ),

    );

  }



  Widget _buildCleanLoadMoreButton({

    required VoidCallback? onTap,

    required Color accentColor,

    required int remainingCount,

    required String itemTypeLabel,

    bool isLoading = false,

  }) {

    return Padding(

      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),

      child: Center(

        child: InkWell(

              onTap: isLoading ? null : onTap,

              borderRadius: BorderRadius.circular(30),

              child: AnimatedContainer(

                duration: const Duration(milliseconds: 250),

                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 11),

                decoration: BoxDecoration(

                  gradient: LinearGradient(

                    colors: [

                      accentColor.withValues(alpha: 0.25),

                      AppColors.surface.withValues(alpha: 0.7),

                      Colors.black.withValues(alpha: 0.45),

                    ],

                    begin: Alignment.topLeft,

                    end: Alignment.bottomRight,

                  ),

                  borderRadius: BorderRadius.circular(30),

                  border: Border.all(

                    color: accentColor.withValues(alpha: 0.65),

                    width: 1.2,

                  ),

                  boxShadow: [

                    BoxShadow(

                      color: accentColor.withValues(alpha: 0.25),

                      blurRadius: 16,

                      spreadRadius: 1,

                      offset: const Offset(0, 4),

                    ),

                  ],

                ),

                child: Row(

                  mainAxisSize: MainAxisSize.min,

                  children: [

                    if (isLoading) ...[

                      SizedBox(

                        width: 16,

                        height: 16,

                        child: CircularProgressIndicator(

                          strokeWidth: 2,

                          color: accentColor,

                        ),

                      ),

                      const SizedBox(width: 10),

                      Text(

                        "Loading All $itemTypeLabel...",

                        style: TextStyle(

                          color: accentColor,

                          fontWeight: FontWeight.bold,

                          fontSize: 13,

                        ),

                      ),

                    ] else ...[

                      Icon(

                        Icons.auto_awesome_rounded,

                        color: accentColor,

                        size: 18,

                      ),

                      const SizedBox(width: 8),

                      Text(

                        "Load All $itemTypeLabel",

                        style: const TextStyle(

                          color: Colors.white,

                          fontWeight: FontWeight.bold,

                          fontSize: 13.5,

                        ),

                      ),

                      if (remainingCount > 0) ...[

                        const SizedBox(width: 8),

                        Container(

                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),

                          decoration: BoxDecoration(

                            color: accentColor.withValues(alpha: 0.3),

                            borderRadius: BorderRadius.circular(12),

                            border: Border.all(color: accentColor.withValues(alpha: 0.5), width: 0.8),

                          ),

                          child: Text(

                            "+$remainingCount more",

                            style: TextStyle(

                              color: accentColor,

                              fontWeight: FontWeight.w800,

                              fontSize: 11,

                            ),

                          ),

                        ),

                      ],

                      const SizedBox(width: 6),

                      Icon(

                        Icons.keyboard_arrow_down_rounded,

                        color: accentColor,

                        size: 20,

                      ),

                    ],

                  ],

                ),

              ),

            ),

      ),

    );

  }

}
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../models/album_model.dart';
import '../../models/link_model.dart';
import '../../providers/album_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/cloudflare_db_service.dart';
import '../../utils/constants.dart';
import '../../widgets/album_card.dart';
import '../../widgets/link_card.dart';
import '../../widgets/edit_profile_dialog.dart';
import '../../utils/responsive_util.dart';

class PublicProfileScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final String userAvatar;
  final List<LinkModel>? initialLinks;

  const PublicProfileScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.userAvatar,
    this.initialLinks,
  });

  static void open(
    BuildContext context, {
    required String userId,
    required String userName,
    required String userAvatar,
    List<LinkModel>? initialLinks,
  }) {
    if (userId.isEmpty && userName.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PublicProfileScreen(
          userId: userId,
          userName: userName,
          userAvatar: userAvatar,
          initialLinks: initialLinks,
        ),
      ),
    );
  }

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  final CloudflareDbService _dbService = CloudflareDbService.instance;
  int _selectedTab = 0;
  bool _hasUserSwitchedTab = false;

  @override
  void initState() {
    super.initState();
    // Default to All Media tab if opening with existing video links so content is instantly shown
    if (widget.initialLinks != null && widget.initialLinks!.isNotEmpty) {
      _selectedTab = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final albumProvider = context.watch<AlbumProvider>();
    final linkProvider = context.watch<LinkProvider>();
    final currentUserId = context.watch<AuthProvider>().userModel.uid;
    final bool isMyProfile = widget.userId.isNotEmpty && widget.userId == currentUserId;

    // 1. Get user's public albums (deduplicated by album ID)
    final Map<String, AlbumModel> albumMap = {};
    for (final a in [...albumProvider.rootPublicAlbums, ...albumProvider.userAlbums]) {
      final matchesUser = (widget.userId.isNotEmpty && a.userId == widget.userId) ||
          (widget.userName.isNotEmpty &&
              widget.userName.toLowerCase() != "anonymous" &&
              widget.userName.toLowerCase() != "creator" &&
              a.userName.toLowerCase() == widget.userName.toLowerCase());
      if (matchesUser && (a.isPublic || a.isPaid)) {
        albumMap[a.id] = a;
      }
    }
    final List<AlbumModel> userPublicAlbums = albumMap.values.toList();

    return Scaffold(
      backgroundColor: theme.backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(
          widget.userName.isNotEmpty ? "${widget.userName}'s Profile" : "Creator Profile",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        actions: [
          if (isMyProfile)
            IconButton(
              icon: Icon(Icons.edit_outlined, color: AppColors.textPrimary),
              tooltip: "Edit Profile",
              onPressed: () => showEditProfileDialog(context),
            ),
          IconButton(
            icon: Icon(Icons.share_outlined, color: AppColors.textPrimary),
            tooltip: "Share Profile",
            onPressed: () {
              Clipboard.setData(ClipboardData(text: "Check out ${widget.userName}'s profile!"));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text("Profile link copied for ${widget.userName}"),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.surface,
                ),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<List<LinkModel>>(
        stream: widget.userId.isNotEmpty
            ? _dbService.getUserUploadedLinksStream(widget.userId)
            : Stream.value([]),
        builder: (context, snapshot) {
          final List<LinkModel> uploadedLinks = snapshot.data ?? [];
          final Map<String, LinkModel> linkMap = {};

          // Priority 1: Direct initial links passed from current player/playlist
          if (widget.initialLinks != null) {
            for (final l in widget.initialLinks!) {
              linkMap[l.id] = l;
            }
          }

          // Priority 2: In-memory cached public & uploaded links matching this creator
          for (final l in [...linkProvider.publicLinks, ...linkProvider.uploadedLinks]) {
            final matchesUser = (widget.userId.isNotEmpty && l.userId == widget.userId) ||
                (widget.userName.isNotEmpty &&
                    widget.userName.toLowerCase() != "anonymous" &&
                    widget.userName.toLowerCase() != "creator" &&
                    l.userName.toLowerCase() == widget.userName.toLowerCase());
            if (matchesUser) {
              linkMap[l.id] = l;
            }
          }

          // Priority 3: Server streamed fresh links
          for (final l in uploadedLinks) {
            if (l.isPublic) {
              linkMap[l.id] = l;
            }
          }
          final List<LinkModel> userPublicLinks = linkMap.values.toList();

          final int videoCount = userPublicLinks.where((l) => !l.isImage).length;
          final int photoCount = userPublicLinks.where((l) => l.isImage).length;
          final int albumCount = userPublicAlbums.length;

          // Smart auto-tab: If user hasn't tapped tabs yet, and no albums exist but media does, show All Media!
          int activeTab = _selectedTab;
          if (!_hasUserSwitchedTab && albumCount == 0 && userPublicLinks.isNotEmpty && activeTab == 0) {
            activeTab = 1;
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // ── Header Profile Banner Section ─────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    children: [
                      // Glowing Avatar Badge
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 90,
                            height: 90,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [AppColors.primary, AppColors.primaryLight, Colors.purpleAccent],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withValues(alpha: 0.45),
                                  blurRadius: 16,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                          CircleAvatar(
                            radius: 41,
                            backgroundColor: theme.backgroundColor,
                            child: CircleAvatar(
                              radius: 38,
                              backgroundColor: AppColors.primaryLight,
                              backgroundImage: widget.userAvatar.isNotEmpty
                                  ? CachedNetworkImageProvider(widget.userAvatar)
                                  : null,
                              onBackgroundImageError: widget.userAvatar.isNotEmpty ? (_, _) {} : null,
                              child: widget.userAvatar.isEmpty
                                  ? Text(
                                      widget.userName.isNotEmpty
                                          ? widget.userName[0].toUpperCase()
                                          : 'U',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 26,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // User Name & Creator Badge
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.userName.isNotEmpty ? widget.userName : "Anonymous Creator",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.verified_rounded, color: AppColors.primaryLight, size: 19),
                        ],
                      ),
                      const SizedBox(height: 4),

                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          "Public Creator • Community Member",
                          style: TextStyle(
                            color: AppColors.primaryLight,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Glassmorphic Metrics Counter Row (Collections, Videos, Photos)
                      Row(
                        children: [
                          Expanded(
                            child: _metricCard(
                              icon: Icons.folder_special_rounded,
                              iconColor: Colors.amber,
                              count: albumCount,
                              label: "Collections",
                              theme: theme,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _metricCard(
                              icon: Icons.movie_creation_rounded,
                              iconColor: AppColors.primaryLight,
                              count: videoCount,
                              label: "Videos",
                              theme: theme,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _metricCard(
                              icon: Icons.photo_library_rounded,
                              iconColor: AppColors.successGreen,
                              count: photoCount,
                              label: "Photos",
                              theme: theme,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Segmented Tab Switcher Bar
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          children: [
                            _tabButton(0, "Collections ($albumCount)", Icons.folder_copy_rounded, activeTab),
                            const SizedBox(width: 8),
                            _tabButton(1, "All Media (${userPublicLinks.length})", Icons.grid_view_rounded, activeTab),
                            const SizedBox(width: 8),
                            _tabButton(2, "Videos ($videoCount)", Icons.movie_creation_rounded, activeTab),
                            const SizedBox(width: 8),
                            _tabButton(3, "Photos ($photoCount)", Icons.photo_library_rounded, activeTab),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Tab Content Grid ──────────────────────────────────────────
              if (activeTab == 0)
                userPublicAlbums.isEmpty
                    ? SliverFillRemaining(
                        hasScrollBody: false,
                        child: _emptyState("No public collections published yet by ${widget.userName}."),
                      )
                    : SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        sliver: SliverGrid(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            childAspectRatio: 0.76,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final album = userPublicAlbums[index];
                              return AlbumCard(album: album, isGrid: true);
                            },
                            childCount: userPublicAlbums.length,
                          ),
                        ),
                      )
              else ...[
                Builder(
                  builder: (context) {
                    List<LinkModel> filteredMedia = userPublicLinks;
                    if (activeTab == 2) {
                      filteredMedia = userPublicLinks.where((l) => !l.isImage).toList();
                    } else if (activeTab == 3) {
                      filteredMedia = userPublicLinks.where((l) => l.isImage).toList();
                    }

                    if (filteredMedia.isEmpty) {
                      return SliverFillRemaining(
                        hasScrollBody: false,
                        child: _emptyState("No public media items uploaded yet."),
                      );
                    }

                    final int columns = ResponsiveUtil.getFeedGridColumns(context);
                    final double hPad = ResponsiveUtil.horizontalPadding(context);

                    if (columns > 1) {
                      return SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 8),
                        sliver: SliverGrid(
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: columns,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                            mainAxisExtent: ResponsiveUtil.getFeedCardMainAxisExtent(context),
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final link = filteredMedia[index];
                              return LinkCard(
                                link: link,
                                inGrid: true,
                                playlist: filteredMedia,
                                playlistIndex: index,
                              );
                            },
                            childCount: filteredMedia.length,
                          ),
                        ),
                      );
                    }

                    return SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final link = filteredMedia[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: LinkCard(
                                link: link,
                                inGrid: false,
                                playlist: filteredMedia,
                                playlistIndex: index,
                              ),
                            );
                          },
                          childCount: filteredMedia.length,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _metricCard({
    required IconData icon,
    required Color iconColor,
    required int count,
    required String label,
    required ThemeProvider theme,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(height: 6),
          Text(
            "$count",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w900,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(int index, String label, IconData icon, int activeTab) {
    final isSelected = activeTab == index;
    return GestureDetector(
      onTap: () => setState(() {
        _hasUserSwitchedTab = true;
        _selectedTab = index;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppColors.primaryLight : AppColors.glassBorder,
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
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : AppColors.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : AppColors.textMuted,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Icon(Icons.folder_open_rounded, size: 40, color: AppColors.textMuted),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }
}
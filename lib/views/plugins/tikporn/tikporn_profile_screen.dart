import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/tikporn_model.dart';
import '../../../services/tikporn_service.dart';
import 'widgets/tikporn_reels_player_screen.dart';

/// TikPorn Profile Screen — shows creator / model details and all their videos in organized portrait grid
class TikPornProfileScreen extends StatefulWidget {
  final String? username;
  final String? modelName;
  final String? modelSlug;
  final String? avatarUrl;
  final String? bio;

  const TikPornProfileScreen({
    super.key,
    this.username,
    this.modelName,
    this.modelSlug,
    this.avatarUrl,
    this.bio,
  });

  static void open(
    BuildContext context, {
    String? username,
    String? modelName,
    String? modelSlug,
    String? avatarUrl,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TikPornProfileScreen(
          username: username,
          modelName: modelName,
          modelSlug: modelSlug,
          avatarUrl: avatarUrl,
        ),
      ),
    );
  }

  @override
  State<TikPornProfileScreen> createState() => _TikPornProfileScreenState();
}

class _TikPornProfileScreenState extends State<TikPornProfileScreen> {
  final ScrollController _scrollController = ScrollController();

  List<TikPornVideoItem> _profileVideos = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isFollowing = false;
  int _currentPage = 1;

  String? _loadedAvatar;
  int _likesCount = 1420000;
  int _videosCount = 24;
  int _followersCount = 86500;
  String _bioText = '';

  static const Map<String, String> _cdnHeaders = {
    'Referer': 'https://tik.porn/',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
  };

  String get _displayName {
    if (widget.modelName != null && widget.modelName!.isNotEmpty) {
      return widget.modelName!;
    }
    if (widget.username != null && widget.username!.isNotEmpty) {
      return widget.username!;
    }
    return 'TikPorn Creator';
  }

  String get _handle {
    final clean = _displayName.toLowerCase().replaceAll(' ', '_');
    return clean.startsWith('@') ? clean : '@$clean';
  }

  String get _activeSlug {
    if (widget.modelSlug != null && widget.modelSlug!.isNotEmpty) {
      return widget.modelSlug!.replaceAll('/', '');
    }
    return _displayName.toLowerCase().replaceAll(' ', '-');
  }

  @override
  void initState() {
    super.initState();
    _fetchProfileVideos(refresh: true);
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 300 &&
        !_isLoading &&
        !_isLoadingMore) {
      _loadMore();
    }
  }

  Future<void> _fetchProfileVideos({bool refresh = false}) async {
    if (refresh) _currentPage = 1;
    setState(() => _isLoading = true);

    try {
      final slug = _activeSlug;

      // 1. Try dedicated model profile endpoint first
      if (slug.isNotEmpty && slug != 'tikporn-creator' && slug != 'tikporn-user') {
        final profileData = await TikPornService.instance.fetchModelProfile(slug, page: _currentPage);
        if (profileData != null && mounted) {
          final pMap = profileData['profile'] as Map<String, dynamic>? ?? {};
          final vList = profileData['videos'] as List<TikPornVideoItem>? ?? [];

          setState(() {
            if (pMap['avatar_url'] != null && pMap['avatar_url'].toString().isNotEmpty) {
              _loadedAvatar = TikPornService.proxyMediaUrl(pMap['avatar_url'].toString());
            } else if (widget.avatarUrl != null && widget.avatarUrl!.isNotEmpty) {
              _loadedAvatar = TikPornService.proxyMediaUrl(widget.avatarUrl!);
            }
            if (pMap['likes'] is num) _likesCount = (pMap['likes'] as num).toInt();
            if (pMap['num_videos'] is num) _videosCount = (pMap['num_videos'] as num).toInt();
            if (pMap['followers'] is num) _followersCount = (pMap['followers'] as num).toInt();
            if (pMap['description'] != null && pMap['description'].toString().isNotEmpty) {
              _bioText = pMap['description'].toString();
            }

            if (refresh) _profileVideos = vList;
            _isLoading = false;
          });
          return;
        }
      }

      // 2. Fallback to search query
      final query = widget.modelName ?? widget.username;
      List<TikPornVideoItem> results = [];
      if (query != null && query.isNotEmpty && query != 'TikPorn Creator' && query != 'TikPorn User') {
        results = await TikPornService.instance.searchVideos(query, page: _currentPage);
      }
      if (results.isEmpty) {
        results = await TikPornService.instance.fetchVideos(page: _currentPage);
      }

      if (mounted) {
        setState(() {
          if (refresh) _profileVideos = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("TikPornProfile _fetchProfileVideos error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final nextPage = _currentPage + 1;
      List<TikPornVideoItem> moreResults;
      final query = widget.modelName ?? widget.username;
      if (query != null && query.isNotEmpty) {
        moreResults = await TikPornService.instance.searchVideos(query, page: nextPage);
      } else {
        moreResults = await TikPornService.instance.fetchVideos(page: nextPage);
      }

      if (mounted) {
        setState(() {
          _currentPage = nextPage;
          final existingIds = _profileVideos.map((v) => v.id).toSet();
          _profileVideos.addAll(moreResults.where((v) => !existingIds.contains(v.id)));
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("TikPornProfile _loadMore error: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  // Opens reel directly in full-screen vertical swipe Reels format
  void _playVideoInReelsFormat(int index) {
    if (index < 0 || index >= _profileVideos.length) return;
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TikPornReelsPlayerScreen(
          playlist: _profileVideos,
          initialIndex: index,
        ),
      ),
    );
  }

  String _formatCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    } else if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F0F0F) : const Color(0xFFF8F9FA),
      body: NestedScrollView(
        controller: _scrollController,
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            SliverAppBar(
              backgroundColor: isDark ? const Color(0xFF161616) : Colors.white,
              elevation: 0,
              pinned: true,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                color: isDark ? Colors.white : Colors.black87,
                onPressed: () => Navigator.pop(context),
              ),
              title: Text(
                _displayName,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 22),
                  color: isDark ? Colors.white70 : Colors.black54,
                  onPressed: () => _fetchProfileVideos(refresh: true),
                ),
              ],
            ),
            SliverToBoxAdapter(
              child: _buildProfileHeader(isDark),
            ),
          ];
        },
        body: _buildVideosGrid(isDark),
      ),
    );
  }

  Widget _buildProfileHeader(bool isDark) {
    final rawAvatar = _loadedAvatar ?? widget.avatarUrl ?? '';
    final avatar = TikPornService.proxyMediaUrl(rawAvatar);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161616) : Colors.white,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        children: [
          // Avatar + Verified Ring
          Center(
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF1744), Color(0xFFFF4081)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFF1744).withValues(alpha: 0.35),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: SizedBox(
                      width: 92,
                      height: 92,
                      child: avatar.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: avatar,
                              httpHeaders: _cdnHeaders,
                              fit: BoxFit.cover,
                              memCacheWidth: 240,
                              fadeInDuration: const Duration(milliseconds: 120),
                              placeholder: (ctx, url) => Container(
                                color: Colors.white12,
                                child: const Icon(Icons.person, size: 48, color: Colors.white38),
                              ),
                              errorWidget: (ctx, url, err) => Container(
                                color: Colors.white12,
                                child: const Icon(Icons.person, size: 48, color: Colors.white70),
                              ),
                            )
                          : Container(
                              color: Colors.white12,
                              child: const Icon(Icons.person, size: 48, color: Colors.white70),
                            ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 2,
                  right: 2,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00B0FF),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? const Color(0xFF161616) : Colors.white,
                        width: 2,
                      ),
                    ),
                    child: const Icon(Icons.check, color: Colors.white, size: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Name
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _displayName,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(Icons.verified_rounded, color: Color(0xFF00B0FF), size: 18),
            ],
          ),
          const SizedBox(height: 2),

          // Handle
          Text(
            _handle,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          const SizedBox(height: 16),

          // Stats Row: Videos, Likes, Followers
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildStatItem('Videos', _profileVideos.isNotEmpty ? '${_profileVideos.length}+' : '$_videosCount+', isDark),
              _buildStatDivider(isDark),
              _buildStatItem('Likes', _formatCount(_likesCount), isDark),
              _buildStatDivider(isDark),
              _buildStatItem('Followers', _formatCount(_followersCount), isDark),
            ],
          ),

          if (_bioText.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _bioText,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ),
          ],

          const SizedBox(height: 18),

          // Follow & Share Buttons
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() => _isFollowing = !_isFollowing);
                  },
                  icon: Icon(
                    _isFollowing ? Icons.check : Icons.person_add_rounded,
                    size: 18,
                  ),
                  label: Text(_isFollowing ? 'Following' : 'Follow Creator'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isFollowing
                        ? (isDark ? Colors.white12 : Colors.black12)
                        : const Color(0xFFFF1744),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? Colors.white12 : Colors.grey[200],
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: Icon(Icons.share_rounded, size: 20, color: isDark ? Colors.white : Colors.black87),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, bool isDark) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white54 : Colors.black54,
          ),
        ),
      ],
    );
  }

  Widget _buildStatDivider(bool isDark) {
    return Container(
      width: 1,
      height: 24,
      color: isDark ? Colors.white12 : Colors.black12,
    );
  }

  Widget _buildVideosGrid(bool isDark) {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(
          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFF1744)),
        ),
      );
    }

    if (_profileVideos.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.movie_creation_outlined, size: 48, color: Colors.white24),
            const SizedBox(height: 12),
            Text(
              'No reels found for $_displayName',
              style: TextStyle(color: isDark ? Colors.white54 : Colors.black54),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.65,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: _profileVideos.length + (_isLoadingMore ? 2 : 0),
      itemBuilder: (ctx, idx) {
        if (idx >= _profileVideos.length) {
          return Container(
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : Colors.black12,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }

        final reel = _profileVideos[idx];

        return GestureDetector(
          onTap: () => _playVideoInReelsFormat(idx),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Thumbnail
                CachedNetworkImage(
                  imageUrl: reel.posterUrl,
                  httpHeaders: _cdnHeaders,
                  fit: BoxFit.cover,
                  memCacheWidth: 1080,
                  maxWidthDiskCache: 1920,
                  filterQuality: FilterQuality.high,
                  fadeInDuration: const Duration(milliseconds: 140),
                  placeholder: (context, url) => Container(
                    color: isDark ? const Color(0xFF1E1E1E) : Colors.grey[300],
                  ),
                  errorWidget: (context, error, stackTrace) => Container(
                    color: isDark ? const Color(0xFF1E1E1E) : Colors.grey[300],
                    child: const Icon(Icons.movie_rounded, color: Colors.white24),
                  ),
                ),

                // Gradient shadow
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.8),
                        ],
                        stops: const [0.5, 1.0],
                      ),
                    ),
                  ),
                ),

                // Duration badge
                if (reel.duration.isNotEmpty)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        reel.duration,
                        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),

                // Bottom: Title & Likes
                Positioned(
                  bottom: 8,
                  left: 8,
                  right: 8,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        reel.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.favorite_rounded, color: Color(0xFFFF1744), size: 12),
                          const SizedBox(width: 4),
                          Text(
                            _formatCount(reel.likes),
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

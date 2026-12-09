import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/tikporn_model.dart';
import '../../../services/tikporn_service.dart';
import 'tikporn_profile_screen.dart';

/// All Models & Creators Directory Screen (280+ Models with live search & profile photos)
class TikPornAllModelsScreen extends StatefulWidget {
  final List<TikPornModelItem> initialModels;

  const TikPornAllModelsScreen({
    super.key,
    required this.initialModels,
  });

  static void open(BuildContext context, List<TikPornModelItem> models) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TikPornAllModelsScreen(initialModels: models),
      ),
    );
  }

  @override
  State<TikPornAllModelsScreen> createState() => _TikPornAllModelsScreenState();
}

class _TikPornAllModelsScreenState extends State<TikPornAllModelsScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<TikPornModelItem> _allModels = [];
  List<TikPornModelItem> _filteredModels = [];
  bool _isLoading = false;
  String _searchQuery = '';

  static const Map<String, String> _cdnHeaders = {
    'Referer': 'https://tik.porn/',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
  };

  @override
  void initState() {
    super.initState();
    _allModels = List.from(widget.initialModels);
    _filteredModels = List.from(_allModels);
    if (_allModels.length <= 15) {
      _loadAllModels();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAllModels() async {
    setState(() => _isLoading = true);
    try {
      final models = await TikPornService.instance.fetchTopModels();
      if (mounted) {
        setState(() {
          _allModels = models;
          _filterModels(_searchQuery);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _filterModels(String query) {
    _searchQuery = query.trim().toLowerCase();
    setState(() {
      if (_searchQuery.isEmpty) {
        _filteredModels = List.from(_allModels);
      } else {
        _filteredModels = _allModels
            .where((m) =>
                m.name.toLowerCase().contains(_searchQuery) ||
                m.basePath.toLowerCase().contains(_searchQuery))
            .toList();
      }
    });
  }

  void _openModel(TikPornModelItem model) {
    HapticFeedback.selectionClick();
    TikPornProfileScreen.open(
      context,
      modelName: model.name,
      username: model.name,
      modelSlug: model.basePath.replaceAll('/', ''),
      avatarUrl: model.avatarUrl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0D0D0D) : const Color(0xFFF9F9F9),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF141414) : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: isDark ? Colors.white : Colors.black87,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Top Models & Creators',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            Text(
              '${_filteredModels.length} models available',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFFF1744),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.refresh_rounded,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
            onPressed: _loadAllModels,
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.grey[200],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _filterModels,
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: 'Search 280+ models by name...',
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontSize: 13.5,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: isDark ? Colors.white38 : Colors.black38,
                    size: 20,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            _filterModels('');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),

          // Models Grid
          Expanded(
            child: _isLoading && _allModels.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF1744)),
                    ),
                  )
                : _filteredModels.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.person_search_rounded,
                              size: 54,
                              color: Colors.white24,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No models found for "$_searchQuery"',
                              style: TextStyle(
                                color: isDark ? Colors.white54 : Colors.black54,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        color: const Color(0xFFFF1744),
                        onRefresh: _loadAllModels,
                        child: GridView.builder(
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          padding: const EdgeInsets.all(14),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            childAspectRatio: 0.78,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 14,
                          ),
                          itemCount: _filteredModels.length,
                          itemBuilder: (ctx, idx) {
                            final model = _filteredModels[idx];
                            return _buildModelCard(model, isDark);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildModelCard(TikPornModelItem model, bool isDark) {
    final avatar = TikPornService.proxyMediaUrl(model.avatarUrl);

    return GestureDetector(
      onTap: () => _openModel(model),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF161616) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Circular Avatar with Glowing Border
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF1744), Color(0xFFFF4081)],
                    ),
                  ),
                  child: ClipOval(
                    child: SizedBox(
                      width: 58,
                      height: 58,
                      child: avatar.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: avatar,
                              httpHeaders: _cdnHeaders,
                              fit: BoxFit.cover,
                              memCacheWidth: 160,
                              fadeInDuration: const Duration(milliseconds: 120),
                              placeholder: (ctx, url) => Container(
                                color: isDark ? Colors.white12 : Colors.grey[200],
                                child: const Icon(
                                  Icons.person_rounded,
                                  color: Colors.white38,
                                  size: 28,
                                ),
                              ),
                              errorWidget: (ctx, url, err) => Container(
                                color: isDark ? Colors.white12 : Colors.grey[200],
                                child: const Icon(
                                  Icons.person_rounded,
                                  color: Colors.white70,
                                  size: 28,
                                ),
                              ),
                            )
                          : Container(
                              color: isDark ? Colors.white12 : Colors.grey[200],
                              child: const Icon(
                                Icons.person_rounded,
                                color: Colors.white70,
                                size: 28,
                              ),
                            ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: Color(0xFF00B0FF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check,
                      color: Colors.white,
                      size: 10,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Model Name
            Text(
              model.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 2),

            // Video count
            Text(
              model.videoCount > 0 ? '${model.videoCount} videos' : 'Verified',
              style: TextStyle(
                fontSize: 10.5,
                color: isDark ? Colors.white38 : Colors.black45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

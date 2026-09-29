import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/album_model.dart';
import '../models/link_model.dart';
import '../providers/album_provider.dart';
import '../utils/constants.dart';
import 'fast_network_image.dart';
import 'in_app_notification.dart';

class ReorderAlbumItemsSheet extends StatefulWidget {
  final AlbumModel album;
  final List<AlbumModel> subAlbums;
  final List<LinkModel> albumLinks;
  final VoidCallback? onOrderUpdated;

  const ReorderAlbumItemsSheet({
    super.key,
    required this.album,
    required this.subAlbums,
    required this.albumLinks,
    this.onOrderUpdated,
  });

  static Future<void> show(
    BuildContext context, {
    required AlbumModel album,
    required List<AlbumModel> subAlbums,
    required List<LinkModel> albumLinks,
    VoidCallback? onOrderUpdated,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => ReorderAlbumItemsSheet(
        album: album,
        subAlbums: subAlbums,
        albumLinks: albumLinks,
        onOrderUpdated: onOrderUpdated,
      ),
    );
  }

  @override
  State<ReorderAlbumItemsSheet> createState() => _ReorderAlbumItemsSheetState();
}

class _ReorderAlbumItemsSheetState extends State<ReorderAlbumItemsSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late List<AlbumModel> _orderedSubAlbums;
  late List<LinkModel> _orderedVideos;
  late List<LinkModel> _orderedImages;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);

    // Initialize sub-album order according to parent's subAlbumIds order or sortOrder
    _orderedSubAlbums = List<AlbumModel>.from(widget.subAlbums);
    if (widget.album.subAlbumIds.isNotEmpty) {
      _orderedSubAlbums.sort((a, b) {
        final aIdx = widget.album.subAlbumIds.indexOf(a.id);
        final bIdx = widget.album.subAlbumIds.indexOf(b.id);
        if (aIdx != -1 && bIdx != -1) return aIdx.compareTo(bIdx);
        if (aIdx != -1) return -1;
        if (bIdx != -1) return 1;
        return a.sortOrder.compareTo(b.sortOrder);
      });
    }

    // Separate videos & images from albumLinks
    final rawVideos = widget.albumLinks.where((l) => !l.isImage).toList();
    final rawImages = widget.albumLinks.where((l) => l.isImage).toList();

    // Sort according to album's linkIds order
    _orderedVideos = _sortLinksByAlbumLinkIds(rawVideos);
    _orderedImages = _sortLinksByAlbumLinkIds(rawImages);
  }

  List<LinkModel> _sortLinksByAlbumLinkIds(List<LinkModel> list) {
    final copy = List<LinkModel>.from(list);
    if (widget.album.linkIds.isNotEmpty) {
      copy.sort((a, b) {
        final aIdx = widget.album.linkIds.indexOf(a.id);
        final bIdx = widget.album.linkIds.indexOf(b.id);
        if (aIdx != -1 && bIdx != -1) return aIdx.compareTo(bIdx);
        if (aIdx != -1) return -1;
        if (bIdx != -1) return 1;
        return b.createdAt.compareTo(a.createdAt);
      });
    }
    return copy;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _moveToTopSubAlbum(int index) {
    if (index <= 0) return;
    setState(() {
      final item = _orderedSubAlbums.removeAt(index);
      _orderedSubAlbums.insert(0, item);
    });
  }

  void _moveToTopVideo(int index) {
    if (index <= 0) return;
    setState(() {
      final item = _orderedVideos.removeAt(index);
      _orderedVideos.insert(0, item);
    });
  }

  void _moveToTopImage(int index) {
    if (index <= 0) return;
    setState(() {
      final item = _orderedImages.removeAt(index);
      _orderedImages.insert(0, item);
    });
  }

  Future<void> _saveSequence() async {
    setState(() => _isSaving = true);
    try {
      final newSubAlbumIds = _orderedSubAlbums.map((a) => a.id).toList();
      final newLinkIds = [
        ..._orderedVideos.map((l) => l.id),
        ..._orderedImages.map((l) => l.id),
      ];

      final provider = context.read<AlbumProvider>();
      await provider.reorderAlbumSequence(
        widget.album.id,
        subAlbumIds: newSubAlbumIds,
        linkIds: newLinkIds,
      );

      if (mounted) {
        Navigator.pop(context);
        widget.onOrderUpdated?.call();
        InAppNotification.show(
          context,
          title: "Sequence Saved 🔀",
          message: "Album item display order updated successfully!",
          type: NotificationType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        InAppNotification.show(
          context,
          title: "Error",
          message: "Failed to save item sequence.",
          type: NotificationType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      height: screenHeight * 0.88,
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppColors.glassBorder)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Handle Bar
            const SizedBox(height: 12),
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.glassBorder,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 14),

            // Header Title
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.3)),
                    ),
                    child: Icon(Icons.swap_vert_rounded, color: AppColors.primaryLight, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Sequence Album Items",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Drag items or tap 'Top' to set display priority",
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Tab Bar
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              height: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFF161922),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.glassBorder, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: TabBar(
                controller: _tabController,
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicatorPadding: EdgeInsets.zero,
                indicator: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryLight],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.45),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                labelColor: Colors.white,
                unselectedLabelColor: AppColors.textMuted,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                tabs: [
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.folder_copy_rounded, size: 14),
                          const SizedBox(width: 5),
                          Text("Folders (${_orderedSubAlbums.length})"),
                        ],
                      ),
                    ),
                  ),
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.movie_creation_rounded, size: 14),
                          const SizedBox(width: 5),
                          Text("Videos (${_orderedVideos.length})"),
                        ],
                      ),
                    ),
                  ),
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.photo_library_rounded, size: 14),
                          const SizedBox(width: 5),
                          Text("Photos (${_orderedImages.length})"),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Tab Content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Sub-Albums Reorder
                  _buildSubAlbumsTab(),
                  // Tab 2: Videos Reorder
                  _buildVideosTab(),
                  // Tab 3: Photos Reorder
                  _buildImagesTab(),
                ],
              ),
            ),

            // Footer Save Button
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.glassBorder)),
              ),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 4,
                  ),
                  onPressed: _isSaving ? null : _saveSequence,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle_rounded, color: Colors.white),
                  label: Text(
                    _isSaving ? "Saving Order..." : "Save Sequence & Apply",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubAlbumsTab() {
    if (_orderedSubAlbums.isEmpty) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(24.0),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          decoration: BoxDecoration(
            color: const Color(0xFF161922),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.folder_off_rounded, size: 48, color: Colors.amber),
              SizedBox(height: 12),
              Text(
                "No Sub-Albums in this Album",
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                "Create sub-albums inside this album to reorder their sequence here.",
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _orderedSubAlbums.length,
      onReorderItem: (oldIndex, newIndex) {
        setState(() {
          final item = _orderedSubAlbums.removeAt(oldIndex);
          _orderedSubAlbums.insert(newIndex, item);
        });
      },
      itemBuilder: (context, index) {
        final sub = _orderedSubAlbums[index];
        final isTop = index == 0;

        return Container(
          key: ValueKey(sub.id),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isTop ? Colors.amber.withValues(alpha: 0.1) : AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isTop ? Colors.amber : AppColors.glassBorder,
              width: isTop ? 1.5 : 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 1. Folder Icon (54x54)
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                ),
                child: const Center(
                  child: Icon(Icons.folder_special_rounded, color: Colors.amber, size: 28),
                ),
              ),
              const SizedBox(width: 12),

              // 2. Middle Content Column (Title maxLines: 2 + Position Badge)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isTop) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        margin: const EdgeInsets.only(bottom: 5),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
                        ),
                        child: const Text(
                          "TOP #1 SUB-ALBUM",
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                    Text(
                      sub.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: isTop ? FontWeight.bold : FontWeight.w600,
                        fontSize: 14,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Position #${index + 1}",
                      style: TextStyle(
                        color: isTop ? Colors.amber : AppColors.textMuted,
                        fontSize: 11.5,
                        fontWeight: isTop ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // 3. Trailing Actions (Top Button + Drag Handle)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isTop)
                    InkWell(
                      onTap: () => _moveToTopSubAlbum(index),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.amber, width: 1),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.vertical_align_top_rounded, color: Colors.amber, size: 15),
                            SizedBox(width: 3),
                            Text(
                              "Top",
                              style: TextStyle(
                                color: Colors.amber,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(width: 10),
                  Icon(Icons.drag_handle_rounded, color: AppColors.textMuted, size: 24),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildVideosTab() {
    if (_orderedVideos.isEmpty) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(24.0),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          decoration: BoxDecoration(
            color: const Color(0xFF161922),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.video_library_rounded, size: 48, color: AppColors.primaryLight),
              SizedBox(height: 12),
              Text(
                "No Videos in this Album",
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                "Add videos to this album to reorder their sequence here.",
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _orderedVideos.length,
      onReorderItem: (oldIndex, newIndex) {
        setState(() {
          final item = _orderedVideos.removeAt(oldIndex);
          _orderedVideos.insert(newIndex, item);
        });
      },
      itemBuilder: (context, index) {
        final video = _orderedVideos[index];
        final isTop = index == 0;

        return Container(
          key: ValueKey(video.id),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isTop ? AppColors.primary.withValues(alpha: 0.14) : AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isTop ? AppColors.primaryLight : AppColors.glassBorder,
              width: isTop ? 1.5 : 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 1. Thumbnail (58x58) with play icon overlay
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 58,
                  height: 58,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      video.thumbnailUrl.isNotEmpty
                          ? FastNetworkImage(
                              imageUrl: video.thumbnailUrl,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              color: AppColors.background,
                              child: Icon(Icons.play_circle_fill_rounded, color: AppColors.primaryLight, size: 28),
                            ),
                      if (video.thumbnailUrl.isNotEmpty)
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 16),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // 2. Middle Content Column (Title maxLines: 2 + Position Badge)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isTop) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        margin: const EdgeInsets.only(bottom: 5),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
                        ),
                        child: const Text(
                          "TOP #1 VIDEO",
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: isTop ? FontWeight.bold : FontWeight.w600,
                        fontSize: 13.5,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Position #${index + 1}",
                      style: TextStyle(
                        color: isTop ? AppColors.primaryLight : AppColors.textMuted,
                        fontSize: 11.5,
                        fontWeight: isTop ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // 3. Trailing Actions (Top Button + Drag Handle)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isTop)
                    InkWell(
                      onTap: () => _moveToTopVideo(index),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.amber, width: 1),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.vertical_align_top_rounded, color: Colors.amber, size: 15),
                            SizedBox(width: 3),
                            Text(
                              "Top",
                              style: TextStyle(
                                color: Colors.amber,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(width: 10),
                  Icon(Icons.drag_handle_rounded, color: AppColors.textMuted, size: 24),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildImagesTab() {
    if (_orderedImages.isEmpty) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(24.0),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          decoration: BoxDecoration(
            color: const Color(0xFF161922),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.photo_library_rounded, size: 48, color: AppColors.success),
              SizedBox(height: 12),
              Text(
                "No Photos in this Album",
                style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                "Add photos to this album to reorder their sequence here.",
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _orderedImages.length,
      onReorderItem: (oldIndex, newIndex) {
        setState(() {
          final item = _orderedImages.removeAt(oldIndex);
          _orderedImages.insert(newIndex, item);
        });
      },
      itemBuilder: (context, index) {
        final image = _orderedImages[index];
        final isTop = index == 0;
        final imageUrl = image.thumbnailUrl.isNotEmpty ? image.thumbnailUrl : image.originalUrl;

        return Container(
          key: ValueKey(image.id),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isTop ? AppColors.success.withValues(alpha: 0.12) : AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isTop ? AppColors.success : AppColors.glassBorder,
              width: isTop ? 1.5 : 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 1. Thumbnail (58x58)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 58,
                  height: 58,
                  child: imageUrl.isNotEmpty
                      ? FastNetworkImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          color: AppColors.background,
                          child: Icon(Icons.image_rounded, color: AppColors.success, size: 28),
                        ),
                ),
              ),
              const SizedBox(width: 12),

              // 2. Middle Content Column (Title maxLines: 2 + Position Badge)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isTop) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        margin: const EdgeInsets.only(bottom: 5),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
                        ),
                        child: const Text(
                          "TOP #1 PHOTO",
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                    Text(
                      image.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: isTop ? FontWeight.bold : FontWeight.w600,
                        fontSize: 13.5,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Position #${index + 1}",
                      style: TextStyle(
                        color: isTop ? AppColors.success : AppColors.textMuted,
                        fontSize: 11.5,
                        fontWeight: isTop ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // 3. Trailing Actions (Top Button + Drag Handle)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isTop)
                    InkWell(
                      onTap: () => _moveToTopImage(index),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.amber, width: 1),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.vertical_align_top_rounded, color: Colors.amber, size: 15),
                            SizedBox(width: 3),
                            Text(
                              "Top",
                              style: TextStyle(
                                color: Colors.amber,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(width: 10),
                  Icon(Icons.drag_handle_rounded, color: AppColors.textMuted, size: 24),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
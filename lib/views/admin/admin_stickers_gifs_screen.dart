import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/sticker_pack_model.dart';
import '../../services/sticker_service.dart';
import '../../utils/constants.dart';

class AdminStickersGifsScreen extends StatefulWidget {
  const AdminStickersGifsScreen({super.key});

  @override
  State<AdminStickersGifsScreen> createState() =>
      _AdminStickersGifsScreenState();
}

class _AdminStickersGifsScreenState extends State<AdminStickersGifsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final StickerService _stickerService = StickerService.instance;
  String _selectedStickerCategory = 'All';
  String _selectedGifCategory = 'All';
  bool _isUploading = false;
  double _uploadProgress = 0.0;
  String _uploadStatus = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _stickerService.syncFromCloud();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        elevation: 0,
        title: const Text(
          "Stickers & GIFs Hub",
          style: TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
          onPressed: () => Navigator.maybePop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
            tooltip: "Sync from Cloud",
            onPressed: () async {
              HapticFeedback.lightImpact();
              await _stickerService.syncFromCloud();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text("Synced with Cloudflare D1"),
                    duration: Duration(seconds: 1),
                  ),
                );
              }
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          tabs: const [
            Tab(
              icon: Icon(Icons.sticky_note_2_rounded, size: 20),
              text: "Stickers",
            ),
            Tab(
              icon: Icon(Icons.gif_box_rounded, size: 20),
              text: "GIFs",
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          TabBarView(
            controller: _tabController,
            children: [
              _buildStickersTab(),
              _buildGifsTab(),
            ],
          ),
          if (_isUploading) _buildUploadOverlay(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: Text(
          _tabController.index == 0 ? "New Sticker Pack" : "Upload GIF",
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold),
        ),
        onPressed: () {
          if (_tabController.index == 0) {
            _showCreateStickerPackDialog();
          } else {
            _showUploadGifDialog();
          }
        },
      ),
    );
  }

  // =========================================================================
  // STICKERS TAB
  // =========================================================================

  Widget _buildStickersTab() {
    return ValueListenableBuilder<List<StickerPackModel>>(
      valueListenable: _stickerService.stickerPacksNotifier,
      builder: (context, packs, _) {
        final categories = {'All', ...packs.map((p) => p.category)};
        final filteredPacks = _selectedStickerCategory == 'All'
            ? packs
            : packs.where((p) => p.category == _selectedStickerCategory).toList();

        return Column(
          children: [
            // Category Filter Chips
            if (categories.length > 1)
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: categories.map((cat) {
                    final isSelected = _selectedStickerCategory == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: isSelected,
                        label: Text(cat),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : Colors.white70,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12.5,
                        ),
                        backgroundColor: const Color(0xFF1E293B),
                        selectedColor: AppColors.primary.withValues(alpha: 0.8),
                        checkmarkColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                        onSelected: (selected) {
                          setState(() {
                            _selectedStickerCategory = cat;
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),

            // Packs List
            Expanded(
              child: filteredPacks.isEmpty
                  ? _buildEmptyState(
                      icon: Icons.sticky_note_2_rounded,
                      title: "No Sticker Packs Uploaded",
                      subtitle:
                          "Tap the '+ New Sticker Pack' button below to upload categorized animated stickers for your users.",
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 80),
                      itemCount: filteredPacks.length,
                      itemBuilder: (ctx, i) {
                        final pack = filteredPacks[i];
                        return _buildStickerPackCard(pack);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStickerPackCard(StickerPackModel pack) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 44,
            height: 44,
            color: const Color(0xFF0F172A),
            child: pack.iconUrl.isNotEmpty
                ? (pack.iconUrl.startsWith('assets/')
                    ? Image.asset(
                        pack.iconUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (c, u, e) => const Icon(
                            Icons.sticky_note_2_rounded,
                            color: Colors.white54),
                      )
                    : CachedNetworkImage(
                        imageUrl: pack.iconUrl,
                        fit: BoxFit.cover,
                        placeholder: (c, u) =>
                            const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                        errorWidget: (c, u, e) => const Icon(
                            Icons.sticky_note_2_rounded,
                            color: Colors.white54),
                      ))
                : const Icon(Icons.sticky_note_2_rounded,
                    color: Colors.white54),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                pack.name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
            if (pack.isAnimated)
              Container(
                margin: const EdgeInsets.only(left: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFEC4899).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: const Color(0xFFEC4899).withValues(alpha: 0.5)),
                ),
                child: const Text(
                  "ANIMATED",
                  style: TextStyle(
                    color: Color(0xFFEC4899),
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Text(
          "${pack.category} • ${pack.stickers.length} stickers",
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, color: Colors.white70),
          color: const Color(0xFF1E293B),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          onSelected: (val) {
            if (val == 'add') {
              _showAddStickersToPackDialog(pack);
            } else if (val == 'delete') {
              _confirmDeletePack(pack);
            }
          },
          itemBuilder: (ctx) => [
            const PopupMenuItem(
              value: 'add',
              child: Row(
                children: [
                  Icon(Icons.add_photo_alternate_rounded,
                      color: Color(0xFF38BDF8), size: 18),
                  SizedBox(width: 8),
                  Text("Add Stickers", style: TextStyle(color: Colors.white)),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(Icons.delete_forever_rounded,
                      color: Color(0xFFEF4444), size: 18),
                  SizedBox(width: 8),
                  Text("Delete Pack",
                      style: TextStyle(color: Color(0xFFEF4444))),
                ],
              ),
            ),
          ],
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            color: const Color(0xFF0F172A).withValues(alpha: 0.5),
            child: pack.stickers.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Text(
                        "No stickers in this pack yet. Tap '+ Add Stickers' to upload.",
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ),
                  )
                : GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 1.0,
                    ),
                    itemCount: pack.stickers.length,
                    itemBuilder: (ctx, sIdx) {
                      final stk = pack.stickers[sIdx];
                      return Stack(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.08)),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: stk.url.startsWith('assets/')
                                  ? Image.asset(
                                      stk.url,
                                      fit: BoxFit.contain,
                                      errorBuilder: (c, u, e) => const Icon(
                                          Icons.broken_image_rounded,
                                          color: Colors.white38,
                                          size: 20),
                                    )
                                  : CachedNetworkImage(
                                      imageUrl: stk.url,
                                      fit: BoxFit.contain,
                                      placeholder: (c, u) => const Center(
                                          child: CircularProgressIndicator(
                                              strokeWidth: 1.5)),
                                      errorWidget: (c, u, e) => const Icon(
                                          Icons.broken_image_rounded,
                                          color: Colors.white38,
                                          size: 20),
                                    ),
                            ),
                          ),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: InkWell(
                              onTap: () =>
                                  _stickerService.deleteStickerFromPack(
                                      pack.id, stk.id),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: Colors.black87,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close,
                                    color: Colors.white, size: 12),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // GIFS TAB
  // =========================================================================

  Widget _buildGifsTab() {
    return ValueListenableBuilder<List<GifItemModel>>(
      valueListenable: _stickerService.gifsNotifier,
      builder: (context, gifs, _) {
        final categories = {'All', ...gifs.map((g) => g.category)};
        final filteredGifs = _selectedGifCategory == 'All'
            ? gifs
            : gifs.where((g) => g.category == _selectedGifCategory).toList();

        return Column(
          children: [
            // Category Filter Chips
            if (categories.length > 1)
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: categories.map((cat) {
                    final isSelected = _selectedGifCategory == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: isSelected,
                        label: Text(cat),
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : Colors.white70,
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12.5,
                        ),
                        backgroundColor: const Color(0xFF1E293B),
                        selectedColor: AppColors.primary.withValues(alpha: 0.8),
                        checkmarkColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20)),
                        onSelected: (selected) {
                          setState(() {
                            _selectedGifCategory = cat;
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),

            // GIFs Grid
            Expanded(
              child: filteredGifs.isEmpty
                  ? _buildEmptyState(
                      icon: Icons.gif_box_rounded,
                      title: "No GIFs Uploaded",
                      subtitle:
                          "Tap the '+ Upload GIF' button below to upload animated GIFs categorized for your users.",
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 80),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.35,
                      ),
                      itemCount: filteredGifs.length,
                      itemBuilder: (ctx, i) {
                        final gif = filteredGifs[i];
                        return _buildGifCard(gif);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildGifCard(GifItemModel gif) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: gif.url,
              fit: BoxFit.cover,
              placeholder: (c, u) => const Center(
                  child: CircularProgressIndicator(strokeWidth: 2)),
              errorWidget: (c, u, e) => const Center(
                  child: Icon(Icons.broken_image_rounded, color: Colors.white38)),
            ),
            // Gradient Overlay
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75),
                  ],
                ),
              ),
            ),
            // Title & Category Badge
            Positioned(
              bottom: 8,
              left: 8,
              right: 32,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      gif.category,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    gif.title.isNotEmpty ? gif.title : "Animated GIF",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12),
                  ),
                ],
              ),
            ),
            // Delete button
            Positioned(
              bottom: 6,
              right: 6,
              child: InkWell(
                onTap: () => _confirmDeleteGif(gif),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.delete_outline_rounded,
                      color: Color(0xFFEF4444), size: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // DIALOGS: CREATE STICKER PACK & UPLOAD GIF
  // =========================================================================

  void _showCreateStickerPackDialog() {
    final titleController = TextEditingController();
    final categoryController = TextEditingController(text: "Trending");
    bool isAnimated = true;
    final List<XFile> pickedFiles = [];
    XFile? iconFile;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "Create New Sticker Pack",
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: titleController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: "Pack Name (e.g. Cute Anime, Pepe)",
                      labelStyle: const TextStyle(color: Colors.white60),
                      filled: true,
                      fillColor: const Color(0xFF0F172A),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: categoryController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: "Category (e.g. Anime, Memes, Love, Funny)",
                      labelStyle: const TextStyle(color: Colors.white60),
                      filled: true,
                      fillColor: const Color(0xFF0F172A),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text("Animated Sticker Pack",
                        style: TextStyle(color: Colors.white, fontSize: 14)),
                    subtitle: const Text("Supports animated WebP, GIFs, Lottie",
                        style: TextStyle(color: Colors.white54, fontSize: 11.5)),
                    value: isAnimated,
                    activeThumbColor: AppColors.primary,
                    onChanged: (val) {
                      setModalState(() => isAnimated = val);
                    },
                  ),
                  const SizedBox(height: 12),

                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: iconFile != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(File(iconFile!.path),
                                  fit: BoxFit.cover),
                            )
                          : const Icon(Icons.add_photo_alternate_rounded,
                              color: Colors.white54),
                    ),
                    title: const Text("Pack Cover Icon",
                        style: TextStyle(color: Colors.white, fontSize: 14)),
                    subtitle: Text(
                      iconFile != null
                          ? "Icon selected"
                          : "Optional (defaults to 1st sticker)",
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11.5),
                    ),
                    trailing: TextButton(
                      child: Text("Choose",
                          style: TextStyle(color: AppColors.primary)),
                      onPressed: () async {
                        final picker = ImagePicker();
                        final img = await picker.pickImage(
                            source: ImageSource.gallery);
                        if (img != null) {
                          setModalState(() => iconFile = img);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Stickers (${pickedFiles.length} selected)",
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: const Icon(Icons.add_photo_alternate_rounded,
                                  size: 16, color: Colors.white),
                              label: const Text("Select Files",
                                  style: TextStyle(
                                      color: Colors.white, fontSize: 12)),
                              onPressed: () async {
                                final picker = ImagePicker();
                                final files = await picker.pickMultiImage();
                                if (files.isNotEmpty) {
                                  setModalState(() {
                                    pickedFiles.addAll(files);
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                        if (pickedFiles.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 60,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: pickedFiles.length,
                              itemBuilder: (ctx, fIdx) {
                                return Stack(
                                  children: [
                                    Container(
                                      width: 56,
                                      height: 56,
                                      margin: const EdgeInsets.only(right: 8),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: Colors.white24),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.file(
                                          File(pickedFiles[fIdx].path),
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 0,
                                      right: 8,
                                      child: InkWell(
                                        onTap: () {
                                          setModalState(() {
                                            pickedFiles.removeAt(fIdx);
                                          });
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: const BoxDecoration(
                                              color: Colors.black,
                                              shape: BoxShape.circle),
                                          child: const Icon(Icons.close,
                                              size: 10, color: Colors.white),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        final name = titleController.text.trim();
                        final cat = categoryController.text.trim();
                        if (name.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("Please enter pack name")),
                          );
                          return;
                        }
                        if (pickedFiles.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text("Please select at least 1 sticker file")),
                          );
                          return;
                        }

                        Navigator.pop(ctx);
                        await _processCreateStickerPack(
                          name: name,
                          category: cat.isNotEmpty ? cat : "General",
                          isAnimated: isAnimated,
                          iconFile: iconFile,
                          files: pickedFiles,
                        );
                      },
                      child: const Text(
                        "Upload & Publish Pack",
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  Future<void> _processCreateStickerPack({
    required String name,
    required String category,
    required bool isAnimated,
    XFile? iconFile,
    required List<XFile> files,
  }) async {
    setState(() {
      _isUploading = true;
      _uploadProgress = 0.0;
      _uploadStatus = "Uploading pack icon...";
    });

    try {
      final packId =
          "pack_${DateTime.now().millisecondsSinceEpoch}_${DateTime.now().microsecond}";
      String packIconUrl = '';

      if (iconFile != null) {
        final iconBytes = await iconFile.readAsBytes();
        final ext = iconFile.name.split('.').last;
        final uploaded = await _stickerService.uploadMediaFile(
          bytes: iconBytes,
          fileName: "${packId}_icon.$ext",
          isSticker: true,
        );
        if (uploaded != null) packIconUrl = uploaded;
      }

      final List<StickerMediaModel> uploadedStickers = [];

      for (int i = 0; i < files.length; i++) {
        setState(() {
          _uploadProgress = (i + 1) / files.length;
          _uploadStatus = "Uploading sticker ${i + 1} of ${files.length}...";
        });

        final f = files[i];
        final bytes = await f.readAsBytes();
        final ext = f.name.split('.').last.toLowerCase();
        final stkId = "stk_${DateTime.now().millisecondsSinceEpoch}_$i";
        final url = await _stickerService.uploadMediaFile(
          bytes: bytes,
          fileName: "$stkId.$ext",
          isSticker: true,
        );

        if (url != null) {
          uploadedStickers.add(StickerMediaModel(
            id: stkId,
            url: url,
            name: f.name,
            isAnimated: isAnimated || ext == 'gif' || ext == 'webp',
          ));
        }
      }

      if (packIconUrl.isEmpty && uploadedStickers.isNotEmpty) {
        packIconUrl = uploadedStickers.first.url;
      }

      final newPack = StickerPackModel(
        id: packId,
        name: name,
        category: category,
        iconUrl: packIconUrl,
        isAnimated: isAnimated,
        stickers: uploadedStickers,
        createdAt: DateTime.now(),
      );

      await _stickerService.saveStickerPack(newPack);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Pack '$name' published with ${uploadedStickers.length} stickers!"),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      debugPrint("Create sticker pack error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Upload error: $e"),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  void _showAddStickersToPackDialog(StickerPackModel pack) async {
    final picker = ImagePicker();
    final files = await picker.pickMultiImage();
    if (files.isEmpty) return;

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.0;
      _uploadStatus = "Adding stickers to '${pack.name}'...";
    });

    try {
      for (int i = 0; i < files.length; i++) {
        setState(() {
          _uploadProgress = (i + 1) / files.length;
          _uploadStatus = "Uploading sticker ${i + 1} of ${files.length}...";
        });

        final f = files[i];
        final bytes = await f.readAsBytes();
        final ext = f.name.split('.').last.toLowerCase();
        final stkId = "stk_${DateTime.now().millisecondsSinceEpoch}_$i";
        final url = await _stickerService.uploadMediaFile(
          bytes: bytes,
          fileName: "$stkId.$ext",
          isSticker: true,
        );

        if (url != null) {
          await _stickerService.addStickerToPack(
            pack.id,
            StickerMediaModel(
              id: stkId,
              url: url,
              name: f.name,
              isAnimated: pack.isAnimated || ext == 'gif' || ext == 'webp',
            ),
          );
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Added ${files.length} stickers to '${pack.name}'!"),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      debugPrint("Add stickers error: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  void _showUploadGifDialog() {
    final titleController = TextEditingController();
    final categoryController = TextEditingController(text: "Trending");
    XFile? pickedGif;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "Upload Animated GIF",
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: titleController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: "GIF Title (e.g. Happy Dance, LOL Reaction)",
                      labelStyle: const TextStyle(color: Colors.white60),
                      filled: true,
                      fillColor: const Color(0xFF0F172A),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 12),

                  TextField(
                    controller: categoryController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: "Category (e.g. Trending, Movie, LOL, Love)",
                      labelStyle: const TextStyle(color: Colors.white60),
                      filled: true,
                      fillColor: const Color(0xFF0F172A),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 16),

                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: pickedGif != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(File(pickedGif!.path),
                                  fit: BoxFit.cover),
                            )
                          : const Icon(Icons.gif_box_rounded,
                              color: Colors.white54),
                    ),
                    title: const Text("Select GIF / WebP File",
                        style: TextStyle(color: Colors.white, fontSize: 14)),
                    subtitle: Text(
                      pickedGif != null ? pickedGif!.name : "Tap choose to select",
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11.5),
                    ),
                    trailing: TextButton(
                      child: Text("Choose",
                          style: TextStyle(color: AppColors.primary)),
                      onPressed: () async {
                        final picker = ImagePicker();
                        final img = await picker.pickImage(
                            source: ImageSource.gallery);
                        if (img != null) {
                          setModalState(() => pickedGif = img);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        if (pickedGif == null) {
                          messenger.showSnackBar(
                            const SnackBar(content: Text("Please select a GIF file")),
                          );
                          return;
                        }

                        Navigator.pop(ctx);

                        setState(() {
                          _isUploading = true;
                          _uploadProgress = 0.5;
                          _uploadStatus = "Uploading GIF...";
                        });

                        try {
                          final bytes = await pickedGif!.readAsBytes();
                          final ext = pickedGif!.name.split('.').last.toLowerCase();
                          final gifId = "gif_${DateTime.now().millisecondsSinceEpoch}";
                          final url = await _stickerService.uploadMediaFile(
                            bytes: bytes,
                            fileName: "$gifId.$ext",
                            isSticker: false,
                          );

                          if (url != null) {
                            final newGif = GifItemModel(
                              id: gifId,
                              title: titleController.text.trim().isNotEmpty
                                  ? titleController.text.trim()
                                  : "GIF",
                              category: categoryController.text.trim().isNotEmpty
                                  ? categoryController.text.trim()
                                  : "Trending",
                              url: url,
                            );

                            await _stickerService.saveGif(newGif);

                            if (mounted) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text("GIF uploaded successfully!"),
                                  backgroundColor: AppColors.success,
                                ),
                              );
                            }
                          }
                        } catch (e) {
                          debugPrint("Upload GIF error: $e");
                        } finally {
                          if (mounted) {
                            setState(() {
                              _isUploading = false;
                            });
                          }
                        }
                      },
                      child: const Text(
                        "Upload & Publish GIF",
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  void _confirmDeletePack(StickerPackModel pack) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text("Delete Sticker Pack?",
            style: TextStyle(color: Colors.white)),
        content: Text(
          "Are you sure you want to delete '${pack.name}'? Users will no longer see these stickers.",
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            child: const Text("Cancel", style: TextStyle(color: Colors.white60)),
            onPressed: () => Navigator.pop(ctx),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text("Delete", style: TextStyle(color: Colors.white)),
            onPressed: () {
              Navigator.pop(ctx);
              _stickerService.deleteStickerPack(pack.id);
            },
          ),
        ],
      ),
    );
  }

  void _confirmDeleteGif(GifItemModel gif) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text("Delete GIF?", style: TextStyle(color: Colors.white)),
        content: Text(
          "Delete '${gif.title}' permanently?",
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            child: const Text("Cancel", style: TextStyle(color: Colors.white60)),
            onPressed: () => Navigator.pop(ctx),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text("Delete", style: TextStyle(color: Colors.white)),
            onPressed: () {
              Navigator.pop(ctx);
              _stickerService.deleteGif(gif.id);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white10),
              ),
              child: Icon(icon, color: Colors.white38, size: 48),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUploadOverlay() {
    return Container(
      color: Colors.black.withValues(alpha: 0.75),
      child: Center(
        child: Container(
          width: 260,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppColors.primary),
              const SizedBox(height: 20),
              Text(
                _uploadStatus,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: _uploadProgress > 0 ? _uploadProgress : null,
                backgroundColor: const Color(0xFF0F172A),
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/album_model.dart';
import '../models/link_model.dart';
import '../providers/link_provider.dart';
import '../services/r2_storage_service.dart';
import '../services/url_extractor_service.dart';
import '../utils/constants.dart';
import 'custom_button.dart';
import 'custom_text_field.dart';

import '../providers/album_provider.dart';
import 'create_album_dialog.dart';

void showEditLinkDialog(BuildContext context, LinkModel link) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: EditLinkBottomSheet(link: link),
      ),
    ),
  );
}

class EditLinkBottomSheet extends StatefulWidget {
  final LinkModel link;

  const EditLinkBottomSheet({super.key, required this.link});

  @override
  State<EditLinkBottomSheet> createState() => _EditLinkBottomSheetState();
}

class _EditLinkBottomSheetState extends State<EditLinkBottomSheet> {
  late TextEditingController _titleController;
  late TextEditingController _urlController;
  late TextEditingController _descController;
  late TextEditingController _thumbnailController;
  final _albumSearchController = TextEditingController();

  static const List<String> _alphabets = [
    'All', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', '#'
  ];
  String _selectedAlbumAlphabet = 'All';

  late String _selectedCategory;
  late bool _isPublic;
  String? _selectedAlbumId;
  String? _selectedAlbumName;
  bool _isSaving = false;
  bool _isUploadingThumbnail = false;
  bool _isExtractingImage = false;
  String? _extractedDuration;
  String? _extractedUploadDate;
  late bool _isPortrait;

  @override
  void initState() {
    super.initState();
    _isPortrait = widget.link.isPortrait;
    _titleController = TextEditingController(text: widget.link.title);
    _urlController = TextEditingController(text: widget.link.originalUrl);
    _descController = TextEditingController(text: widget.link.description);
    _thumbnailController = TextEditingController(text: widget.link.thumbnailUrl);
    final validPresets = AppConstants.categories.where((c) => c != "All").toList();
    _selectedCategory = validPresets.contains(widget.link.category) && widget.link.category != "Movies"
        ? widget.link.category
        : (widget.link.category.isNotEmpty && validPresets.contains(widget.link.category)
            ? widget.link.category
            : UrlExtractorService.detectCategory(widget.link.originalUrl, widget.link.title));
    _isPublic = widget.link.isPublic;
    _selectedAlbumId = widget.link.albumId;
    _selectedAlbumName = widget.link.albumName;
    _extractedDuration = widget.link.duration;
    _extractedUploadDate = widget.link.videoUploadDate;
  }

  Future<void> _extractImageFromPastedUrl([String? targetUrl]) async {
    final text = (targetUrl ?? _thumbnailController.text).trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please paste a URL first"),
          backgroundColor: AppColors.warningYellow,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_isExtractingImage) return;
    setState(() => _isExtractingImage = true);

    try {
      // 1. YouTube thumbnail check
      final ytThumb = UrlExtractorService.getYouTubeThumbnail(text);
      if (ytThumb.isNotEmpty) {
        _thumbnailController.text = ytThumb;
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("YouTube thumbnail extracted!"),
              backgroundColor: AppColors.primary,
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;
      }

      // 2. Direct extraction from webpage (IMDb, Pinterest, Instagram, etc.)
      final extracted = await UrlExtractorService.extractDirectImageUrl(text);
      if (extracted != null && extracted.isNotEmpty && mounted) {
        _thumbnailController.text = extracted;
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Image URL extracted successfully!"),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Could not extract image from this link. Try another link."),
            backgroundColor: AppColors.warningYellow,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint("Error extracting image: $e");
    } finally {
      if (mounted) setState(() => _isExtractingImage = false);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _urlController.dispose();
    _descController.dispose();
    _thumbnailController.dispose();
    _albumSearchController.dispose();
    super.dispose();
  }

  /// Builds a selectable album tile with thumbnail cover preview
  Widget _buildAlbumTile({
    required bool isSelected,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String? badgeLabel,
    required Color? badgeColor,
    String? coverUrl,
    required VoidCallback onTap,
  }) {
    final hasCover = coverUrl != null && coverUrl.trim().isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 54,
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.14)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primaryLight : AppColors.glassBorder,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: hasCover
                    ? Image.network(
                        coverUrl.trim(),
                        headers: AppConstants.imageHeaders,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Icon(icon, color: iconColor, size: 18),
                        ),
                      )
                    : Center(
                        child: Icon(icon, color: iconColor, size: 18),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppColors.textMuted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            if (isSelected)
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded,
                    color: Colors.white, size: 12),
              )
            else if (badgeLabel != null && badgeColor != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndUploadThumbnail() async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 80,
    );
    if (file == null) return;

    setState(() => _isUploadingThumbnail = true);

    try {
      final bytes = await file.readAsBytes();
      final url = await R2StorageService.uploadImage(
        bytes: bytes,
        fileName: file.name,
        folder: 'video_thumbnails',
      );

      if (url != null && mounted) {
        _thumbnailController.text = url;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Video thumbnail uploaded to Cloudflare R2!"),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("R2 not configured. Paste Image URL directly."),
            backgroundColor: AppColors.warningYellow,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint("Upload thumbnail error: $e");
    } finally {
      if (mounted) setState(() => _isUploadingThumbnail = false);
    }
  }

  bool _isAutoExtracting = false;

  Future<void> _autoExtractFromUrl() async {
    final targetUrl = _urlController.text.trim();
    if (targetUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please enter a valid URL first"),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    setState(() => _isAutoExtracting = true);

    try {
      final result = await UrlExtractorService.extractMediaUrl(targetUrl);
      if (!mounted) return;

      if (result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty) {
        _thumbnailController.text = result.thumbnailUrl!;
      }
      if (result.title != null && result.title!.isNotEmpty && _titleController.text.trim().isEmpty) {
        _titleController.text = result.title!;
      }
      if (result.duration != null && result.duration!.isNotEmpty) {
        _extractedDuration = result.duration;
      }
      if (result.videoUploadDate != null && result.videoUploadDate!.isNotEmpty) {
        _extractedUploadDate = result.videoUploadDate;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message.isNotEmpty
              ? result.message
              : "Thumbnail & title extracted successfully!"),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Extraction error: $e"),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isAutoExtracting = false);
    }
  }

  void _saveChanges() async {
    final title = _titleController.text.trim();
    final url = _urlController.text.trim();

    if (title.isEmpty || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Title and URL cannot be empty"),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    String newThumb = _thumbnailController.text.trim();
    if (newThumb.isNotEmpty && (url.contains('pornhub') || newThumb.contains('phncdn'))) {
      final vkMatch = RegExp(r'viewkey=([a-zA-Z0-9]+)').firstMatch(url);
      final vk = vkMatch?.group(1) ?? '';
      newThumb = await UrlExtractorService.ensurePermanentThumbnail(newThumb, keyId: vk);
      if (!mounted) return;
    }
    final isCustomThumb = newThumb.isNotEmpty &&
        (newThumb != widget.link.thumbnailUrl || widget.link.hasCustomThumbnail);

    final titleChanged = title != widget.link.title;
    final isCustomTitle = title.isNotEmpty && (titleChanged || widget.link.hasCustomTitle);

    final urlChanged = url != widget.link.originalUrl;
    final updatedLink = widget.link.copyWith(
      title: title,
      originalUrl: url,
      description: _descController.text.trim(),
      thumbnailUrl: newThumb,
      category: _selectedCategory,
      isPublic: _isPublic,
      albumId: _selectedAlbumId,
      albumName: _selectedAlbumName,
      isPortrait: _isPortrait,
      extractedMp4Url: urlChanged ? null : widget.link.extractedMp4Url,
      hasCustomThumbnail: isCustomThumb,
      hasCustomTitle: isCustomTitle,
      duration: _extractedDuration ?? widget.link.duration,
      videoUploadDate: _extractedUploadDate ?? widget.link.videoUploadDate,
    );

    final linkProvider = context.read<LinkProvider>();
    final albumProvider = context.read<AlbumProvider>();

    // Instant optimistic update & close dialog immediately for 0ms response!
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Link updated successfully!"),
        backgroundColor: AppColors.primary,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );

    // Apply memory update & background Firestore sync
    linkProvider.updateLink(updatedLink);
    albumProvider.updateCachedLinkInAlbums(updatedLink);

    if (_selectedAlbumId != widget.link.albumId) {
      if (widget.link.albumId != null && widget.link.albumId!.isNotEmpty) {
        albumProvider.removeLinkFromAlbum(widget.link.albumId!, widget.link.id, isImage: widget.link.isImage);
      }
      if (_selectedAlbumId != null && _selectedAlbumId!.isNotEmpty) {
        albumProvider.addLinkToAlbum(_selectedAlbumId!, widget.link.id, isImage: widget.link.isImage);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        top: 20,
        left: 20,
        right: 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Modal Handle Bar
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
            const SizedBox(height: 14),

            Row(
              children: [
                Icon(Icons.edit_rounded, color: AppColors.primaryLight, size: 18),
                SizedBox(width: 8),
                Text(
                  "Edit Link Details",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Title Input
            CustomTextField(
              controller: _titleController,
              label: "Title",
              hint: "Link title",
              prefixIcon: Icons.title_rounded,
            ),
            const SizedBox(height: 14),

            // Video Cover Thumbnail Section (Optional Manual Select & Compression)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Custom Thumbnail Cover",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                        ),
                      ),
                      Row(
                        children: [
                          GestureDetector(
                            onTap: _isAutoExtracting ? null : _autoExtractFromUrl,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                children: [
                                  _isAutoExtracting
                                      ? SizedBox(
                                          width: 10,
                                          height: 10,
                                          child: CircularProgressIndicator(strokeWidth: 1.5, color: AppColors.primaryLight),
                                        )
                                      : Icon(Icons.auto_awesome_rounded, color: AppColors.primaryLight, size: 12),
                                  const SizedBox(width: 4),
                                  Text(
                                    "Auto Extract",
                                    style: TextStyle(
                                      color: AppColors.primaryLight,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_thumbnailController.text.trim().isNotEmpty) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => setState(() => _thumbnailController.clear()),
                              child: const Text(
                                "Remove",
                                style: TextStyle(
                                    color: AppColors.danger,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  GestureDetector(
                    onTap: _isUploadingThumbnail ? null : _pickAndUploadThumbnail,
                    child: Container(
                      height: 120,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.primaryLight.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                      ),
                      child: _isUploadingThumbnail
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  CircularProgressIndicator(
                                      strokeWidth: 2.5, color: AppColors.primaryLight),
                                  SizedBox(height: 8),
                                  Text("Compressing & Uploading...",
                                      style: TextStyle(
                                          color: AppColors.primaryLight,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold)),
                                ],
                              ),
                            )
                          : (_thumbnailController.text.trim().isNotEmpty
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.network(
                                        _thumbnailController.text.trim(),
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stackTrace) =>
                                            Center(
                                                child: Text("Invalid Image URL",
                                                    style: TextStyle(color: AppColors.textMuted))),
                                      ),
                                      Positioned(
                                        right: 8,
                                        bottom: 8,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.75),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Row(
                                            children: [
                                              Icon(Icons.edit_rounded,
                                                  color: Colors.white, size: 12),
                                              SizedBox(width: 4),
                                              Text("Change Thumbnail",
                                                  style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.bold)),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_a_photo_rounded,
                                        size: 32, color: AppColors.primaryLight),
                                    SizedBox(height: 6),
                                    Text(
                                      "Tap to Select Custom Thumbnail (Gallery)",
                                      style: TextStyle(
                                          color: AppColors.primaryLight,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      "Auto-compressed to standard quality",
                                      style: TextStyle(
                                          color: AppColors.textMuted, fontSize: 11),
                                    ),
                                  ],
                                )),
                    ),
                  ),
                  const SizedBox(height: 10),

                  CustomTextField(
                    controller: _thumbnailController,
                    label: "Or Paste Image / Webpage Link",
                    hint: "https://example.com/image.jpg or IMDb/Media URL",
                    prefixIcon: Icons.link_rounded,
                    onChanged: (val) {
                      setState(() {});
                      final clean = val.trim();
                      if (clean.startsWith('http') &&
                          clean.length > 15 &&
                          !clean.toLowerCase().endsWith('.jpg') &&
                          !clean.toLowerCase().endsWith('.jpeg') &&
                          !clean.toLowerCase().endsWith('.png') &&
                          !clean.toLowerCase().endsWith('.webp') &&
                          !_isExtractingImage) {
                        _extractImageFromPastedUrl(clean);
                      }
                    },
                    suffixIcon: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: _isExtractingImage
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primaryLight,
                                ),
                              ),
                            )
                          : IconButton(
                              icon: Icon(
                                Icons.auto_awesome_rounded,
                                color: AppColors.primaryLight,
                                size: 20,
                              ),
                              tooltip: "Extract Image URL from Web Link",
                              onPressed: () => _extractImageFromPastedUrl(),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Portrait / Vertical Cover vs Landscape Switch
            _buildOrientationToggle(),
            const SizedBox(height: 14),

            // Category Selection Dropdown
            Text(
              "Category",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedCategory,
                  isExpanded: true,
                  dropdownColor: AppColors.surface,
                  items: AppConstants.categories
                      .where((c) => c != "All")
                      .map((cat) => DropdownMenuItem(
                            value: cat,
                            child: Row(
                              children: [
                                if (cat == "18+ / Adult")
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 1),
                                    margin: const EdgeInsets.only(right: 6),
                                    decoration: BoxDecoration(
                                      color: AppColors.danger.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: AppColors.danger),
                                    ),
                                    child: const Text(
                                      "18+",
                                      style: TextStyle(
                                        color: AppColors.danger,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                Text(
                                  cat,
                                  style: TextStyle(
                                    color: cat == "18+ / Adult"
                                        ? AppColors.danger
                                        : AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedCategory = val);
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Album Selection Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Album / Collection",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    final created = await showCreateAlbumDialog(context);
                    if (created != null) {
                      setState(() {
                        _selectedAlbumId = created.id;
                        _selectedAlbumName = created.title;
                      });
                    }
                  },
                  child: Row(
                    children: [
                      Icon(Icons.add_circle_outline_rounded,
                          color: AppColors.primaryLight, size: 14),
                      SizedBox(width: 4),
                      Text(
                        "+ Create New Album",
                        style: TextStyle(
                          color: AppColors.primaryLight,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 🔍 Compact Album Search Bar & A-Z Index Strip Container
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Column(
                children: [
                  // 1. Compact Search Field
                  SizedBox(
                    height: 36,
                    child: TextField(
                      controller: _albumSearchController,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(color: Colors.white, fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: "Search album collection by title...",
                        hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                        prefixIcon: Icon(Icons.search_rounded, color: AppColors.primaryLight, size: 18),
                        suffixIcon: _albumSearchController.text.isNotEmpty
                            ? GestureDetector(
                                onTap: () {
                                  _albumSearchController.clear();
                                  setState(() {});
                                },
                                child: Icon(Icons.clear_rounded, color: AppColors.textMuted, size: 16),
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 10),
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // 2. A-Z Alphabet Filter Quick Chips
                  SizedBox(
                    height: 28,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _alphabets.length,
                      itemBuilder: (context, index) {
                        final letter = _alphabets[index];
                        final isSelected = _selectedAlbumAlphabet == letter;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedAlbumAlphabet = letter),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            margin: const EdgeInsets.only(right: 5),
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.primaryLight : AppColors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected ? AppColors.primaryLight : AppColors.glassBorder,
                              ),
                            ),
                            child: Text(
                              letter,
                              style: TextStyle(
                                color: isSelected ? Colors.white : AppColors.textSecondary,
                                fontSize: 11,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 📂 Filtered Album Tile List (Limited height container for dialogs)
            Consumer<AlbumProvider>(
              builder: (context, albumProvider, child) {
                final allAlbums = albumProvider.userAlbums;
                final query = _albumSearchController.text.trim().toLowerCase();

                // Filter logic: Search Query + Alphabet Filter
                List<AlbumModel> filteredAlbums = allAlbums;
                if (query.isNotEmpty) {
                  filteredAlbums = filteredAlbums.where((alb) {
                    return alb.title.toLowerCase().contains(query) ||
                        alb.description.toLowerCase().contains(query);
                  }).toList();
                }
                if (_selectedAlbumAlphabet != 'All') {
                  if (_selectedAlbumAlphabet == '#') {
                    filteredAlbums = filteredAlbums.where((alb) {
                      final first = alb.title.trim().isEmpty ? '' : alb.title.trim()[0];
                      return !RegExp(r'[a-zA-Z]').hasMatch(first);
                    }).toList();
                  } else {
                    filteredAlbums = filteredAlbums.where((alb) {
                      return alb.title
                          .trim()
                          .toLowerCase()
                          .startsWith(_selectedAlbumAlphabet.toLowerCase());
                    }).toList();
                  }
                }

                final List<Widget> tileWidgets = [];

                // Always show "None (Uncategorized)" tile when no filter or if it matches search
                if (query.isEmpty && _selectedAlbumAlphabet == 'All') {
                  tileWidgets.add(
                    _buildAlbumTile(
                      isSelected: _selectedAlbumId == null,
                      icon: Icons.folder_off_rounded,
                      iconColor: AppColors.textMuted,
                      title: "None (Uncategorized)",
                      subtitle: "Save without adding to any album",
                      badgeLabel: null,
                      badgeColor: null,
                      coverUrl: null,
                      onTap: () => setState(() {
                        _selectedAlbumId = null;
                        _selectedAlbumName = null;
                      }),
                    ),
                  );
                }

                if (filteredAlbums.isEmpty) {
                  tileWidgets.add(
                    Container(
                      padding: const EdgeInsets.all(12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.background.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        allAlbums.isEmpty
                            ? "No albums created yet. Tap '+ Create Album' above."
                            : "No albums match '${query.isNotEmpty ? query : _selectedAlbumAlphabet}'",
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  );
                } else {
                  final linkProvider = Provider.of<LinkProvider>(context, listen: false);
                  final allLinks = linkProvider.allRawLinks;
                  for (final alb in filteredAlbums) {
                    final isSelected = _selectedAlbumId == alb.id;
                    final cover = alb.getEffectiveCoverUrl(allLinks);
                    tileWidgets.add(
                      _buildAlbumTile(
                        isSelected: isSelected,
                        icon: alb.isPaid
                            ? Icons.workspace_premium_rounded
                            : alb.isPublic
                                ? Icons.folder_shared_rounded
                                : Icons.folder_special_rounded,
                        iconColor: alb.isPaid
                            ? Colors.amber
                            : alb.isPublic
                                ? AppColors.primaryLight
                                : AppColors.warningYellow,
                        title: alb.title,
                        subtitle: alb.description.isNotEmpty
                            ? alb.description
                            : "${alb.linkIds.length} videos • ${alb.isPublic ? 'Public' : 'Private'}",
                        badgeLabel: alb.isPaid
                            ? "₹${alb.price.toStringAsFixed(0)}"
                            : alb.isPublic
                                ? "PUBLIC"
                                : "PRIVATE",
                        badgeColor: alb.isPaid
                            ? Colors.amber
                            : alb.isPublic
                                ? AppColors.primaryLight
                                : AppColors.warningYellow,
                        coverUrl: cover,
                        onTap: () => setState(() {
                          _selectedAlbumId = alb.id;
                          _selectedAlbumName = alb.title;
                        }),
                      ),
                    );
                  }
                }

                return ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView(
                    shrinkWrap: true,
                    children: tileWidgets,
                  ),
                );
              },
            ),
            const SizedBox(height: 14),

            // Original URL Input
            CustomTextField(
              controller: _urlController,
              label: "Original URL",
              hint: "https://example.com/video",
              prefixIcon: Icons.link_rounded,
            ),
            const SizedBox(height: 14),

            // Description / Note Input
            CustomTextField(
              controller: _descController,
              label: "Description / Notes",
              hint: "Notes...",
              prefixIcon: Icons.notes_rounded,
              maxLines: 2,
            ),
            const SizedBox(height: 16),

            // Visibility Switch
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.background,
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
                          _isPublic ? Icons.public_rounded : Icons.lock_outline_rounded,
                          color: _isPublic ? AppColors.primaryLight : AppColors.warningYellow,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isPublic ? "Public Feed" : "Private Link",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                _isPublic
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
                    value: _isPublic,
                    activeThumbColor: AppColors.primaryLight,
                    onChanged: (val) => setState(() => _isPublic = val),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // Save Changes Button
            PrimaryGradientButton(
              text: "Save Changes",
              icon: Icons.check_circle_rounded,
              isLoading: _isSaving,
              onPressed: _saveChanges,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrientationToggle() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _isPortrait ? AppColors.primaryLight : AppColors.glassBorder,
          width: _isPortrait ? 1.5 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _isPortrait = !_isPortrait),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _isPortrait
                        ? AppColors.primary.withValues(alpha: 0.2)
                        : Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _isPortrait
                        ? Icons.crop_portrait_rounded
                        : Icons.crop_landscape_rounded,
                    color: _isPortrait
                        ? AppColors.primaryLight
                        : AppColors.textSecondary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            _isPortrait
                                ? "Portrait / Vertical Cover"
                                : "Landscape / Horizontal Cover",
                            style: TextStyle(
                              color: _isPortrait
                                  ? AppColors.primaryLight
                                  : AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: (_isPortrait ? AppColors.primaryLight : AppColors.textMuted).withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _isPortrait ? "3:4 Tall" : "16:9 Wide",
                              style: TextStyle(
                                color: _isPortrait ? AppColors.primaryLight : AppColors.textMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _isPortrait
                            ? "Card will show as tall vertical poster (for Reels, Shorts, Posters)"
                            : "Card will show as standard wide horizontal card (for Movies, Videos)",
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch(
                  value: _isPortrait,
                  onChanged: (v) => setState(() => _isPortrait = v),
                  activeThumbColor: AppColors.primaryLight,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/album_model.dart';
import '../models/link_model.dart';
import '../providers/album_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../services/playback_settings_service.dart';
import '../services/url_extractor_service.dart';
import '../utils/constants.dart';
import 'custom_button.dart';
import 'custom_text_field.dart';
import 'in_app_notification.dart';

class BulkExtractDialog extends StatefulWidget {
  final BulkExtractionResult extractionResult;
  final String originalUrl;
  final AlbumModel? targetAlbum;

  const BulkExtractDialog({
    super.key,
    required this.extractionResult,
    required this.originalUrl,
    this.targetAlbum,
  });

  static Future<void> show(
    BuildContext context, {
    required BulkExtractionResult result,
    required String originalUrl,
    AlbumModel? targetAlbum,
  }) async {
    await PlaybackSettingsService.loadSettings();
    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 680),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: BulkExtractDialog(
            extractionResult: result,
            originalUrl: originalUrl,
            targetAlbum: targetAlbum,
          ),
        ),
      ),
    );
  }

  @override
  State<BulkExtractDialog> createState() => _BulkExtractDialogState();
}

class _BulkExtractDialogState extends State<BulkExtractDialog> {
  late final Set<int> _selectedIndices;
  late final TextEditingController _albumTitleController;
  AlbumModel? _selectedExistingAlbum;
  bool _isCreatingNewAlbum = true;
  bool _saveAsSubAlbum = true;
  bool _isSaving = false;
  bool _isPublic = false;
  late String _selectedCategory;

  static const List<String> _quickCategories = [
    "General",
    "Movies",
    "Educational",
    "Music",
    "TV Series",
    "Anime",
    "Shorts / Reels",
    "18+ / Adult",
    "Gaming",
    "Entertainment",
    "Comedy",
    "Albums",
    "Documentary",
  ];

  @override
  void initState() {
    super.initState();
    _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
    if (widget.targetAlbum != null) {
      _isCreatingNewAlbum = false;
      _selectedExistingAlbum = widget.targetAlbum;
      _saveAsSubAlbum = true;
    }
    _loadSettings();
    _selectedIndices = Set<int>.from(
      List.generate(widget.extractionResult.items.length, (index) => index),
    );
    _albumTitleController = TextEditingController(
      text: widget.extractionResult.title.isNotEmpty
          ? widget.extractionResult.title
          : 'Extracted Album',
    );

    // Smart initial category detection
    final validPresets = AppConstants.categories.where((c) => c != "All").toList();
    String initialCat = UrlExtractorService.detectCategory(
      widget.originalUrl,
      widget.extractionResult.title,
    );
    if (widget.extractionResult.items.isNotEmpty) {
      final firstCat = widget.extractionResult.items.first.category;
      if (validPresets.contains(firstCat) && firstCat != "Movies") {
        initialCat = firstCat;
      }
    }

    if (!validPresets.contains(initialCat)) {
      initialCat = validPresets.contains('General') ? 'General' : validPresets.first;
    }
    _selectedCategory = initialCat;

    for (var item in widget.extractionResult.items) {
      if (!validPresets.contains(item.category) || item.category == "Movies") {
        item.category = UrlExtractorService.detectCategory(item.originalUrl, item.title);
      }
    }
  }

  void _updateBatchCategory(String newCat) {
    setState(() {
      _selectedCategory = newCat;
      for (var item in widget.extractionResult.items) {
        item.category = newCat;
      }
    });
  }

  void _showItemCategoryPicker(BuildContext context, int index) {
    final validPresets = AppConstants.categories.where((c) => c != "All").toList();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.category_rounded, color: AppColors.primaryLight, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Set Category for '${widget.extractionResult.items[index].title}'",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: validPresets.map((cat) {
                      final isSel = widget.extractionResult.items[index].category == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: isSel,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.background,
                        labelStyle: TextStyle(
                          color: isSel ? Colors.white : AppColors.textMuted,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12,
                        ),
                        onSelected: (val) {
                          if (val) {
                            setState(() {
                              widget.extractionResult.items[index].category = cat;
                            });
                            Navigator.pop(ctx);
                          }
                        },
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _loadSettings() async {
    await PlaybackSettingsService.loadSettings();
    if (mounted) {
      setState(() {
        _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
      });
    }
  }

  @override
  void dispose() {
    _albumTitleController.dispose();
    super.dispose();
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedIndices.length == widget.extractionResult.items.length) {
        _selectedIndices.clear();
      } else {
        _selectedIndices.addAll(
          List.generate(widget.extractionResult.items.length, (index) => index),
        );
      }
    });
  }

  void _showBulkDuplicatePromptDialog(int duplicateCount, int totalCount) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20.0,
          right: 20.0,
          top: 20.0,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24.0,
        ),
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
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "Duplicate Videos Detected!",
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              "$duplicateCount of $totalCount selected videos are already saved in your collection.",
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _saveBulkItems(skipDuplicates: true);
                    },
                    icon: Icon(Icons.fast_forward_rounded, size: 18, color: AppColors.primaryLight),
                    label: Text("Skip Duplicates (${totalCount - duplicateCount})"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryLight,
                      side: BorderSide(color: AppColors.primaryLight),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _saveBulkItems(forceUploadAll: true);
                    },
                    icon: const Icon(Icons.upload_rounded, size: 18),
                    label: Text("Force Upload ($totalCount)"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.amber.shade800,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveBulkItems({bool forceUploadAll = false, bool skipDuplicates = false}) async {
    if (_selectedIndices.isEmpty) {
      InAppNotification.show(
        context,
        message: "Please select at least 1 item to save.",
        type: NotificationType.warning,
      );
      return;
    }

    final authProvider = context.read<AuthProvider>();
    final linkProvider = context.read<LinkProvider>();
    final albumProvider = context.read<AlbumProvider>();
    final currentUser = authProvider.userModel;

    if (currentUser.uid.isEmpty) {
      InAppNotification.show(
        context,
        message: "You must be logged in to save links.",
        type: NotificationType.error,
      );
      return;
    }

    final selectedIndicesList = _selectedIndices.toList();
    final duplicateIndices = selectedIndicesList.where((i) {
      final item = widget.extractionResult.items[i];
      return linkProvider.isUrlAlreadySaved(item.originalUrl, mp4Url: item.extractedMp4Url);
    }).toList();

    if (duplicateIndices.isNotEmpty && !forceUploadAll && !skipDuplicates) {
      _showBulkDuplicatePromptDialog(duplicateIndices.length, selectedIndicesList.length);
      return;
    }

    final targetIndices = (skipDuplicates && duplicateIndices.isNotEmpty)
        ? selectedIndicesList.where((i) => !duplicateIndices.contains(i)).toList()
        : selectedIndicesList;

    if (targetIndices.isEmpty) {
      InAppNotification.show(
        context,
        message: "All selected items are already saved in your library!",
        type: NotificationType.info,
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      String targetAlbumId = '';
      String targetAlbumName = '';

      if (widget.targetAlbum != null) {
        if (_saveAsSubAlbum) {
          // Bulk uploading inside an existing album as a NEW SUB-ALBUM
          final subAlbumTitle = _albumTitleController.text.trim().isNotEmpty
              ? _albumTitleController.text.trim()
              : (widget.extractionResult.title.isNotEmpty
                  ? widget.extractionResult.title
                  : 'Sub Album');

          final createdSubAlbum = await albumProvider.createAlbum(
            userId: currentUser.uid,
            userName: currentUser.displayName,
            userAvatar: currentUser.photoUrl,
            title: subAlbumTitle,
            description: "Bulk uploaded sub-album",
            isPublic: _isPublic,
            coverUrl: widget.extractionResult.coverUrl,
            parentAlbumId: widget.targetAlbum!.id,
            parentAlbumTitle: widget.targetAlbum!.title,
          );
          targetAlbumId = createdSubAlbum.id;
          targetAlbumName = createdSubAlbum.title;
        } else {
          // Save DIRECTLY into widget.targetAlbum
          targetAlbumId = widget.targetAlbum!.id;
          targetAlbumName = widget.targetAlbum!.title;
        }
      } else if (_isCreatingNewAlbum) {
        final newAlbumName = _albumTitleController.text.trim().isNotEmpty
            ? _albumTitleController.text.trim()
            : 'Extracted Album';

        final created = await albumProvider.createAlbum(
          userId: currentUser.uid,
          userName: currentUser.displayName,
          userAvatar: currentUser.photoUrl,
          title: newAlbumName,
          description: "Bulk extracted album",
          isPublic: _isPublic,
          coverUrl: widget.extractionResult.coverUrl,
        );
        targetAlbumId = created.id;
        targetAlbumName = created.title;
      } else if (_selectedExistingAlbum != null) {
        if (_saveAsSubAlbum) {
          final subAlbumTitle = _albumTitleController.text.trim().isNotEmpty
              ? _albumTitleController.text.trim()
              : (widget.extractionResult.title.isNotEmpty
                  ? widget.extractionResult.title
                  : 'Sub Album');

          final createdSubAlbum = await albumProvider.createAlbum(
            userId: currentUser.uid,
            userName: currentUser.displayName,
            userAvatar: currentUser.photoUrl,
            title: subAlbumTitle,
            description: "Bulk uploaded sub-album",
            isPublic: _isPublic,
            coverUrl: widget.extractionResult.coverUrl,
            parentAlbumId: _selectedExistingAlbum!.id,
            parentAlbumTitle: _selectedExistingAlbum!.title,
          );
          targetAlbumId = createdSubAlbum.id;
          targetAlbumName = createdSubAlbum.title;
        } else {
          // Save DIRECTLY into selected existing album
          targetAlbumId = _selectedExistingAlbum!.id;
          targetAlbumName = _selectedExistingAlbum!.title;
        }
      }

      final List<String> createdLinkIds = [];

      for (final index in targetIndices) {
        final item = widget.extractionResult.items[index];
        final String effectiveOriginalUrl = (item.originalUrl.trim().isNotEmpty && item.originalUrl != widget.originalUrl)
            ? item.originalUrl.trim()
            : (item.extractedMp4Url != null && item.extractedMp4Url!.trim().isNotEmpty
                ? item.extractedMp4Url!.trim()
                : (item.thumbnailUrl.trim().isNotEmpty ? item.thumbnailUrl.trim() : widget.originalUrl.trim()));

        final newLink = LinkModel(
          id: '${DateTime.now().microsecondsSinceEpoch}_$index',
          userId: currentUser.uid,
          userName: currentUser.displayName,
          userAvatar: currentUser.photoUrl,
          title: item.title,
          originalUrl: effectiveOriginalUrl,
          extractedMp4Url: item.extractedMp4Url,
          thumbnailUrl: item.thumbnailUrl,
          category: item.category,
          isImage: item.isImage,
          createdAt: DateTime.now(),
          isPublic: _isPublic,
          albumId: targetAlbumId.isNotEmpty ? targetAlbumId : null,
          albumName: targetAlbumName.isNotEmpty ? targetAlbumName : null,
        );

        final saved = await linkProvider.addLink(newLink);
        if (saved) {
          createdLinkIds.add(newLink.id);
        }
      }

      // Associate links to target album/sub-album
      if (targetAlbumId.isNotEmpty) {
        final albumToUpdate = albumProvider.getAlbumById(targetAlbumId) ??
            AlbumModel(
              id: targetAlbumId,
              userId: currentUser.uid,
              title: targetAlbumName,
              createdAt: DateTime.now(),
            );

        // Calculate photo and video count deltas for propagation
        int photoDelta = 0;
        int videoDelta = 0;
        for (final index in _selectedIndices) {
          final item = widget.extractionResult.items[index];
          if (item.isImage) {
            photoDelta++;
          } else {
            videoDelta++;
          }
        }

        final updatedLinkIds = Set<String>.from(albumToUpdate.linkIds)..addAll(createdLinkIds);
        final updatedAlbum = albumToUpdate.copyWith(
          linkIds: updatedLinkIds.toList(),
          coverUrl: albumToUpdate.coverUrl.isEmpty ? widget.extractionResult.coverUrl : null,
        );
        await albumProvider.updateAlbum(updatedAlbum);

        // Propagate video/photo count increment up the parent hierarchy
        await albumProvider.propagateCountDeltas(
          targetAlbumId,
          deltaVideos: videoDelta,
          deltaPhotos: photoDelta,
        );
      }

      if (mounted) {
        Navigator.pop(context);
        InAppNotification.show(
          context,
          message: _saveAsSubAlbum && (widget.targetAlbum != null || (!_isCreatingNewAlbum && _selectedExistingAlbum != null))
              ? "Successfully created sub-album '$targetAlbumName' with ${_selectedIndices.length} items!"
              : "Successfully saved ${_selectedIndices.length} items to album '$targetAlbumName'!",
          type: NotificationType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        InAppNotification.show(
          context,
          message: "Error saving bulk items: ${e.toString()}",
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }



  @override
  Widget build(BuildContext context) {
    final albumProvider = context.watch<AlbumProvider>();
    final userAlbums = albumProvider.userAlbums;
    final totalItems = widget.extractionResult.items.length;
    final isAllSelected = _selectedIndices.length == totalItems;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 10,
        top: 12,
        left: 16,
        right: 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle Bar
          Center(
            child: Container(
              width: 40,
              height: 4.5,
              decoration: BoxDecoration(
                color: AppColors.glassBorder.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Dialog Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.collections_bookmark_rounded,
                    color: AppColors.primaryLight, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Bulk Album Extractor",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      "${widget.extractionResult.videoCount} Videos • ${widget.extractionResult.imageCount} Images",
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: AppColors.textMuted),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Album Destination Selector
          if (widget.targetAlbum != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Target Album: '${widget.targetAlbum!.title}'",
                    style: TextStyle(
                      color: AppColors.primaryLight,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          avatar: const Icon(Icons.folder_rounded, size: 16),
                          label: const Center(child: Text("New Sub-Album")),
                          selected: _saveAsSubAlbum,
                          showCheckmark: false,
                          selectedColor: AppColors.primary,
                          labelStyle: TextStyle(
                            color: _saveAsSubAlbum ? Colors.white : AppColors.textMuted,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                          onSelected: (val) {
                            setState(() => _saveAsSubAlbum = true);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          avatar: const Icon(Icons.folder_open_rounded, size: 16),
                          label: const Center(child: Text("Direct in Album")),
                          selected: !_saveAsSubAlbum,
                          showCheckmark: false,
                          selectedColor: AppColors.primary,
                          labelStyle: TextStyle(
                            color: !_saveAsSubAlbum ? Colors.white : AppColors.textMuted,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                          onSelected: (val) {
                            setState(() => _saveAsSubAlbum = false);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_saveAsSubAlbum)
                    CustomTextField(
                      controller: _albumTitleController,
                      label: "Sub-Album Title",
                      hint: "Enter sub-album title",
                      prefixIcon: Icons.folder_special_rounded,
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.glassBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline_rounded, color: AppColors.primaryLight, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Items will be saved directly inside '${widget.targetAlbum!.title}'",
                              style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            )
          else
            Container(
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
                    children: [
                      ChoiceChip(
                        label: const Text("New Album"),
                        selected: _isCreatingNewAlbum,
                        selectedColor: AppColors.primary,
                        onSelected: (val) {
                          setState(() {
                            _isCreatingNewAlbum = true;
                            _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
                          });
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text("Existing (${userAlbums.length})"),
                        selected: !_isCreatingNewAlbum,
                        selectedColor: AppColors.primary,
                        onSelected: (val) {
                          if (userAlbums.isNotEmpty) {
                            setState(() {
                              _isCreatingNewAlbum = false;
                              _selectedExistingAlbum ??= userAlbums.first;
                            });
                          } else {
                            InAppNotification.show(
                              context,
                              message: "No existing albums found. Creating new album.",
                              type: NotificationType.info,
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_isCreatingNewAlbum) ...[
                    CustomTextField(
                      controller: _albumTitleController,
                      label: "Album Title",
                      hint: "Enter album title",
                      prefixIcon: Icons.folder_rounded,
                    ),
                  ] else ...[
                    DropdownButtonFormField<AlbumModel>(
                      initialValue: _selectedExistingAlbum,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: AppColors.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: AppColors.glassBorder),
                        ),
                      ),
                      dropdownColor: AppColors.surface,
                      items: userAlbums.map((album) {
                        return DropdownMenuItem<AlbumModel>(
                          value: album,
                          child: Text(
                            album.title,
                            style: TextStyle(color: AppColors.textPrimary),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() {
                          _selectedExistingAlbum = val;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        ChoiceChip(
                          avatar: const Icon(Icons.create_new_folder_rounded, size: 15),
                          label: const Text("Sub-Album", style: TextStyle(fontSize: 12)),
                          selected: _saveAsSubAlbum,
                          selectedColor: AppColors.primary,
                          onSelected: (val) {
                            setState(() => _saveAsSubAlbum = true);
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          avatar: const Icon(Icons.folder_open_rounded, size: 15),
                          label: const Text("Direct Save", style: TextStyle(fontSize: 12)),
                          selected: !_saveAsSubAlbum,
                          selectedColor: AppColors.primary,
                          onSelected: (val) {
                            setState(() => _saveAsSubAlbum = false);
                          },
                        ),
                      ],
                    ),
                    if (_saveAsSubAlbum) ...[
                      const SizedBox(height: 10),
                      CustomTextField(
                        controller: _albumTitleController,
                        label: "Sub-Album Title",
                        hint: "Enter sub-album title",
                        prefixIcon: Icons.folder_special_rounded,
                      ),
                    ],
                  ],
                ],
              ),
            ),

          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                Icon(
                  _isPublic ? Icons.public_rounded : Icons.lock_outline_rounded,
                  color: _isPublic ? AppColors.primaryLight : AppColors.warningYellow,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isPublic ? "Public Album & Links (Default)" : "Private Album & Links (Default)",
                        style: TextStyle(
                          color: _isPublic ? AppColors.primaryLight : AppColors.warningYellow,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        _isPublic ? "Visible to public feeds" : "Only visible in your private library",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _isPublic,
                  onChanged: (val) => setState(() => _isPublic = val),
                  activeThumbColor: AppColors.primaryLight,
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),
          // Category Selector Container for Bulk Upload
          Container(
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
                  children: [
                    Icon(Icons.category_rounded, color: AppColors.primaryLight, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      "Category for Bulk Items",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        _selectedCategory,
                        style: TextStyle(
                          color: AppColors.primaryLight,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: AppConstants.categories.where((c) => c != "All").contains(_selectedCategory)
                      ? _selectedCategory
                      : AppConstants.categories.where((c) => c != "All").first,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.glassBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.glassBorder),
                    ),
                  ),
                  dropdownColor: AppColors.surface,
                  items: AppConstants.categories.where((c) => c != "All").map((cat) {
                    return DropdownMenuItem<String>(
                      value: cat,
                      child: Text(
                        cat,
                        style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                      ),
                    );
                  }).toList(),
                  onChanged: (newCat) {
                    if (newCat != null) {
                      _updateBatchCategory(newCat);
                    }
                  },
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 32,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _quickCategories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, idx) {
                      final cat = _quickCategories[idx];
                      final isSel = _selectedCategory == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: isSel,
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.surface,
                        labelStyle: TextStyle(
                          color: isSel ? Colors.white : AppColors.textMuted,
                          fontSize: 11,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                        ),
                        onSelected: (val) {
                          if (val) _updateBatchCategory(cat);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Summary Banner if any items are already saved
          Builder(
            builder: (context) {
              final linkProvider = context.watch<LinkProvider>();
              final savedCount = widget.extractionResult.items.where((it) {
                return linkProvider.isUrlAlreadySaved(it.originalUrl, mp4Url: it.extractedMp4Url);
              }).length;

              if (savedCount > 0) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "$savedCount of $totalItems videos are already saved in your library.",
                          style: const TextStyle(color: Colors.amber, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),

          // Items Selection Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Extracted Items (${_selectedIndices.length} / $totalItems)",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              TextButton.icon(
                onPressed: _toggleSelectAll,
                icon: Icon(
                  isAllSelected ? Icons.deselect_rounded : Icons.select_all_rounded,
                  size: 18,
                  color: AppColors.primaryLight,
                ),
                label: Text(
                  isAllSelected ? "Deselect All" : "Select All",
                  style: TextStyle(color: AppColors.primaryLight, fontSize: 13),
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          // Items Grid List
          Expanded(
            child: GridView.builder(
              physics: const BouncingScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.45,
              ),
              itemCount: totalItems,
              itemBuilder: (context, index) {
                final item = widget.extractionResult.items[index];
                final isSelected = _selectedIndices.contains(index);
                final linkProvider = context.watch<LinkProvider>();
                final isAlreadySaved = linkProvider.isUrlAlreadySaved(item.originalUrl, mp4Url: item.extractedMp4Url);

                return GestureDetector(
                  onTap: () {
                    setState(() {
                      if (isSelected) {
                        _selectedIndices.remove(index);
                      } else {
                        _selectedIndices.add(index);
                      }
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? AppColors.primaryLight : AppColors.glassBorder,
                        width: isSelected ? 2.0 : 1.0,
                      ),
                    ),
                    child: Stack(
                      children: [
                        // Thumbnail Image
                        Positioned.fill(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: item.thumbnailUrl.isNotEmpty
                                ? Image.network(
                                    item.thumbnailUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Center(
                                      child: Icon(Icons.image_rounded, color: AppColors.textMuted),
                                    ),
                                  )
                                : Container(
                                    color: AppColors.surface,
                                    child: Center(
                                      child: Icon(Icons.videocam_rounded, color: AppColors.textMuted),
                                    ),
                                  ),
                          ),
                        ),

                        // Overlay Gradient
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              gradient: LinearGradient(
                                colors: [
                                  Colors.black.withValues(alpha: 0.6),
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.8),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),

                        // Checkbox Badge
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black54,
                            ),
                            child: Icon(
                              isSelected
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: isSelected ? AppColors.primaryLight : Colors.white70,
                              size: 22,
                            ),
                          ),
                        ),

                        // Media Type Badge (Video vs Image)
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: item.isImage ? Colors.blue.withValues(alpha: 0.8) : Colors.purple.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.isImage ? Icons.image_rounded : Icons.play_arrow_rounded,
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  item.isImage ? 'IMAGE' : 'VIDEO',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Already Saved Badge Pill
                        if (isAlreadySaved)
                          Positioned(
                            bottom: 28,
                            left: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade900.withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.amber, width: 0.8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.warning_amber_rounded, size: 10, color: Colors.amberAccent),
                                  SizedBox(width: 3),
                                  Text(
                                    "Already Saved",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Category Badge Pill (Tap to customize single item category)
                        Positioned(
                          top: 28,
                          left: 6,
                          child: GestureDetector(
                            onTap: () => _showItemCategoryPicker(context, index),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.75),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppColors.primaryLight.withValues(alpha: 0.6),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.label_rounded, size: 10, color: AppColors.primaryLight),
                                  const SizedBox(width: 3),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 75),
                                    child: Text(
                                      item.category,
                                      style: TextStyle(
                                        color: AppColors.primaryLight,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Icon(Icons.arrow_drop_down_rounded, size: 12, color: AppColors.primaryLight),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // Bottom Title
                        Positioned(
                          bottom: 6,
                          left: 6,
                          right: 6,
                          child: Text(
                            item.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 6),

          // Submit Button
          PrimaryGradientButton(
            text: "Save Selected (${_selectedIndices.length}) Items to App Album",
            icon: Icons.download_done_rounded,
            isLoading: _isSaving,
            onPressed: _saveBulkItems,
          ),
        ],
      ),
    );
  }
}
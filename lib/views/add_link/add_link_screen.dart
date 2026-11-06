import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../models/album_model.dart';
import '../../models/link_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/album_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/duplicate_detector_service.dart';
import '../../services/r2_storage_service.dart';
import '../../services/url_extractor_service.dart';
import '../../services/playback_settings_service.dart';
import '../../utils/constants.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/create_album_dialog.dart';
import '../../widgets/bulk_extract_dialog.dart';
import '../../widgets/duplicate_video_dialog.dart';
import '../../widgets/edit_link_dialog.dart';
import '../../widgets/in_app_notification.dart';
import '../player/video_player_screen.dart';

class AddLinkScreen extends StatefulWidget {
  const AddLinkScreen({super.key});

  @override
  State<AddLinkScreen> createState() => _AddLinkScreenState();
}

class _AddLinkScreenState extends State<AddLinkScreen> {
  final _formKey = GlobalKey<FormState>();
  final _urlController = TextEditingController();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _thumbnailController = TextEditingController();
  final _albumSearchController = TextEditingController();
  final _categoryController = TextEditingController();

  static const List<String> _alphabets = [
    'All', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
    'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', '#'
  ];
  String _selectedAlbumAlphabet = 'All';

  String _selectedCategory = "General";
  bool _isCategoryManuallySelected = false;
  String? _selectedAlbumId;
  String? _selectedAlbumName;
  bool _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
  bool _isSaving = false;
  bool _isExtracting = false;
  bool _isUploadingThumbnail = false;
  bool _showImageUrlField = false;

  String? _extractedMp4Url;
  String? _extractedThumbnail;
  String? _extractedTitle;
  String? _extractedDuration;
  String? _extractedUploadDate;
  String? _extractMessage;
  bool _extractSuccess = false;
  LinkModel? _existingSavedLink;
  bool _isPortrait = false;

  Timer? _urlDebounceTimer;

  @override
  void initState() {
    super.initState();
    _categoryController.text = _selectedCategory;
    _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
    _loadSettings();
    _thumbnailController.addListener(_handleThumbnailUrlChange);
    _urlController.addListener(_handleUrlChange);
    _titleController.addListener(_handleTitleChange);
  }

  Future<void> _loadSettings() async {
    await PlaybackSettingsService.loadSettings();
    if (!mounted) return;
    setState(() {
      _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
    });
  }

  void _handleTitleChange() {
    final title = _titleController.text.trim();
    final url = _urlController.text.trim();
    if (title.isNotEmpty || url.isNotEmpty) {
      final detected = _detectCategory(url, title);
      if (detected == "18+ / Adult" || !_isCategoryManuallySelected) {
        setState(() {
          _selectedCategory = detected;
          _categoryController.text = detected;
        });
      }
    }
  }

  void _handleUrlChange() async {
    final text = _urlController.text.trim();
    if (text.isEmpty) {
      if (_existingSavedLink != null) {
        setState(() {
          _existingSavedLink = null;
        });
      }
      return;
    }

    final detected = _detectCategory(text, _titleController.text.trim());
    if (detected == "18+ / Adult" || !_isCategoryManuallySelected) {
      setState(() {
        _selectedCategory = detected;
        _categoryController.text = detected;
      });
    }

    final match = await DuplicateDetectorService.detectDuplicate(
      context,
      text,
      checkRemoteFirestore: false,
    );
    final existing = match?.link;
    if (mounted && existing != _existingSavedLink) {
      setState(() {
        _existingSavedLink = existing;
        if (existing != null) {
          _extractMessage = "Already saved: ${match?.locationDisplay}";
          _extractSuccess = true;
        }
      });
    }
  }

  void _handleThumbnailUrlChange() {
    final text = _thumbnailController.text.trim();
    if (text.isEmpty) return;
    final ytThumb = UrlExtractorService.getYouTubeThumbnail(text);
    if (ytThumb.isNotEmpty && text != ytThumb) {
      _thumbnailController.value = TextEditingValue(
        text: ytThumb,
        selection: TextSelection.collapsed(offset: ytThumb.length),
      );
    }
  }

  @override
  void dispose() {
    _urlDebounceTimer?.cancel();
    _thumbnailController.removeListener(_handleThumbnailUrlChange);
    _urlController.removeListener(_handleUrlChange);
    _titleController.removeListener(_handleTitleChange);
    _urlController.dispose();
    _titleController.dispose();
    _descController.dispose();
    _thumbnailController.dispose();
    _categoryController.dispose();
    _albumSearchController.dispose();
    super.dispose();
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
        setState(() {});
        InAppNotification.show(
          context,
          title: "Cover Uploaded",
          message: "Video cover uploaded to Cloudflare R2!",
          type: NotificationType.success,
        );
      } else if (mounted) {
        InAppNotification.show(
          context,
          title: "Storage Notice",
          message: "R2 storage not configured. Enter image URL directly.",
          type: NotificationType.warning,
        );
      }
    } catch (e) {
      debugPrint("Upload thumbnail error: $e");
    } finally {
      if (mounted) setState(() => _isUploadingThumbnail = false);
    }
  }

  String _detectCategory(String url, String title) {
    return UrlExtractorService.detectCategory(url, title);
  }

  void _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data != null && data.text != null && data.text!.trim().isNotEmpty) {
      final pastedText = data.text!.trim();
      final urls = UrlExtractorService.extractAllUrlsFromText(pastedText);
      final effectiveUrl = urls.isNotEmpty ? urls.first : pastedText;
      _urlController.text = effectiveUrl;
      setState(() {
        _extractedMp4Url = null;
        _extractedThumbnail = null;
        _extractedTitle = null;
        _extractedDuration = null;
        _extractedUploadDate = null;
        _existingSavedLink = null;
        _extractMessage = null;
      });
      if (mounted) {
        InAppNotification.show(
          context,
          title: "Link Pasted",
          message: "Extracting video details & stream...",
          type: NotificationType.info,
        );
      }
      _extractMp4Url();
    } else {
      if (mounted) {
        InAppNotification.show(
          context,
          title: "Clipboard Empty",
          message: "Clipboard does not contain any link text",
          type: NotificationType.warning,
        );
      }
    }
  }

  Future<void> _extractMp4Url() async {
    final rawUrl = _urlController.text.trim();
    if (rawUrl.isEmpty) {
      InAppNotification.show(
        context,
        title: "URL Required",
        message: "Please enter or paste a valid video URL first",
        type: NotificationType.error,
      );
      return;
    }

    final parsed = UrlExtractorService.extractAllUrlsFromText(rawUrl);
    final url = parsed.isNotEmpty ? parsed.first : rawUrl;
    if (url != rawUrl) {
      _urlController.text = url;
    }

    final duplicateMatch = await DuplicateDetectorService.detectDuplicate(
      context,
      url,
    );

    if (duplicateMatch != null) {
      _existingSavedLink = duplicateMatch.link;
      if (mounted) {
        final proceed = await DuplicateVideoDialog.show(
          context,
          match: duplicateMatch,
          inputUrl: url,
        );
        if (!proceed) {
          setState(() {
            _isExtracting = false;
            _extractMessage = "Already saved: ${duplicateMatch.locationDisplay}";
          });
          return;
        }
      }
    }

    final isAlreadySaved = duplicateMatch != null;

    setState(() {
      _isExtracting = true;
      _extractMessage = isAlreadySaved
          ? "Already saved in your library!"
          : "Connecting to Go Server & extracting stream...";
    });

    final parsedUrls = UrlExtractorService.extractAllUrlsFromText(url);
    if (parsedUrls.length > 1) {
      setState(() => _isExtracting = false);
      final bulkResult = UrlExtractorService.createBulkResultFromUrls(parsedUrls);
      AlbumModel? targetAlbum;
      if (!mounted) return;
      if (_selectedAlbumId != null && _selectedAlbumId!.isNotEmpty) {
        targetAlbum = context.read<AlbumProvider>().getAlbumById(_selectedAlbumId!);
      }
      await BulkExtractDialog.show(
        context,
        result: bulkResult,
        originalUrl: parsedUrls.first,
        targetAlbum: targetAlbum,
      );
      return;
    }

    if (UrlExtractorService.isVidCloudStyle(url)) {
      final bulkResult = await UrlExtractorService.extractVidCloudLectures(url);
      if (bulkResult.success && mounted) {
        setState(() => _isExtracting = false);
        AlbumModel? targetAlbum;
        if (_selectedAlbumId != null && _selectedAlbumId!.isNotEmpty) {
          targetAlbum = context.read<AlbumProvider>().getAlbumById(_selectedAlbumId!);
        }
        await BulkExtractDialog.show(
          context,
          result: bulkResult,
          originalUrl: url,
          targetAlbum: targetAlbum,
        );
        return;
      }
    }

    if (UrlExtractorService.isMkvFunStyle(url)) {
      final bulkResult = await UrlExtractorService.extractMkvFunEpisodes(url);
      if (bulkResult.success && bulkResult.items.isNotEmpty && mounted) {
        setState(() => _isExtracting = false);
        AlbumModel? targetAlbum;
        if (_selectedAlbumId != null && _selectedAlbumId!.isNotEmpty) {
          targetAlbum = context.read<AlbumProvider>().getAlbumById(_selectedAlbumId!);
        }
        await BulkExtractDialog.show(
          context,
          result: bulkResult,
          originalUrl: url,
          targetAlbum: targetAlbum,
        );
        return;
      }
    }

    if (url.contains('/album/') ||
        url.contains('/user/') ||
        url.contains('/gallery/') ||
        url.contains('hotpic')) {
      final bulkResult = await UrlExtractorService.extractBulkAlbum(url);
      if (bulkResult.success && bulkResult.items.isNotEmpty && mounted) {
        setState(() => _isExtracting = false);
        AlbumModel? targetAlbum;
        if (_selectedAlbumId != null && _selectedAlbumId!.isNotEmpty) {
          targetAlbum = context.read<AlbumProvider>().getAlbumById(_selectedAlbumId!);
        }
        await BulkExtractDialog.show(
          context,
          result: bulkResult,
          originalUrl: url,
          targetAlbum: targetAlbum,
        );
        return;
      }
    }

    final result = await UrlExtractorService.extractMediaUrl(url);

    if (!mounted) return;

    final titleExtracted = result.title ?? '';
    String autoCat = (result.category != null &&
            result.category!.trim().isNotEmpty &&
            result.category != "Direct Media" &&
            result.category != "Video")
        ? result.category!.trim()
        : _detectCategory(url, titleExtracted);

    if (autoCat.toLowerCase().contains("adult") || autoCat.toLowerCase().contains("18+")) {
      autoCat = "18+ / Adult";
    } else {
      final validPresets = AppConstants.categories.where((c) => c != "All").toList();
      autoCat = validPresets.firstWhere(
        (p) => p.toLowerCase() == autoCat.toLowerCase(),
        orElse: () => _detectCategory(url, titleExtracted),
      );
    }

    String permanentThumb = '';
    if (result.thumbnailUrl != null && result.thumbnailUrl!.trim().isNotEmpty) {
      permanentThumb = UrlExtractorService.cleanThumbnailUrl(result.thumbnailUrl!, originalUrl: url);
    } else {
      final ytThumb = UrlExtractorService.getYouTubeThumbnail(url);
      if (ytThumb.isNotEmpty) {
        permanentThumb = ytThumb;
      }
    }

    final lowerUrl = url.toLowerCase();
    final lowerCat = autoCat.toLowerCase();
    final bool isVerticalAuto = lowerUrl.contains('/shorts/') ||
        lowerUrl.contains('/reel/') ||
        lowerUrl.contains('tiktok') ||
        lowerUrl.contains('instagr.am') ||
        lowerUrl.contains('pinterest') ||
        lowerUrl.contains('pin.it') ||
        lowerCat.contains('shorts') ||
        lowerCat.contains('reels') ||
        lowerCat.contains('tiktok');

    final bool hasMetadata = titleExtracted.isNotEmpty || permanentThumb.isNotEmpty;

    setState(() {
      _isExtracting = false;
      _selectedCategory = autoCat;
      _categoryController.text = autoCat;
      _isPortrait = isVerticalAuto;
      _extractSuccess = result.success || result.extractedMp4Url != null || hasMetadata;
      _extractMessage = isAlreadySaved
          ? "Already saved in your library!"
          : (result.extractedMp4Url != null
              ? "⚡ Stream extracted via Go Engine! Category set to '$autoCat'."
              : (hasMetadata
                  ? "✨ Video metadata extracted! Category set to '$autoCat'."
                  : "Details resolved. Category set to '$autoCat'."));

      _extractedMp4Url = (result.extractedMp4Url != null &&
              UrlExtractorService.shouldSaveExtractedUrl(result.extractedMp4Url!))
          ? result.extractedMp4Url
          : null;

      if (titleExtracted.isNotEmpty) {
        _titleController.text = titleExtracted;
        _extractedTitle = titleExtracted;
      }

      if (permanentThumb.isNotEmpty) {
        _extractedThumbnail = permanentThumb;
        _thumbnailController.text = permanentThumb;
      }

      if (result.duration != null && result.duration!.isNotEmpty) {
        _extractedDuration = result.duration;
      }
      if (result.videoUploadDate != null && result.videoUploadDate!.isNotEmpty) {
        _extractedUploadDate = result.videoUploadDate;
      }
    });

    if ((result.success || hasMetadata) && mounted) {
      InAppNotification.show(
        context,
        title: result.extractedMp4Url != null ? "⚡ Stream Extracted" : "✨ Video Info Extracted",
        message: titleExtracted.isNotEmpty ? titleExtracted : "Video ready to play & save",
        type: NotificationType.success,
      );
    }
  }

  void _saveLink({bool forceSave = false}) async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      final rawUrl = _urlController.text.trim();
      final parsedUrls = UrlExtractorService.extractAllUrlsFromText(rawUrl);
      if (parsedUrls.length > 1) {
        setState(() => _isSaving = false);
        final bulkResult = UrlExtractorService.createBulkResultFromUrls(parsedUrls);
        AlbumModel? targetAlbum;
        if (_selectedAlbumId != null && _selectedAlbumId!.isNotEmpty) {
          targetAlbum = context.read<AlbumProvider>().getAlbumById(_selectedAlbumId!);
        }
        await BulkExtractDialog.show(
          context,
          result: bulkResult,
          originalUrl: parsedUrls.first,
          targetAlbum: targetAlbum,
        );
        return;
      }

      final linkProvider = context.read<LinkProvider>();

      if (!forceSave) {
        final duplicateMatch = await DuplicateDetectorService.detectDuplicate(
          context,
          rawUrl,
          mp4Url: _extractedMp4Url,
        );
        if (duplicateMatch != null) {
          setState(() {
            _isSaving = false;
            _existingSavedLink = duplicateMatch.link;
            _extractMessage = "Already saved: ${duplicateMatch.locationDisplay}";
            _extractSuccess = true;
          });
          if (mounted) {
            final proceed = await DuplicateVideoDialog.show(
              context,
              match: duplicateMatch,
              inputUrl: rawUrl,
            );
            if (!proceed) return;
          }
        }
      }

      String title = _titleController.text.trim();
      String? mp4Url = _extractedMp4Url;
      String? thumbUrl = _thumbnailController.text.trim().isNotEmpty
          ? _thumbnailController.text.trim()
          : _extractedThumbnail;

      if (thumbUrl == null || thumbUrl.isEmpty || title.isEmpty) {
        final extractResult = await UrlExtractorService.extractMediaUrl(rawUrl);
        if (!mounted) return;
        final gotUrl = extractResult.extractedMp4Url;
        mp4Url ??= (gotUrl != null && UrlExtractorService.shouldSaveExtractedUrl(gotUrl)) ? gotUrl : null;
        if (title.isEmpty && extractResult.title != null) {
          title = extractResult.title!;
        }
        if ((thumbUrl == null || thumbUrl.isEmpty) && extractResult.thumbnailUrl != null) {
          thumbUrl = extractResult.thumbnailUrl;
        }
      }

      if (thumbUrl != null && thumbUrl.isNotEmpty) {
        if (rawUrl.contains('pornhub') || thumbUrl.contains('phncdn')) {
          final vkMatch = RegExp(r'viewkey=([a-zA-Z0-9]+)').firstMatch(rawUrl);
          final vk = vkMatch?.group(1) ?? '';
          thumbUrl = await UrlExtractorService.ensurePermanentThumbnail(thumbUrl, keyId: vk);
          if (!mounted) return;
        }
      }

      final validPresets = AppConstants.categories.where((c) => c != "All").toList();
      final finalCategory = validPresets.contains(_selectedCategory)
          ? _selectedCategory
          : "General";

      if (!mounted) return;
      final user = context.read<AuthProvider>().userModel;
      final albumProvider = context.read<AlbumProvider>();
      final isManualCustomThumb = _thumbnailController.text.trim().isNotEmpty &&
          _thumbnailController.text.trim() != _extractedThumbnail;
      final isManualCustomTitle = _titleController.text.trim().isNotEmpty &&
          _titleController.text.trim() != _extractedTitle;

      final newLink = LinkModel(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        userId: user.uid,
        userName: user.displayName,
        userAvatar: user.photoUrl,
        title: title.isNotEmpty ? title : "Saved Video Link",
        description: _descController.text.trim(),
        originalUrl: rawUrl,
        extractedMp4Url: mp4Url,
        thumbnailUrl: thumbUrl ?? '',
        category: finalCategory,
        isPublic: _isPublic,
        createdAt: DateTime.now(),
        isPortrait: _isPortrait,
        albumId: _selectedAlbumId,
        albumName: _selectedAlbumName,
        hasCustomThumbnail: isManualCustomThumb,
        hasCustomTitle: isManualCustomTitle,
        duration: _extractedDuration,
        videoUploadDate: _extractedUploadDate,
      );

      final success = await linkProvider.addLink(newLink);

      if (_selectedAlbumId != null && _selectedAlbumId!.isNotEmpty) {
        await albumProvider.addLinkToAlbum(_selectedAlbumId!, newLink.id, isImage: newLink.isImage);
      }

      if (mounted) {
        InAppNotification.show(
          context,
          title: "Link Saved Successfully",
          message: success
              ? "Saved to ${_isPublic ? 'Public Feed' : 'Private Collection'}! Ready for playback."
              : "Saved locally to your device.",
          type: NotificationType.success,
        );

        _urlController.clear();
        _titleController.clear();
        _descController.clear();
        _thumbnailController.clear();
        setState(() {
          _extractedMp4Url = null;
          _extractedThumbnail = null;
          _extractedDuration = null;
          _extractedUploadDate = null;
          _extractMessage = null;
          _selectedAlbumId = null;
          _selectedAlbumName = null;
          _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
        });
      }
    } catch (e) {
      debugPrint("Error saving link: $e");
      if (mounted) {
        InAppNotification.show(
          context,
          title: "Error Saving Link",
          message: "An unexpected error occurred while saving.",
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    final linkProvider = context.watch<LinkProvider>();
    final isLight = Theme.of(context).brightness == Brightness.light;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "Add & Save Video Link",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: isLight ? Colors.white : AppColors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
          statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          tooltip: "Back",
          onPressed: () => Navigator.maybePop(context),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: InkWell(
                onTap: _isSaving ? null : _saveLink,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_rounded, color: Colors.white, size: 16),
                            SizedBox(width: 4),
                            Text(
                              "Save",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            color: isLight
                ? const Color(0xFFE2E8F0)
                : AppColors.glassBorder.withValues(alpha: 0.5),
            height: 1,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── GO SERVER ENGINE STATUS BANNER CARD ──────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isLight
                        ? const Color(0xFFF0FDF4)
                        : const Color(0xFF132A22),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isLight
                          ? const Color(0xFFBBF7D0)
                          : const Color(0xFF10B981).withValues(alpha: 0.35),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: isLight ? 0.18 : 0.25),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.bolt_rounded, color: Color(0xFF10B981), size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    "Go Video Extraction Engine",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF10B981).withValues(alpha: isLight ? 0.15 : 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.4),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: const Text(
                                    "PORT :8080 READY",
                                    style: TextStyle(
                                      color: Color(0xFF10B981),
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "Direct MP4/HLS extraction, auto-cover & ad-free streaming proxy.",
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── SECTION 1: TARGET URL & STREAM EXTRACTION ────────────────
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 20, bottom: 8),
                  child: Text(
                    "TARGET URL & EXTRACTION",
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: isLight ? Colors.white : AppColors.cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder,
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isLight ? 0.04 : 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                        child: CustomTextField(
                          controller: _urlController,
                          label: "Target Video / Web Page URL",
                          hint: "https://... (YouTube, Vimeo, Dailymotion, or Web Link)",
                          prefixIcon: Icons.link_rounded,
                          maxLines: 2,
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_urlController.text.trim().isNotEmpty)
                                IconButton(
                                  icon: Icon(Icons.clear_rounded, color: AppColors.textSecondary, size: 18),
                                  tooltip: "Clear URL",
                                  onPressed: () {
                                    _urlController.clear();
                                    setState(() {
                                      _extractedMp4Url = null;
                                      _extractedThumbnail = null;
                                      _extractMessage = null;
                                      _existingSavedLink = null;
                                    });
                                  },
                                ),
                              IconButton(
                                icon: Icon(Icons.content_paste_rounded, color: AppColors.primary, size: 18),
                                tooltip: "Paste from Clipboard",
                                onPressed: _pasteFromClipboard,
                              ),
                            ],
                          ),
                          onChanged: (val) {
                            setState(() {});
                            _urlDebounceTimer?.cancel();
                            final trimmed = val.trim();
                            if (trimmed.length > 10 &&
                                (trimmed.contains('http://') || trimmed.contains('https://'))) {
                              _urlDebounceTimer = Timer(const Duration(milliseconds: 900), () {
                                if (!_isExtracting && mounted) {
                                  _extractMp4Url();
                                }
                              });
                            }
                          },
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return "Please enter a valid video link";
                            }
                            return null;
                          },
                        ),
                      ),
                      Divider(color: isLight ? const Color(0xFFF1F5F9) : AppColors.glassBorder, height: 1),

                      // Action Button Row inside Card
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 42,
                                child: OutlinedButton.icon(
                                  onPressed: _pasteFromClipboard,
                                  icon: Icon(Icons.content_paste_go_rounded, size: 16, color: AppColors.textPrimary),
                                  label: Text(
                                    "Paste & Extract",
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: AppColors.textPrimary),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                      color: isLight ? const Color(0xFFCBD5E1) : AppColors.glassBorder,
                                      width: 1,
                                    ),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    backgroundColor: isLight ? const Color(0xFFF8FAFC) : AppColors.surfaceLight,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SizedBox(
                                height: 42,
                                child: ElevatedButton.icon(
                                  onPressed: _isExtracting ? null : _extractMp4Url,
                                  icon: _isExtracting
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                          ),
                                        )
                                      : const Icon(Icons.bolt_rounded, size: 18),
                                  label: Text(
                                    _isExtracting ? "Extracting..." : "Extract with Go",
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Extraction State Banner / Duplicate Alert
                      if (_isExtracting) ...[
                        Divider(color: isLight ? const Color(0xFFF1F5F9) : AppColors.glassBorder, height: 1),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: isLight ? 0.08 : 0.12),
                            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.primary),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "⚡ Go Server Extracting Stream...",
                                      style: TextStyle(color: AppColors.primary, fontSize: 12.5, fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      "Resolving direct video stream, title, cover & resolution",
                                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (_extractMessage != null || _existingSavedLink != null) ...[
                        Divider(color: isLight ? const Color(0xFFF1F5F9) : AppColors.glassBorder, height: 1),
                        Builder(
                          builder: (context) {
                            final linkProv = Provider.of<LinkProvider>(context, listen: false);
                            final existingSaved = _existingSavedLink ?? linkProv.getExistingLink(_urlController.text.trim());
                            final isAlreadySavedMsg = existingSaved != null ||
                                (_extractMessage != null && _extractMessage!.toLowerCase().contains("already saved"));

                            final iconColor = isAlreadySavedMsg
                                ? const Color(0xFFEF4444)
                                : (_extractSuccess ? const Color(0xFF10B981) : AppColors.textSecondary);
                            final textColor = isAlreadySavedMsg
                                ? const Color(0xFFEF4444)
                                : (_extractSuccess ? const Color(0xFF10B981) : AppColors.textSecondary);

                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isAlreadySavedMsg
                                    ? const Color(0xFFEF4444).withValues(alpha: isLight ? 0.08 : 0.12)
                                    : (isLight ? const Color(0xFFF8FAFC) : AppColors.surfaceLight),
                                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        isAlreadySavedMsg
                                            ? Icons.warning_amber_rounded
                                            : (_extractSuccess ? Icons.check_circle_rounded : Icons.info_outline_rounded),
                                        color: iconColor,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          isAlreadySavedMsg
                                              ? "Already saved in your library!"
                                              : _extractMessage!,
                                          style: TextStyle(
                                            color: textColor,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),

                                  if (isAlreadySavedMsg && existingSaved != null) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: isLight ? Colors.white : AppColors.cardBg,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              if (existingSaved.thumbnailUrl.isNotEmpty) ...[
                                                ClipRRect(
                                                  borderRadius: BorderRadius.circular(8),
                                                  child: Image.network(
                                                    existingSaved.thumbnailUrl,
                                                    headers: AppConstants.imageHeaders,
                                                    width: 64,
                                                    height: 64,
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (context, error, stackTrace) => Container(
                                                      width: 64,
                                                      height: 64,
                                                      color: isLight ? const Color(0xFFE2E8F0) : AppColors.surfaceLight,
                                                      child: Icon(Icons.movie_rounded, color: AppColors.textSecondary),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                              ],
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      existingSaved.title,
                                                      maxLines: 2,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: AppColors.textPrimary,
                                                        fontSize: 13,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Wrap(
                                                      spacing: 6,
                                                      runSpacing: 4,
                                                      children: [
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                          decoration: BoxDecoration(
                                                            color: AppColors.primary.withValues(alpha: isLight ? 0.12 : 0.2),
                                                            borderRadius: BorderRadius.circular(4),
                                                          ),
                                                          child: Text(
                                                            existingSaved.category,
                                                            style: TextStyle(color: AppColors.primary, fontSize: 10, fontWeight: FontWeight.bold),
                                                          ),
                                                        ),
                                                        if (existingSaved.albumName != null && existingSaved.albumName!.isNotEmpty)
                                                          Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                            decoration: BoxDecoration(
                                                              color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                                                              borderRadius: BorderRadius.circular(4),
                                                            ),
                                                            child: Text(
                                                              "📁 ${existingSaved.albumName}",
                                                              style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 10, fontWeight: FontWeight.bold),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: SizedBox(
                                                  height: 36,
                                                  child: ElevatedButton.icon(
                                                    onPressed: () {
                                                      Navigator.push(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder: (_) => VideoPlayerScreen(link: existingSaved),
                                                        ),
                                                      );
                                                    },
                                                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                                    label: const Text("PLAY SAVED VIDEO", style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: const Color(0xFFEF4444),
                                                      foregroundColor: Colors.white,
                                                      elevation: 0,
                                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              SizedBox(
                                                height: 36,
                                                child: OutlinedButton.icon(
                                                  onPressed: () {
                                                    showEditLinkDialog(context, existingSaved);
                                                  },
                                                  icon: Icon(Icons.edit_rounded, size: 15, color: AppColors.textPrimary),
                                                  label: Text("EDIT", style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold)),
                                                  style: OutlinedButton.styleFrom(
                                                    side: BorderSide(color: isLight ? const Color(0xFFCBD5E1) : AppColors.glassBorder),
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ] else if (_extractSuccess) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        if (_extractedMp4Url != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(5),
                                              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.check_circle_outline_rounded, color: Color(0xFF10B981), size: 12),
                                                SizedBox(width: 4),
                                                Text("Direct Stream Extracted", style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.bold)),
                                              ],
                                            ),
                                          ),
                                        if (_extractedDuration != null && _extractedDuration!.isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: isLight ? const Color(0xFFE2E8F0) : AppColors.surfaceLight,
                                              borderRadius: BorderRadius.circular(5),
                                              border: Border.all(color: isLight ? const Color(0xFFCBD5E1) : AppColors.glassBorder),
                                            ),
                                            child: Text(
                                              "Duration: $_extractedDuration",
                                              style: TextStyle(color: AppColors.textSecondary, fontSize: 10, fontWeight: FontWeight.w500),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),

                // ── SECTION 2: VIDEO DETAILS & MASTER COVER ──────────────────
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 20, bottom: 8),
                  child: Text(
                    "VIDEO DETAILS & COVER",
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: isLight ? Colors.white : AppColors.cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder,
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isLight ? 0.04 : 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Master Preview Image
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: _buildMasterPreviewCard(isLight),
                      ),

                      if (_showImageUrlField) ...[
                        Divider(color: isLight ? const Color(0xFFF1F5F9) : AppColors.glassBorder, height: 1),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          child: CustomTextField(
                            controller: _thumbnailController,
                            label: "Cover Image URL",
                            hint: "https://example.com/cover.jpg",
                            prefixIcon: Icons.image_rounded,
                            onChanged: (_) => setState(() {}),
                            suffixIcon: _thumbnailController.text.isNotEmpty
                                ? IconButton(
                                    icon: Icon(Icons.clear_rounded, color: AppColors.textSecondary, size: 16),
                                    onPressed: () {
                                      _thumbnailController.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                          ),
                        ),
                      ],

                      // Title Field
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                        child: CustomTextField(
                          controller: _titleController,
                          label: "Video Title",
                          hint: "e.g. Action Movie Clip 1080p",
                          prefixIcon: Icons.title_rounded,
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return "Please enter a video title";
                            }
                            return null;
                          },
                        ),
                      ),

                      Divider(color: isLight ? const Color(0xFFF1F5F9) : AppColors.glassBorder, height: 1),

                      // Description Field
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                        child: CustomTextField(
                          controller: _descController,
                          label: "Description / Notes (Optional)",
                          hint: "Add personal notes or extra details...",
                          prefixIcon: Icons.notes_rounded,
                          maxLines: 2,
                        ),
                      ),
                    ],
                  ),
                ),

                // ── SECTION 3: CATEGORY & COLLECTION ALBUM ──────────────────
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 20, bottom: 8),
                  child: Text(
                    "CATEGORY & ALBUM",
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isLight ? Colors.white : AppColors.cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder,
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isLight ? 0.04 : 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Category Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Select Category",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: (_selectedCategory == "18+ / Adult" ? const Color(0xFFEF4444) : AppColors.primary).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "Selected: $_selectedCategory",
                              style: TextStyle(
                                color: _selectedCategory == "18+ / Adult" ? const Color(0xFFEF4444) : AppColors.primary,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Category Dropdown
                      Builder(
                        builder: (context) {
                          final presetList = AppConstants.categories.where((c) => c != "All").toList();
                          final currentVal = presetList.contains(_selectedCategory)
                              ? _selectedCategory
                              : presetList.first;

                          return Container(
                            height: 46,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: isLight ? const Color(0xFFF8FAFC) : AppColors.surfaceLight,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder,
                                width: 1,
                              ),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: currentVal,
                                isExpanded: true,
                                dropdownColor: isLight ? Colors.white : AppColors.surface,
                                icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.primary),
                                items: presetList.map((cat) {
                                  return DropdownMenuItem<String>(
                                    value: cat,
                                    child: Row(
                                      children: [
                                        Icon(
                                          cat == "18+ / Adult" ? Icons.explicit_rounded : Icons.category_rounded,
                                          color: cat == "18+ / Adult" ? const Color(0xFFEF4444) : AppColors.primary,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          cat,
                                          style: TextStyle(
                                            color: cat == "18+ / Adult" ? const Color(0xFFEF4444) : AppColors.textPrimary,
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
                                    setState(() {
                                      _isCategoryManuallySelected = true;
                                      _selectedCategory = val;
                                      _categoryController.text = val;
                                    });
                                  }
                                },
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),

                      // Horizontal Quick Category Chips
                      SizedBox(
                        height: 32,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: AppConstants.categories.where((c) => c != "All").map((cat) {
                            final isSelected = _selectedCategory == cat;
                            final activeColor = cat == "18+ / Adult" ? const Color(0xFFEF4444) : AppColors.primary;
                            return GestureDetector(
                              onTap: () => setState(() {
                                _isCategoryManuallySelected = true;
                                _selectedCategory = cat;
                                _categoryController.text = cat;
                              }),
                              child: Container(
                                margin: const EdgeInsets.only(right: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? activeColor
                                      : (isLight ? const Color(0xFFF1F5F9) : AppColors.surfaceLight),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? activeColor
                                        : (isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  cat,
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : (isLight ? AppColors.textSecondary : const Color(0xFF8E9BA7)),
                                    fontSize: 11.5,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Album Section Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Album / Collection",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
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
                                Icon(Icons.add_circle_outline_rounded, color: AppColors.primary, size: 15),
                                const SizedBox(width: 4),
                                Text(
                                  "+ Create Album",
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Compact Album Search & A-Z Index Strip
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isLight ? const Color(0xFFF8FAFC) : AppColors.surfaceLight,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder,
                            width: 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            SizedBox(
                              height: 34,
                              child: TextField(
                                controller: _albumSearchController,
                                onChanged: (_) => setState(() {}),
                                style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                                decoration: InputDecoration(
                                  hintText: "Search albums by title...",
                                  hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                                  prefixIcon: Icon(Icons.search_rounded, color: AppColors.primary, size: 17),
                                  suffixIcon: _albumSearchController.text.isNotEmpty
                                      ? GestureDetector(
                                          onTap: () {
                                            _albumSearchController.clear();
                                            setState(() {});
                                          },
                                          child: Icon(Icons.clear_rounded, color: AppColors.textSecondary, size: 15),
                                        )
                                      : null,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 8),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 26,
                              child: ListView.builder(
                                scrollDirection: Axis.horizontal,
                                itemCount: _alphabets.length,
                                itemBuilder: (context, index) {
                                  final letter = _alphabets[index];
                                  final isSelected = _selectedAlbumAlphabet == letter;
                                  return GestureDetector(
                                    onTap: () => setState(() => _selectedAlbumAlphabet = letter),
                                    child: Container(
                                      margin: const EdgeInsets.only(right: 4),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppColors.primary
                                            : (isLight ? Colors.white : AppColors.cardBg),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: isSelected
                                              ? AppColors.primary
                                              : (isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Text(
                                        letter,
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.white
                                              : (isLight ? AppColors.textSecondary : const Color(0xFF8E9BA7)),
                                          fontSize: 10.5,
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

                      // Filtered Album Tile List
                      Consumer<AlbumProvider>(
                        builder: (context, albumProvider, child) {
                          final allAlbums = albumProvider.userAlbums;
                          final query = _albumSearchController.text.trim().toLowerCase();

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

                          if (query.isEmpty && _selectedAlbumAlphabet == 'All') {
                            tileWidgets.add(
                              _buildAlbumTile(
                                isSelected: _selectedAlbumId == null,
                                icon: Icons.folder_off_rounded,
                                iconColor: AppColors.textSecondary,
                                title: "None (Uncategorized)",
                                subtitle: "Save without adding to any album",
                                badgeLabel: null,
                                badgeColor: null,
                                onTap: () => setState(() {
                                  _selectedAlbumId = null;
                                  _selectedAlbumName = null;
                                }),
                                isLight: isLight,
                              ),
                            );
                          }

                          if (filteredAlbums.isEmpty) {
                            tileWidgets.add(
                              Container(
                                padding: const EdgeInsets.all(12),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isLight ? const Color(0xFFF8FAFC) : AppColors.surfaceLight,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder,
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  allAlbums.isEmpty
                                      ? "No albums created yet. Tap '+ Create Album' above."
                                      : "No albums match '${query.isNotEmpty ? query : _selectedAlbumAlphabet}'",
                                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                ),
                              ),
                            );
                          } else {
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
                                      ? const Color(0xFFF59E0B)
                                      : alb.isPublic
                                          ? AppColors.primary
                                          : const Color(0xFF10B981),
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
                                      ? const Color(0xFFF59E0B)
                                      : alb.isPublic
                                          ? AppColors.primary
                                          : const Color(0xFF10B981),
                                  coverUrl: cover,
                                  onTap: () => setState(() {
                                    _selectedAlbumId = alb.id;
                                    _selectedAlbumName = alb.title;
                                  }),
                                  isLight: isLight,
                                ),
                              );
                            }
                          }

                          return Container(
                            constraints: const BoxConstraints(maxHeight: 200),
                            child: ListView.separated(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              physics: const ClampingScrollPhysics(),
                              itemCount: tileWidgets.length,
                              separatorBuilder: (context, index) => const SizedBox(height: 6),
                              itemBuilder: (context, index) => tileWidgets[index],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                // ── SECTION 4: PRIVACY & SAVE ────────────────────────────────
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 20, bottom: 8),
                  child: Text(
                    "PRIVACY & SAVE",
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: isLight ? Colors.white : AppColors.cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder,
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isLight ? 0.04 : 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      InkWell(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                        onTap: () => setState(() => _isPublic = !_isPublic),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: (_isPublic ? AppColors.primary : const Color(0xFFF59E0B)).withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  _isPublic ? Icons.public_rounded : Icons.lock_outline_rounded,
                                  color: _isPublic ? AppColors.primary : const Color(0xFFF59E0B),
                                  size: 19,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _isPublic ? "Public Community Feed" : "Private Link (Only Me)",
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _isPublic ? "Visible to all users on the Home stream" : "Stored securely in your private collection only",
                                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Switch.adaptive(
                                activeTrackColor: AppColors.primary,
                                activeThumbColor: Colors.white,
                                value: _isPublic,
                                onChanged: (val) => setState(() => _isPublic = val),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Divider(color: isLight ? const Color(0xFFF1F5F9) : AppColors.glassBorder, height: 1),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: _isSaving ? null : _saveLink,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.save_rounded, size: 18),
                            label: Text(
                              _isSaving ? "Saving Video Link..." : "Save Video Link",
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Master Video Preview Card
  Widget _buildMasterPreviewCard(bool isLight) {
    final effectiveCover = _thumbnailController.text.trim().isNotEmpty
        ? _thumbnailController.text.trim()
        : _extractedThumbnail;
    final hasCover = effectiveCover != null && effectiveCover.trim().isNotEmpty;
    const double aspectRatio = 16 / 9;
    const double maxHeight = 190;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: maxHeight),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: Container(
          decoration: BoxDecoration(
            color: isLight ? const Color(0xFFF8FAFC) : AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasCover
                  ? AppColors.primary.withValues(alpha: 0.5)
                  : (isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder),
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasCover) ...[
                  Image.network(
                    effectiveCover.trim(),
                    headers: AppConstants.imageHeaders,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.broken_image_rounded, color: AppColors.textSecondary, size: 36),
                          const SizedBox(height: 6),
                          Text("Unable to load cover image", style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.65),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.8),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    right: 10,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.bolt_rounded, color: Colors.white, size: 12),
                              const SizedBox(width: 3),
                              Text(
                                _extractedMp4Url != null ? "GO STREAM READY" : "EXTRACTED",
                                style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        if (_extractedDuration != null && _extractedDuration!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.schedule_rounded, color: Color(0xFFF59E0B), size: 11),
                                const SizedBox(width: 4),
                                Text(
                                  _extractedDuration!,
                                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    left: 10,
                    right: 10,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 6,
                          children: [
                            GestureDetector(
                              onTap: _isUploadingThumbnail ? null : _pickAndUploadThumbnail,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.white24, width: 0.8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.photo_library_rounded, color: AppColors.primary, size: 13),
                                    const SizedBox(width: 4),
                                    const Text("Change Cover", style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => setState(() => _showImageUrlField = !_showImageUrlField),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.white24, width: 0.8),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.link_rounded, color: Colors.white70, size: 13),
                                    SizedBox(width: 4),
                                    Text("Image URL", style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w500)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _thumbnailController.clear();
                              _extractedThumbnail = null;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444).withValues(alpha: 0.8),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close_rounded, color: Colors.white, size: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: isLight ? 0.12 : 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.add_photo_alternate_rounded, color: AppColors.primary, size: 26),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Video Cover Preview",
                          style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          "Auto-extracted via Go Server or select from Gallery",
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _isUploadingThumbnail ? null : _pickAndUploadThumbnail,
                              icon: _isUploadingThumbnail
                                  ? SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary))
                                  : Icon(Icons.photo_library_rounded, size: 14, color: AppColors.primary),
                              label: Text(
                                _isUploadingThumbnail ? "Uploading..." : "Gallery Cover",
                                style: TextStyle(fontSize: 11.5, color: AppColors.primary, fontWeight: FontWeight.bold),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: AppColors.primary.withValues(alpha: 0.5), width: 1),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                backgroundColor: AppColors.primary.withValues(alpha: isLight ? 0.06 : 0.12),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () => setState(() => _showImageUrlField = !_showImageUrlField),
                              icon: Icon(Icons.link_rounded, size: 14, color: AppColors.textSecondary),
                              label: Text(
                                "Image URL",
                                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: isLight ? const Color(0xFFCBD5E1) : AppColors.glassBorder,
                                  width: 1,
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Standardized Album Tile for list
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
    required bool isLight,
  }) {
    final hasCover = coverUrl != null && coverUrl.trim().isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: isLight ? 0.12 : 0.2)
              : (isLight ? const Color(0xFFF8FAFC) : AppColors.surfaceLight),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primary : (isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder),
            width: isSelected ? 1.4 : 0.8,
          ),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: hasCover
                    ? Image.network(
                        coverUrl.trim(),
                        headers: AppConstants.imageHeaders,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Center(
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
                      color: isSelected ? AppColors.primary : AppColors.textPrimary,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isSelected)
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded, color: Colors.white, size: 13),
              )
            else if (badgeLabel != null && badgeColor != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.4), width: 0.8),
                ),
                child: Text(
                  badgeLabel,
                  style: TextStyle(
                    color: badgeColor,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
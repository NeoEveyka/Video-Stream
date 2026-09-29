import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/album_model.dart';
import '../providers/album_provider.dart';
import '../providers/auth_provider.dart';
import '../services/playback_settings_service.dart';
import '../services/r2_storage_service.dart';
import '../services/url_extractor_service.dart';
import '../utils/constants.dart';

/// Shows the Create / Edit Album bottom sheet and returns the created/updated AlbumModel or null.
Future<AlbumModel?> showCreateAlbumDialog(
  BuildContext context, {
  AlbumModel? albumToEdit,
  String? parentAlbumId,
  String? parentAlbumTitle,
}) async {
  await PlaybackSettingsService.loadSettings();
  if (!context.mounted) return null;
  return await showModalBottomSheet<AlbumModel>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600),
        child: CreateAlbumBottomSheet(
          albumToEdit: albumToEdit,
          parentAlbumId: parentAlbumId,
          parentAlbumTitle: parentAlbumTitle,
        ),
      ),
    ),
  );
}

class CreateAlbumBottomSheet extends StatefulWidget {
  final AlbumModel? albumToEdit;
  final String? parentAlbumId;
  final String? parentAlbumTitle;

  const CreateAlbumBottomSheet({
    super.key,
    this.albumToEdit,
    this.parentAlbumId,
    this.parentAlbumTitle,
  });

  @override
  State<CreateAlbumBottomSheet> createState() => _CreateAlbumBottomSheetState();
}

class _CreateAlbumBottomSheetState extends State<CreateAlbumBottomSheet>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _coverUrlController = TextEditingController();
  // Tier price controllers (for each plan)
  final _lifetimePriceCtrl = TextEditingController(text: '99');
  final _oneDayPriceCtrl = TextEditingController(text: '19');
  final _sevenDayPriceCtrl = TextEditingController(text: '49');
  final _oneMonthPriceCtrl = TextEditingController(text: '79');
  final _oneYearPriceCtrl = TextEditingController(text: '199');

  // Which tiers are enabled
  bool _lifetimeEnabled = true;
  bool _oneDayEnabled = false;
  bool _sevenDayEnabled = false;
  bool _oneMonthEnabled = false;
  bool _oneYearEnabled = false;

  bool _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
  bool _isPaid = false;
  bool _isSaving = false;
  bool _isUploadingImage = false;
  bool _isExtractingCover = false;
  bool _thumbnailIsPortrait = false; // Cover thumbnail orientation flag

  late AnimationController _animCtrl;
  late Animation<double> _fadeIn;

  @override
  void initState() {
    super.initState();
    if (widget.albumToEdit != null) {
      final a = widget.albumToEdit!;
      _titleController.text = a.title;
      _descController.text = a.description;
      _coverUrlController.text = a.coverUrl;
      _isPublic = a.isPublic;
      _isPaid = a.isPaid;
      _thumbnailIsPortrait = a.thumbnailIsPortrait;
      if (a.tierPrices.isNotEmpty) {
        if (a.tierPrices.containsKey('lifetime')) {
          _lifetimeEnabled = true;
          _lifetimePriceCtrl.text = a.tierPrices['lifetime']!.toStringAsFixed(0);
        }
        if (a.tierPrices.containsKey('1_day')) {
          _oneDayEnabled = true;
          _oneDayPriceCtrl.text = a.tierPrices['1_day']!.toStringAsFixed(0);
        }
        if (a.tierPrices.containsKey('7_days')) {
          _sevenDayEnabled = true;
          _sevenDayPriceCtrl.text = a.tierPrices['7_days']!.toStringAsFixed(0);
        }
        if (a.tierPrices.containsKey('1_month')) {
          _oneMonthEnabled = true;
          _oneMonthPriceCtrl.text = a.tierPrices['1_month']!.toStringAsFixed(0);
        }
        if (a.tierPrices.containsKey('1_year')) {
          _oneYearEnabled = true;
          _oneYearPriceCtrl.text = a.tierPrices['1_year']!.toStringAsFixed(0);
        }
      }
    } else {
      _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
      _loadSettings();
    }
    _coverUrlController.addListener(_handleCoverUrlChange);
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _fadeIn = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _animCtrl.forward();
  }

  Future<void> _loadSettings() async {
    await PlaybackSettingsService.loadSettings();
    if (mounted && widget.albumToEdit == null) {
      setState(() {
        _isPublic = PlaybackSettingsService.defaultLinkIsPublic;
      });
    }
  }

  void _handleCoverUrlChange() async {
    final text = _coverUrlController.text.trim();
    if (text.isEmpty || _isExtractingCover) return;

    // 1. YouTube thumbnail helper
    final ytThumb = UrlExtractorService.getYouTubeThumbnail(text);
    if (ytThumb.isNotEmpty && text != ytThumb) {
      _coverUrlController.value = TextEditingValue(
        text: ytThumb,
        selection: TextSelection.collapsed(offset: ytThumb.length),
      );
      return;
    }

    // 2. Webpage Link Check (e.g. IMDb mediaviewer, Pinterest, Instagram, etc.)
    if (text.startsWith('http') &&
        !text.toLowerCase().endsWith('.jpg') &&
        !text.toLowerCase().endsWith('.jpeg') &&
        !text.toLowerCase().endsWith('.png') &&
        !text.toLowerCase().endsWith('.webp') &&
        !text.toLowerCase().endsWith('.gif') &&
        !text.toLowerCase().contains('m.media-amazon.com/images/m/')) {
      _isExtractingCover = true;
      if (mounted) setState(() {});
      final extracted = await UrlExtractorService.extractDirectImageUrl(text);
      if (extracted != null && extracted.isNotEmpty && mounted && _coverUrlController.text.trim() == text) {
        _coverUrlController.text = extracted;
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("Direct cover image URL extracted from webpage link!"),
              backgroundColor: AppColors.primary,
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
      _isExtractingCover = false;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _coverUrlController.removeListener(_handleCoverUrlChange);
    _titleController.dispose();
    _descController.dispose();
    _coverUrlController.dispose();
    _lifetimePriceCtrl.dispose();
    _oneDayPriceCtrl.dispose();
    _sevenDayPriceCtrl.dispose();
    _oneMonthPriceCtrl.dispose();
    _oneYearPriceCtrl.dispose();
    _animCtrl.dispose();
    super.dispose();
  }

  // ─── Upload Cover ────────────────────────────────────────────────────────
  Future<void> _pickAndUploadImage() async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 80,
    );
    if (file == null) return;

    setState(() => _isUploadingImage = true);
    try {
      final bytes = await file.readAsBytes();
      final url = await R2StorageService.uploadImage(
        bytes: bytes,
        fileName: file.name,
        folder: 'album_covers',
      );
      if (url != null && mounted) {
        _coverUrlController.text = url;
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("Cover uploaded to Cloudflare R2!"),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ));
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("R2 not configured. Paste a cover URL below."),
          backgroundColor: AppColors.warningYellow,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      debugPrint('Upload error: $e');
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  // ─── Create Album ────────────────────────────────────────────────────────
  void _createAlbum() async {
    if (!_formKey.currentState!.validate()) return;
    final title = _titleController.text.trim();
    final user = context.read<AuthProvider>().userModel;
    final albumProvider = context.read<AlbumProvider>();

    // Build tierPrices map from enabled tiers
    final Map<String, double> tierPrices = {};
    if (_isPublic && _isPaid) {
      if (_lifetimeEnabled) {
        final v = double.tryParse(_lifetimePriceCtrl.text.trim());
        if (v != null && v > 0) tierPrices['lifetime'] = v;
      }
      if (_oneDayEnabled) {
        final v = double.tryParse(_oneDayPriceCtrl.text.trim());
        if (v != null && v > 0) tierPrices['1_day'] = v;
      }
      if (_sevenDayEnabled) {
        final v = double.tryParse(_sevenDayPriceCtrl.text.trim());
        if (v != null && v > 0) tierPrices['7_days'] = v;
      }
      if (_oneMonthEnabled) {
        final v = double.tryParse(_oneMonthPriceCtrl.text.trim());
        if (v != null && v > 0) tierPrices['1_month'] = v;
      }
      if (_oneYearEnabled) {
        final v = double.tryParse(_oneYearPriceCtrl.text.trim());
        if (v != null && v > 0) tierPrices['1_year'] = v;
      }
    }
    // Use lowest tier as fallback single price
    final double fallbackPrice = tierPrices.isEmpty ? 0.0 : tierPrices.values.reduce((a, b) => a < b ? a : b);

    setState(() => _isSaving = true);
    try {
      if (widget.albumToEdit != null) {
        final updatedAlbum = widget.albumToEdit!.copyWith(
          title: title,
          description: _descController.text.trim(),
          isPublic: _isPublic,
          coverUrl: _coverUrlController.text.trim(),
          thumbnailIsPortrait: _thumbnailIsPortrait,
          isPaid: _isPublic ? _isPaid : false,
          price: fallbackPrice,
          saleType: tierPrices.length == 1 && tierPrices.containsKey('lifetime') ? 'lifetime' : 'multi',
          tierPrices: tierPrices,
        );
        await albumProvider.updateAlbum(updatedAlbum);

        if (mounted) {
          setState(() => _isSaving = false);
          Navigator.pop(context, updatedAlbum);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Collection '$title' updated successfully!"),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ));
        }
        return;
      }

      final newAlbum = await albumProvider.createAlbum(
        userId: user.uid,
        userName: user.displayName,
        userAvatar: user.photoUrl,
        title: title,
        description: _descController.text.trim(),
        isPublic: _isPublic,
        coverUrl: _coverUrlController.text.trim(),
        isPaid: _isPublic ? _isPaid : false,
        price: fallbackPrice,
        saleType: tierPrices.length == 1 && tierPrices.containsKey('lifetime') ? 'lifetime' : 'multi',
        subscriptionDuration: '1_month',
        tierPrices: tierPrices,
        demoLinkTitle: '',
        demoLinkUrl: '',
        parentAlbumId: widget.parentAlbumId,
        parentAlbumTitle: widget.parentAlbumTitle,
        thumbnailIsPortrait: _thumbnailIsPortrait,
      );

      if (mounted) {
        setState(() => _isSaving = false);
        Navigator.pop(context, newAlbum);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              "Album '$title' created (${_isPublic ? 'Public' : 'Private'})!"),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("Error: $e"),
          backgroundColor: AppColors.danger,
        ));
      }
    }
  }

  // ─── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);

    return FadeTransition(
      opacity: _fadeIn,
      child: Container(
        // max 90% screen height
        constraints: BoxConstraints(maxHeight: mq.size.height * 0.91),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Drag Handle ─────────────────────────────────────────────
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.glassBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 4),

            // ── Header ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                        widget.albumToEdit != null ? Icons.edit_rounded : Icons.create_new_folder_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.albumToEdit != null
                              ? "Edit Collection Details"
                              : (widget.parentAlbumId != null ? "Create Sub-Album" : "Create New Album"),
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          widget.albumToEdit != null
                              ? "Update title, description, cover image & pricing"
                              : "Group your videos into a collection",
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded,
                        color: AppColors.textMuted, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Divider(color: AppColors.glassBorder, height: 1),

            // ── Scrollable Body ──────────────────────────────────────────
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    20, 18, 20, mq.viewInsets.bottom + 24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Cover Picker ──────────────────────────────────
                      _sectionLabel("Album Cover", Icons.image_rounded),
                      const SizedBox(height: 10),
                      _buildCoverPicker(),
                      const SizedBox(height: 10),
                      // ── Thumbnail Orientation Toggle ──────────────────
                      _buildOrientationToggle(),
                      const SizedBox(height: 20),

                      // ── Title ─────────────────────────────────────────
                      _sectionLabel("Album Title", Icons.folder_open_rounded,
                          required: true),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _titleController,
                        style: TextStyle(
                            color: AppColors.textPrimary, fontSize: 14),
                        decoration: _inputDecoration(
                          hint: "e.g. Action Movies, Gaming, Study Notes",
                          icon: Icons.folder_open_rounded,
                        ),
                        validator: (val) =>
                            (val == null || val.trim().isEmpty)
                                ? "Title is required"
                                : null,
                      ),
                      const SizedBox(height: 16),

                      // ── Description ───────────────────────────────────
                      _sectionLabel("Description", Icons.notes_rounded,
                          subtitle: "Optional"),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _descController,
                        maxLines: 2,
                        style: TextStyle(
                            color: AppColors.textPrimary, fontSize: 14),
                        decoration: _inputDecoration(
                          hint: "Brief note about this album...",
                          icon: Icons.notes_rounded,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // ── Visibility Toggle ─────────────────────────────
                      _sectionLabel(
                          "Visibility", Icons.visibility_rounded),
                      const SizedBox(height: 10),
                      _buildToggleTile(
                        isActive: !_isPublic,
                        icon: Icons.lock_outline_rounded,
                        activeColor: AppColors.warningYellow,
                        title: "Private",
                        subtitle: "Only visible to you",
                        onTap: () => setState(() {
                          _isPublic = false;
                          _isPaid = false;
                        }),
                      ),
                      const SizedBox(height: 8),
                      _buildToggleTile(
                        isActive: _isPublic,
                        icon: Icons.public_rounded,
                        activeColor: AppColors.primaryLight,
                        title: "Public",
                        subtitle: "Visible to everyone in community",
                        onTap: () => setState(() => _isPublic = true),
                      ),

                      // ── Monetization (only when public) ───────────────
                      if (_isPublic) ...[
                        const SizedBox(height: 20),
                        _sectionLabel(
                            "Monetization", Icons.attach_money_rounded),
                        const SizedBox(height: 10),
                        _buildToggleTile(
                          isActive: !_isPaid,
                          icon: Icons.money_off_rounded,
                          activeColor: AppColors.successGreen,
                          title: "Free Album",
                          subtitle: "All community members can view for free",
                          onTap: () => setState(() => _isPaid = false),
                        ),
                        const SizedBox(height: 8),
                        _buildToggleTile(
                          isActive: _isPaid,
                          icon: Icons.workspace_premium_rounded,
                          activeColor: Colors.amber,
                          title: "Premium Album",
                          subtitle: "Viewers pay to unlock this album",
                          onTap: () => setState(() => _isPaid = true),
                          badge: "PAID",
                          badgeColor: Colors.amber,
                        ),

                        // ── MULTI-TIER PRICING PLANS ──
                        if (_isPaid) ...[
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Icon(Icons.layers_rounded,
                                  color: Colors.amber, size: 16),
                              const SizedBox(width: 6),
                              const Text(
                                "PRICING PLANS",
                                style: TextStyle(
                                  color: Colors.amber,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                "Enable one or more plans",
                                style: TextStyle(
                                  color: AppColors.textMuted.withValues(alpha: 0.7),
                                  fontSize: 9.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final tier in [
                            {
                              'key': 'lifetime',
                              'label': 'Lifetime Access',
                              'sub': 'One-time, forever',
                              'icon': Icons.all_inclusive_rounded,
                              'ctrl': _lifetimePriceCtrl,
                              'enabled': _lifetimeEnabled,
                              'setter': (bool v) => setState(() => _lifetimeEnabled = v),
                            },
                            {
                              'key': '1_day',
                              'label': '24 Hours',
                              'sub': 'Expires in 1 day',
                              'icon': Icons.wb_sunny_rounded,
                              'ctrl': _oneDayPriceCtrl,
                              'enabled': _oneDayEnabled,
                              'setter': (bool v) => setState(() => _oneDayEnabled = v),
                            },
                            {
                              'key': '7_days',
                              'label': '7 Days',
                              'sub': 'Expires in 7 days',
                              'icon': Icons.date_range_rounded,
                              'ctrl': _sevenDayPriceCtrl,
                              'enabled': _sevenDayEnabled,
                              'setter': (bool v) => setState(() => _sevenDayEnabled = v),
                            },
                            {
                              'key': '1_month',
                              'label': '1 Month',
                              'sub': 'Expires in 30 days',
                              'icon': Icons.calendar_month_rounded,
                              'ctrl': _oneMonthPriceCtrl,
                              'enabled': _oneMonthEnabled,
                              'setter': (bool v) => setState(() => _oneMonthEnabled = v),
                            },
                            {
                              'key': '1_year',
                              'label': '1 Year',
                              'sub': 'Expires in 365 days',
                              'icon': Icons.stars_rounded,
                              'ctrl': _oneYearPriceCtrl,
                              'enabled': _oneYearEnabled,
                              'setter': (bool v) => setState(() => _oneYearEnabled = v),
                            },
                          ]) ...[
                            _buildTierRow(
                              key: tier['key'] as String,
                              label: tier['label'] as String,
                              sub: tier['sub'] as String,
                              icon: tier['icon'] as IconData,
                              ctrl: tier['ctrl'] as TextEditingController,
                              enabled: tier['enabled'] as bool,
                              onToggle: tier['setter'] as void Function(bool),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                        if (_isPaid && !_lifetimeEnabled && !_oneDayEnabled && !_sevenDayEnabled && !_oneMonthEnabled && !_oneYearEnabled) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 16),
                                SizedBox(width: 8),
                                Text(
                                  "Enable at least one pricing plan",
                                  style: TextStyle(color: AppColors.danger, fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 28),

                      // ── Create Button ─────────────────────────────────
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _createAlbum,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor:
                                AppColors.primary.withValues(alpha: 0.5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 4,
                          ),
                          child: _isSaving
                              ? Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                        widget.albumToEdit != null ? "Saving Changes..." : "Creating Album...",
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15)),
                                  ],
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                          widget.albumToEdit != null ? Icons.save_rounded : Icons.check_rounded,
                                          size: 16, color: Colors.white),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      widget.albumToEdit != null
                                          ? "Save Changes"
                                          : (widget.parentAlbumId != null ? "Create Sub-Album" : "Create Album"),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15.5,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.white.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _isPublic
                                            ? (_isPaid ? 'PREMIUM' : 'PUBLIC')
                                            : 'PRIVATE',
                                        style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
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
    );
  }

  // ─── Cover Picker Widget ─────────────────────────────────────────────────
  Widget _buildCoverPicker() {
    final coverUrl = _coverUrlController.text.trim();
    final hasCover = coverUrl.isNotEmpty;

    return Column(
      children: [
        // Visual cover preview / picker
        GestureDetector(
          onTap: _isUploadingImage ? null : _pickAndUploadImage,
          child: Container(
            height: 140,
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: hasCover
                    ? AppColors.primaryLight.withValues(alpha: 0.5)
                    : AppColors.glassBorder,
                width: hasCover ? 1.5 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: hasCover
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          coverUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (ctx, e, st) => _emptyCoverPlaceholder(),
                        ),
                        Container(
                          color: Colors.black.withValues(alpha: 0.45),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.edit_rounded,
                                  color: Colors.white, size: 26),
                              SizedBox(height: 6),
                              Text(
                                "Tap to change cover",
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : _isUploadingImage
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 30,
                                height: 30,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: AppColors.primaryLight),
                              ),
                              SizedBox(height: 10),
                              Text("Uploading to R2...",
                                  style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12)),
                            ],
                          ),
                        )
                      : _emptyCoverPlaceholder(),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // URL paste row
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _coverUrlController,
                style: TextStyle(
                    color: AppColors.textPrimary, fontSize: 13),
                decoration: _inputDecoration(
                  hint: "Paste image or IMDb/page URL...",
                  icon: Icons.link_rounded,
                  suffixIcon: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: _isExtractingCover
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
                            onPressed: () => _handleCoverUrlChange(),
                          ),
                  ),
                ),
                onChanged: (val) {
                  setState(() {});
                  final clean = val.trim();
                  if (clean.startsWith('http') &&
                      clean.length > 15 &&
                      !clean.toLowerCase().endsWith('.jpg') &&
                      !clean.toLowerCase().endsWith('.jpeg') &&
                      !clean.toLowerCase().endsWith('.png') &&
                      !clean.toLowerCase().endsWith('.webp') &&
                      !_isExtractingCover) {
                    _handleCoverUrlChange();
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _isUploadingImage ? null : _pickAndUploadImage,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primaryLight,
                      width: 1.2),
                ),
                child: _isUploadingImage
                    ? Center(
                        child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primaryLight)))
                    : Icon(Icons.cloud_upload_rounded,
                        color: AppColors.primaryLight, size: 22),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Portrait / Landscape orientation toggle shown after cover picker
  Widget _buildOrientationToggle() {
    return GestureDetector(
      onTap: () => setState(() => _thumbnailIsPortrait = !_thumbnailIsPortrait),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _thumbnailIsPortrait
              ? AppColors.primary.withValues(alpha: 0.15)
              : AppColors.surfaceLight.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _thumbnailIsPortrait
                ? AppColors.primaryLight
                : AppColors.glassBorder,
            width: _thumbnailIsPortrait ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              _thumbnailIsPortrait
                  ? Icons.crop_portrait_rounded
                  : Icons.crop_landscape_rounded,
              color: _thumbnailIsPortrait
                  ? AppColors.primaryLight
                  : AppColors.textSecondary,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _thumbnailIsPortrait
                        ? "Portrait Cover (3:4 Vertical)"
                        : "Landscape Cover (16:9 Horizontal)",
                    style: TextStyle(
                      color: _thumbnailIsPortrait
                          ? AppColors.primaryLight
                          : AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _thumbnailIsPortrait
                        ? "Card will show as tall portrait tile (for reels, shorts, posters)"
                        : "Card will show as wide landscape tile (for movies, YouTube, etc.)",
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: _thumbnailIsPortrait,
              onChanged: (v) => setState(() => _thumbnailIsPortrait = v),
              activeThumbColor: AppColors.primaryLight,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyCoverPlaceholder() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primaryLight.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.add_photo_alternate_rounded,
              color: AppColors.primaryLight, size: 30),
        ),
        const SizedBox(height: 10),
        Text(
          "Tap to upload album cover",
          style: TextStyle(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
              fontSize: 13),
        ),
        const SizedBox(height: 4),
        Text(
          "or paste image URL below",
          style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
        ),
      ],
    );
  }

  // ─── Toggle Tile ─────────────────────────────────────────────────────────
  Widget _buildToggleTile({
    required bool isActive,
    required IconData icon,
    required Color activeColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badge,
    Color? badgeColor,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: isActive
              ? activeColor.withValues(alpha: 0.09)
              : AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color:
                isActive ? activeColor.withValues(alpha: 0.6) : AppColors.glassBorder,
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            // Icon
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isActive
                    ? activeColor.withValues(alpha: 0.18)
                    : AppColors.surfaceLight.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon,
                  color: isActive ? activeColor : AppColors.textMuted,
                  size: 20),
            ),
            const SizedBox(width: 12),
            // Text
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: isActive
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                          fontWeight: isActive
                              ? FontWeight.bold
                              : FontWeight.w500,
                          fontSize: 13.5,
                        ),
                      ),
                      if (badge != null && badgeColor != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                        color: AppColors.textMuted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            // Radio dot
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isActive ? activeColor : AppColors.glassBorder,
                  width: isActive ? 2 : 1.5,
                ),
              ),
              child: isActive
                  ? Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: activeColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────
  Widget _sectionLabel(String label, IconData icon,
      {String? subtitle, bool required = false}) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primaryLight, size: 15),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ),
        ),
        if (required) ...[
          const SizedBox(width: 4),
          const Text("*",
              style:
                  TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold)),
        ],
        if (subtitle != null) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surfaceLight.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              subtitle,
              style: TextStyle(color: AppColors.textMuted, fontSize: 10),
            ),
          ),
        ],
      ],
    );
  }

  InputDecoration _inputDecoration({required String hint, required IconData icon, Widget? suffixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
      prefixIcon:
          Icon(icon, color: AppColors.primaryLight, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.glassBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.glassBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide:
            BorderSide(color: AppColors.primaryLight, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.danger),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    );
  }

  // ─── Tier Row ─────────────────────────────────────────────────────────────
  Widget _buildTierRow({
    required String key,
    required String label,
    required String sub,
    required IconData icon,
    required TextEditingController ctrl,
    required bool enabled,
    required void Function(bool) onToggle,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: enabled
            ? Colors.amber.withValues(alpha: 0.08)
            : AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enabled ? Colors.amber.withValues(alpha: 0.6) : AppColors.glassBorder,
          width: enabled ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          // Toggle
          GestureDetector(
            onTap: () => onToggle(!enabled),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: enabled
                    ? Colors.amber.withValues(alpha: 0.2)
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: enabled ? Colors.amber : AppColors.glassBorder,
                ),
              ),
              child: Icon(
                enabled ? Icons.check_rounded : icon,
                color: enabled ? Colors.amber : AppColors.textMuted,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Label
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: enabled ? AppColors.textPrimary : AppColors.textSecondary,
                    fontWeight: enabled ? FontWeight.bold : FontWeight.w500,
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  sub,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Price Input
          SizedBox(
            width: 80,
            child: TextFormField(
              controller: ctrl,
              enabled: enabled,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.center,
              style: TextStyle(
                color: enabled ? Colors.amber : AppColors.textMuted,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
              decoration: InputDecoration(
                prefixText: '₹',
                prefixStyle: TextStyle(
                  color: enabled ? Colors.amber : AppColors.textMuted,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
                isDense: true,
                filled: true,
                fillColor: enabled
                    ? Colors.amber.withValues(alpha: 0.07)
                    : AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: enabled ? Colors.amber.withValues(alpha: 0.5) : AppColors.glassBorder,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: enabled ? Colors.amber.withValues(alpha: 0.5) : AppColors.glassBorder,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Colors.amber, width: 2),
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: AppColors.glassBorder),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
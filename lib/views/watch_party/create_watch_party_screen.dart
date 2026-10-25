import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/watch_party_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/cnevoz_brand_header.dart';
import 'watch_party_room_screen.dart';
import 'widgets/watch_party_banner_art.dart';
import 'widgets/watch_party_lobby_media_picker_sheet.dart';

class CreateWatchPartyScreen extends StatefulWidget {
  final String? initialUrl;
  final String? initialTitle;
  final String? initialThumbnail;
  final String? initialCategory;
  final String? initialDuration;
  final String? initialDescription;

  const CreateWatchPartyScreen({
    super.key,
    this.initialUrl,
    this.initialTitle,
    this.initialThumbnail,
    this.initialCategory,
    this.initialDuration,
    this.initialDescription,
  });

  @override
  State<CreateWatchPartyScreen> createState() => _CreateWatchPartyScreenState();
}

class _CreateWatchPartyScreenState extends State<CreateWatchPartyScreen> {
  // Selected Content State
  late String _selectedUrl;
  late String _selectedTitle;
  late String _selectedThumbnail;
  late String _selectedCategory;
  late String _selectedDuration;
  late String _selectedDescription;

  // Party Settings State
  late final TextEditingController _titleController;
  late final TextEditingController _codeController;
  late final TextEditingController _urlController;
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _customTimeController = TextEditingController(text: "00:00");

  bool _isPrivate = false;
  bool _obscurePassword = true;
  int _maxParticipants = 20;
  bool _startFromBeginning = true;

  bool _allowChat = true;
  bool _allowReactions = true;
  bool _onlyHostCanControl = false;

  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    _selectedUrl = widget.initialUrl ?? '';
    _selectedTitle = widget.initialTitle ?? '';
    _selectedThumbnail = widget.initialThumbnail ?? '';
    _selectedCategory = widget.initialCategory ?? 'Movie';
    _selectedDuration = widget.initialDuration ?? '';
    _selectedDescription = widget.initialDescription ?? '';

    _titleController = TextEditingController(
      text: widget.initialTitle != null && widget.initialTitle!.isNotEmpty
          ? widget.initialTitle!
          : '',
    );
    _codeController = TextEditingController(text: _generateRandomPin());
    _urlController = TextEditingController(text: _selectedUrl);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _codeController.dispose();
    _urlController.dispose();
    _passwordController.dispose();
    _customTimeController.dispose();
    super.dispose();
  }

  String _generateRandomPin() {
    final rand = Random();
    return (100000 + rand.nextInt(900000)).toString();
  }

  void _regeneratePin() {
    HapticFeedback.lightImpact();
    setState(() {
      _codeController.text = _generateRandomPin();
    });
  }

  Future<void> _openContentPicker() async {
    HapticFeedback.selectionClick();
    final selected = await showWatchPartyLobbyMediaPicker(context);
    if (selected != null && mounted) {
      setState(() {
        _selectedUrl = selected.url;
        _urlController.text = selected.url;
        _selectedTitle = selected.title.isNotEmpty ? selected.title : 'Selected Video';
        if (selected.thumbnailUrl != null && selected.thumbnailUrl!.isNotEmpty) {
          _selectedThumbnail = selected.thumbnailUrl!;
        }
        if (selected.duration != null && selected.duration!.isNotEmpty) {
          _selectedDuration = selected.duration!;
        }
        if (selected.category != null && selected.category!.isNotEmpty) {
          _selectedCategory = selected.category!;
        }
        if (selected.description != null && selected.description!.isNotEmpty) {
          _selectedDescription = selected.description!;
        }
        _titleController.text = _selectedTitle;
      });
    }
  }

  void _onDirectUrlChanged(String val) {
    final clean = val.trim();
    setState(() {
      _selectedUrl = clean;
      if (clean.isNotEmpty && _titleController.text.trim().isEmpty) {
        // Derive friendly title from URL
        final derived = _deriveTitleFromUrl(clean);
        _selectedTitle = derived;
        _titleController.text = derived;
      }
    });
  }

  String _deriveTitleFromUrl(String url) {
    try {
      final uri = Uri.parse(url);
      if (uri.pathSegments.isNotEmpty) {
        final last = uri.pathSegments.last;
        final clean = last.replaceAll(RegExp(r'\.(mp4|m3u8|webm|mkv|mov|avi)$', caseSensitive: false), '')
                          .replaceAll(RegExp(r'[_-]'), ' ');
        if (clean.isNotEmpty) {
          return clean[0].toUpperCase() + clean.substring(1);
        }
      }
    } catch (_) {}
    return "Watch Party Stream";
  }

  Future<void> _pasteFromClipboard() async {
    HapticFeedback.selectionClick();
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      _urlController.text = text;
      _onDirectUrlChanged(text);
    }
  }

  Future<void> _handleCreateParty() async {
    HapticFeedback.mediumImpact();
    // Prefer urlController if user typed/pasted directly
    final currentUrl = _urlController.text.trim().isNotEmpty 
        ? _urlController.text.trim() 
        : _selectedUrl.trim();

    if (currentUrl.isEmpty) {
      _showErrorSnackBar("Please select or paste a video URL first");
      return;
    }
    _selectedUrl = currentUrl;

    var title = _titleController.text.trim();
    if (title.isEmpty) {
      title = _deriveTitleFromUrl(_selectedUrl);
      _titleController.text = title;
    }

    final auth = context.read<AuthProvider>();
    final partyProvider = context.read<WatchPartyProvider>();

    setState(() => _isCreating = true);

    double startPos = 0.0;
    if (!_startFromBeginning) {
      final parts = _customTimeController.text.trim().split(':');
      if (parts.length == 2) {
        final m = int.tryParse(parts[0]) ?? 0;
        final s = int.tryParse(parts[1]) ?? 0;
        startPos = (m * 60 + s).toDouble();
      }
    }

    final success = await partyProvider.createRoom(
      hostUser: auth.userModel,
      rawUrl: _selectedUrl,
      customTitle: title,
      initialPositionSeconds: startPos,
      initialIsPlaying: true,
      isPrivate: _isPrivate,
      password: _passwordController.text.trim(),
      maxParticipants: _maxParticipants,
      allowChat: _allowChat,
      allowReactions: _allowReactions,
      onlyHostCanControl: _onlyHostCanControl,
      videoCategory: _selectedCategory,
      videoThumbnail: _selectedThumbnail,
      videoDuration: _selectedDuration,
      videoDescription: _selectedDescription,
      customRoomCode: _codeController.text.trim(),
    );

    if (mounted) {
      setState(() => _isCreating = false);
      if (success) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const WatchPartyRoomScreen()),
        );
      } else {
        _showErrorSnackBar("Failed to create room. Please check your connection.");
      }
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLight = ThemeProvider.isCurrentLight;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: Center(
          child: Container(
            margin: const EdgeInsets.only(left: 12),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: AppColors.textPrimary,
                size: 18,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        title: const CnevozBrandHeader(iconSize: 26, fontSize: 16),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          // Background Decorative Art with theme-adjusted opacity
          Positioned(
            top: 0,
            right: 0,
            child: IgnorePointer(
              child: Opacity(
                opacity: isLight ? 0.85 : 0.45,
                child: const WatchPartyBannerArt(width: 120, height: 100),
              ),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title and Subtitle
                  Text(
                    "Create Watch Party",
                    style: GoogleFonts.outfit(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Stream together with synchronized audio, video & live chat",
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 22),

                  // STEP 1: Select Content
                  _buildStepHeader(
                    stepNumber: "1",
                    title: "Select Content",
                    onTap: _openContentPicker,
                  ),
                  const SizedBox(height: 10),
                  _buildContentCard(isLight),
                  const SizedBox(height: 24),

                  // STEP 2: Party Settings
                  _buildStepHeader(
                    stepNumber: "2",
                    title: "Party Settings",
                  ),
                  const SizedBox(height: 14),

                  // 1. Party Title
                  _buildSectionLabel(
                    icon: Icons.movie_filter_rounded,
                    label: "Party Title",
                  ),
                  const SizedBox(height: 8),
                  _buildPartyTitleField(isLight),
                  const SizedBox(height: 18),

                  // 2. Privacy (Public vs Private)
                  _buildSectionLabel(
                    icon: Icons.lock_outline_rounded,
                    label: "Privacy & Access",
                  ),
                  const SizedBox(height: 10),
                  _buildPrivacySelector(isLight),

                  // Password Field for Private Party
                  if (_isPrivate) ...[
                    const SizedBox(height: 12),
                    _buildPasswordField(isLight),
                  ],
                  const SizedBox(height: 18),

                  // 3. Max Participants
                  _buildSectionLabel(
                    icon: Icons.people_outline_rounded,
                    label: "Max Participants",
                  ),
                  const SizedBox(height: 10),
                  _buildMaxParticipantsSelector(isLight),
                  const SizedBox(height: 18),

                  // 4. Start From
                  _buildSectionLabel(
                    icon: Icons.play_circle_outline_rounded,
                    label: "Playback Start",
                  ),
                  const SizedBox(height: 10),
                  _buildStartFromSelector(isLight),
                  const SizedBox(height: 20),

                  // 5. Switches (Allow Chat, Reactions, Host Control)
                  _buildSectionLabel(
                    icon: Icons.tune_rounded,
                    label: "Room Controls & Permissions",
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.glassBorder),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isLight ? 0.03 : 0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      children: [
                        _buildToggleRow(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: "Allow Live Chat",
                          subtitle: "Let participants chat in real-time",
                          value: _allowChat,
                          onChanged: (v) => setState(() => _allowChat = v),
                        ),
                        Divider(color: AppColors.glassBorder, height: 16),
                        _buildToggleRow(
                          icon: Icons.sentiment_satisfied_alt_rounded,
                          title: "Allow Reactions",
                          subtitle: "Show floating emoji reactions on video",
                          value: _allowReactions,
                          onChanged: (v) => setState(() => _allowReactions = v),
                        ),
                        Divider(color: AppColors.glassBorder, height: 16),
                        _buildToggleRow(
                          icon: Icons.admin_panel_settings_outlined,
                          title: "Only Host Can Control",
                          subtitle: "Lock play, pause, seek permissions to host",
                          value: _onlyHostCanControl,
                          onChanged: (v) => setState(() => _onlyHostCanControl = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 6. Party Code
                  _buildSectionLabel(
                    icon: Icons.pin_rounded,
                    label: "6-Digit Party Code",
                  ),
                  const SizedBox(height: 8),
                  _buildPartyCodeField(isLight),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // Bottom Floating Create Party Button
          Positioned(
            left: 18,
            right: 18,
            bottom: 18,
            child: SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _isCreating ? null : _handleCreateParty,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.6),
                  elevation: 6,
                  shadowColor: AppColors.primary.withValues(alpha: 0.35),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                ),
                child: _isCreating
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.4),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.rocket_launch_rounded, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            "Start Watch Party",
                            style: GoogleFonts.outfit(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepHeader({
    required String stepNumber,
    required String title,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                stepNumber,
                style: GoogleFonts.outfit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: GoogleFonts.outfit(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            if (onTap != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      "Browse",
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, color: AppColors.primary, size: 16),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentCard(bool isLight) {
    final hasContent = _selectedUrl.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _openContentPicker,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: hasContent ? AppColors.glassBorder : AppColors.primary.withValues(alpha: 0.45),
                width: hasContent ? 1 : 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: hasContent
                      ? Colors.black.withValues(alpha: isLight ? 0.03 : 0.25)
                      : AppColors.primary.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: const EdgeInsets.all(12),
            child: hasContent
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            _selectedThumbnail.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: _selectedThumbnail,
                                    width: 110,
                                    height: 76,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) => Container(color: AppColors.surfaceLight),
                                    errorWidget: (context, url, error) => Container(
                                      color: AppColors.surfaceLight,
                                      width: 110,
                                      height: 76,
                                      child: Icon(Icons.movie_rounded, color: AppColors.textMuted),
                                    ),
                                  )
                                : Container(
                                    width: 110,
                                    height: 76,
                                    color: AppColors.surfaceLight,
                                    child: Icon(Icons.movie_rounded, color: AppColors.textMuted),
                                  ),
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                            ),
                            if (_selectedDuration.isNotEmpty)
                              Positioned(
                                bottom: 5,
                                right: 5,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.75),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    _selectedDuration,
                                    style: GoogleFonts.inter(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Metadata
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedTitle.isNotEmpty ? _selectedTitle : "Selected Video",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _selectedCategory,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(Icons.swap_horiz_rounded, size: 15, color: AppColors.primary),
                                const SizedBox(width: 4),
                                Text(
                                  "Change Video",
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(Icons.video_library_rounded, color: AppColors.primary, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Choose Video from Library",
                                style: GoogleFonts.outfit(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                "Select from Saved Videos, History or Plugins",
                                style: GoogleFonts.inter(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: AppColors.primary, size: 22),
                      ],
                    ),
                  ),
          ),
        ),

        const SizedBox(height: 10),

        // Direct Video URL Input (paste MP4, M3U8, Web link)
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.glassBorder),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Row(
            children: [
              Icon(Icons.link_rounded, color: AppColors.primary, size: 19),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _urlController,
                  onChanged: _onDirectUrlChanged,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: "Or paste video URL (MP4, M3U8, Stream)",
                    hintStyle: GoogleFonts.inter(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (_urlController.text.isNotEmpty)
                IconButton(
                  icon: Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                  onPressed: () {
                    _urlController.clear();
                    _onDirectUrlChanged('');
                  },
                ),
              InkWell(
                onTap: _pasteFromClipboard,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.content_paste_rounded, size: 13, color: AppColors.primary),
                      const SizedBox(width: 4),
                      Text(
                        "Paste",
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionLabel({required IconData icon, required String label}) {
    return Row(
      children: [
        Icon(icon, size: 17, color: AppColors.primary),
        const SizedBox(width: 8),
        Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildPartyTitleField(bool isLight) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _titleController,
              maxLength: 50,
              onChanged: (_) => setState(() {}),
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: "Enter a fun party title...",
                hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted),
                border: InputBorder.none,
                counterText: "",
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          Text(
            "${_titleController.text.length}/50",
            style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.textMuted),
          ),
          if (_titleController.text.isNotEmpty) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => setState(() => _titleController.clear()),
              child: Icon(Icons.cancel_rounded, size: 18, color: AppColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPrivacySelector(bool isLight) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildPrivacyOption(
                isChosen: !_isPrivate,
                icon: Icons.public_rounded,
                title: "Public",
                subtitle: "Anyone can join",
                onTap: () => setState(() => _isPrivate = false),
                isLight: isLight,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildPrivacyOption(
                isChosen: _isPrivate,
                icon: Icons.lock_outline_rounded,
                title: "Private",
                subtitle: "Only with code",
                onTap: () => setState(() => _isPrivate = true),
                isLight: isLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _isPrivate
                ? (isLight ? const Color(0xFFFFF7ED) : const Color(0xFF451A03).withValues(alpha: 0.35))
                : (isLight ? const Color(0xFFEFF6FF) : const Color(0xFF1E3A8A).withValues(alpha: 0.35)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isPrivate
                  ? (isLight ? const Color(0xFFFDBA74) : const Color(0xFFEA580C).withValues(alpha: 0.5))
                  : (isLight ? const Color(0xFF93C5FD) : const Color(0xFF3B82F6).withValues(alpha: 0.5)),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                _isPrivate ? Icons.security_rounded : Icons.public_rounded,
                size: 16,
                color: _isPrivate
                    ? (isLight ? const Color(0xFFC2410C) : const Color(0xFFF97316))
                    : (isLight ? const Color(0xFF1D4ED8) : const Color(0xFF60A5FA)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isPrivate
                      ? "Private Party: Hidden from public lobby. Only friends with your PIN can join."
                      : "Public Party: Broadcast live in the Watch Party Lobby. Anyone can join with 1 tap.",
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: _isPrivate
                        ? (isLight ? const Color(0xFF9A3412) : const Color(0xFFFDBA74))
                        : (isLight ? const Color(0xFF1E40AF) : const Color(0xFF93C5FD)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPrivacyOption({
    required bool isChosen,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required bool isLight,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: isChosen ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isChosen ? AppColors.primary : AppColors.glassBorder,
            width: 1.5,
          ),
          boxShadow: isChosen
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isChosen
                    ? Colors.white.withValues(alpha: 0.2)
                    : AppColors.surfaceLight,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 18,
                color: isChosen ? Colors.white : AppColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.outfit(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: isChosen ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      color: isChosen ? Colors.white.withValues(alpha: 0.85) : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPasswordField(bool isLight) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: TextField(
        controller: _passwordController,
        obscureText: _obscurePassword,
        style: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: "Set Party Password (e.g. 123456)",
          hintStyle: GoogleFonts.inter(fontSize: 12.5, color: AppColors.textMuted),
          prefixIcon: Icon(Icons.key_rounded, size: 20, color: AppColors.primary),
          suffixIcon: IconButton(
            icon: Icon(
              _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              size: 20,
              color: AppColors.textSecondary,
            ),
            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  Widget _buildMaxParticipantsSelector(bool isLight) {
    final options = [10, 20, 50, 100];
    return Row(
      children: options.map((opt) {
        final isSelected = _maxParticipants == opt;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _maxParticipants = opt);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected ? AppColors.primary : AppColors.glassBorder,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  "$opt",
                  style: GoogleFonts.outfit(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildStartFromSelector(bool isLight) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _startFromBeginning = true);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: _startFromBeginning ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _startFromBeginning ? AppColors.primary : AppColors.glassBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.play_arrow_rounded,
                        size: 19,
                        color: _startFromBeginning ? Colors.white : AppColors.textPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        "Beginning",
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _startFromBeginning ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _startFromBeginning = false);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: !_startFromBeginning ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: !_startFromBeginning ? AppColors.primary : AppColors.glassBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.access_time_rounded,
                        size: 17,
                        color: !_startFromBeginning ? Colors.white : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        "Custom Time",
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: !_startFromBeginning ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        if (!_startFromBeginning) ...[
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.glassBorder),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: TextField(
              controller: _customTimeController,
              keyboardType: TextInputType.datetime,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: "Enter start time mm:ss (e.g. 10:30)",
                hintStyle: GoogleFonts.inter(fontSize: 12.5, color: AppColors.textMuted),
                prefixIcon: Icon(Icons.timer_rounded, size: 20, color: AppColors.primary),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildToggleRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.outfit(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 0.85,
            child: Switch(
              value: value,
              activeThumbColor: AppColors.primary,
              activeTrackColor: AppColors.primary.withValues(alpha: 0.25),
              inactiveThumbColor: AppColors.textMuted,
              inactiveTrackColor: AppColors.surfaceLight,
              onChanged: (val) {
                HapticFeedback.selectionClick();
                onChanged(val);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPartyCodeField(bool isLight) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.glassBorder),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _codeController,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                    letterSpacing: 2.0,
                  ),
                  decoration: InputDecoration(
                    hintText: "123456",
                    hintStyle: GoogleFonts.inter(fontSize: 14, color: AppColors.textMuted),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.refresh_rounded, color: AppColors.primary, size: 22),
                tooltip: "Generate New Code",
                onPressed: _regeneratePin,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          "Friends can join using this 6-digit code or link",
          style: GoogleFonts.inter(fontSize: 11, color: AppColors.textMuted),
        ),
      ],
    );
  }
}

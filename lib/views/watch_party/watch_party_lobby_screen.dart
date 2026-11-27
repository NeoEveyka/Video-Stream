import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

import '../../models/watch_party_room_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/watch_party_provider.dart';
import '../../providers/theme_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/cnevoz_brand_header.dart';
import 'create_watch_party_screen.dart';
import 'watch_party_room_screen.dart';
import 'widgets/watch_party_banner_art.dart';
import 'widgets/watch_party_info_sheet.dart';
import 'widgets/watch_party_password_dialog.dart';
import 'widgets/watch_party_qr_sheet.dart';

class WatchPartyLobbyScreen extends StatefulWidget {
  final String? prefillUrl;
  final String? prefillTitle;

  const WatchPartyLobbyScreen({
    super.key,
    this.prefillUrl,
    this.prefillTitle,
  });

  @override
  State<WatchPartyLobbyScreen> createState() => _WatchPartyLobbyScreenState();
}

class _WatchPartyLobbyScreenState extends State<WatchPartyLobbyScreen> {
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _publicPartiesKey = GlobalKey();

  int _selectedActionIndex = 0; // 0 = Join with Code, 1 = Scan QR, 2 = Browse, 3 = Create
  String _selectedCategoryFilter = 'All';
  String _searchQuery = '';
  bool _isJoining = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<WatchPartyProvider>().refreshParties();
      if (widget.prefillUrl != null && widget.prefillUrl!.isNotEmpty) {
        _navigateToCreateParty(
          prefillUrl: widget.prefillUrl,
          prefillTitle: widget.prefillTitle,
        );
      }
    });
  }

  @override
  void dispose() {
    _codeController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _navigateToCreateParty({
    String? prefillUrl,
    String? prefillTitle,
    String? prefillThumbnail,
    String? prefillCategory,
    String? prefillDuration,
    String? prefillDescription,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreateWatchPartyScreen(
          initialUrl: prefillUrl,
          initialTitle: prefillTitle,
          initialThumbnail: prefillThumbnail,
          initialCategory: prefillCategory,
          initialDuration: prefillDuration,
          initialDescription: prefillDescription,
        ),
      ),
    );
  }

  Future<void> _handleJoinRoom({required String roomCode, String? providedPassword}) async {
    final cleanCode = roomCode.trim();
    if (cleanCode.length != 6) {
      _showToast('Please enter a valid 6-digit party code', isWarning: true);
      return;
    }

    final auth = context.read<AuthProvider>();
    final partyProvider = context.read<WatchPartyProvider>();

    setState(() => _isJoining = true);

    final success = await partyProvider.joinRoom(
      guestUser: auth.userModel,
      roomCode: cleanCode,
      providedPassword: providedPassword,
    );

    if (!mounted) return;
    setState(() => _isJoining = false);

    if (success) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const WatchPartyRoomScreen()),
      );
    } else {
      final err = partyProvider.joinErrorMessage ?? '';
      if (err == 'PASSWORD_REQUIRED' || err == 'INCORRECT_PASSWORD') {
        if (err == 'INCORRECT_PASSWORD') {
          _showToast('Incorrect password. Please try again.', isError: true);
        }
        // Prompt for password
        final pass = await showWatchPartyPasswordDialog(
          context,
          partyTitle: 'Party #$cleanCode',
        );
        if (pass != null && pass.isNotEmpty && mounted) {
          _handleJoinRoom(roomCode: cleanCode, providedPassword: pass);
        }
      } else {
        _showToast(
          err.isNotEmpty ? err : 'Room not found or expired. Check code with host!',
          isError: true,
        );
      }
    }
  }

  Future<void> _onJoinPartyCard(WatchPartyRoomModel party) async {
    // If party is private and has password, prompt for password first!
    if (party.isPrivate && party.password.isNotEmpty) {
      final pass = await showWatchPartyPasswordDialog(
        context,
        partyTitle: party.videoTitle,
      );
      if (pass != null && mounted) {
        _handleJoinRoom(roomCode: party.roomCode, providedPassword: pass);
      }
    } else {
      // Public Party: Directly join without asking password!
      _handleJoinRoom(roomCode: party.roomCode);
    }
  }

  void _scrollToPublicParties() {
    Scrollable.ensureVisible(
      _publicPartiesKey.currentContext ?? context,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );
  }

  void _showToast(String message, {bool isError = false, bool isWarning = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError
            ? const Color(0xFFEF4444)
            : isWarning
                ? const Color(0xFFF59E0B)
                : const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        elevation: 6,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : isWarning
                      ? Icons.warning_amber_rounded
                      : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final partyProvider = context.watch<WatchPartyProvider>();
    final theme = context.watch<ThemeProvider>();
    final isDark = !theme.isLightTheme;
    final recentParties = partyProvider.recentParties;

    // Theme adaptive colors
    final bgColor = isDark ? theme.backgroundColor : const Color(0xFFFBF9F6);
    final cardBgColor = isDark ? theme.surfaceColor : Colors.white;
    final borderColor = isDark ? theme.glassBorderColor : const Color(0xFFEFECE6);
    final textPrimary = isDark ? theme.textPrimaryColor : const Color(0xFF1E1611);
    final textMuted = isDark ? theme.textMutedColor : const Color(0xFF8C827A);
    final textSecondary = isDark ? theme.textSecondaryColor : const Color(0xFF5B3925);
    final inputBgColor = isDark ? theme.secondaryBackgroundColor : const Color(0xFFFBF9F6);
    final highlightColor = theme.primaryColor;

    // STRICTLY show only genuinely active, non-ended, public parties
    final activePublicParties = partyProvider.publicParties
        .where((p) => p.isActive && !p.isEnded && !p.isPrivate)
        .toList();

    final filteredPublic = activePublicParties.where((p) {
      if (_selectedCategoryFilter != 'All') {
        final cat = p.videoCategory.toLowerCase();
        final target = _selectedCategoryFilter.toLowerCase();
        if (!cat.contains(target) && !target.contains(cat)) {
          return false;
        }
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final title = p.videoTitle.toLowerCase();
        final host = p.hostName.toLowerCase();
        final code = p.roomCode.toLowerCase();
        return title.contains(q) || host.contains(q) || code.contains(q);
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop()
            ? IconButton(
                icon: Icon(Icons.arrow_back_rounded, color: textPrimary, size: 24),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
        title: const CnevozBrandHeader(iconSize: 28, fontSize: 17),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: textMuted.withValues(alpha: 0.6), width: 1.5),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.question_mark_rounded,
                size: 16,
                color: textMuted,
              ),
            ),
            tooltip: "How it works?",
            onPressed: () => showWatchPartyHowItWorksSheet(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => partyProvider.refreshParties(),
        color: AppColors.primary,
        child: SingleChildScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Hero Card with Title, Live Badge & Illustration Art
              _buildHeaderSection(
                activeCount: activePublicParties.length,
                isDark: isDark,
                cardBgColor: cardBgColor,
                borderColor: borderColor,
                textPrimary: textPrimary,
                textMuted: textMuted,
              ),
              const SizedBox(height: 18),

              // Action Pills Row: Join with Code | Scan QR | Browse | + Create Party
              _buildActionPillsRow(
                isDark: isDark,
                cardBgColor: cardBgColor,
                borderColor: borderColor,
                textPrimary: textPrimary,
                textMuted: textMuted,
                highlightColor: highlightColor,
              ),
              const SizedBox(height: 18),

              // Main "Enter Party Code" Card
              _buildEnterPartyCodeCard(
                isDark: isDark,
                cardBgColor: cardBgColor,
                borderColor: borderColor,
                textPrimary: textPrimary,
                textMuted: textMuted,
                inputBgColor: inputBgColor,
                highlightColor: highlightColor,
              ),
              const SizedBox(height: 26),

              // Recent Parties Section
              _buildRecentPartiesSection(
                recentParties: recentParties,
                isDark: isDark,
                cardBgColor: cardBgColor,
                borderColor: borderColor,
                textPrimary: textPrimary,
                textMuted: textMuted,
                textSecondary: textSecondary,
              ),
              if (recentParties.isNotEmpty) const SizedBox(height: 28),

              // Public Parties Section
              Container(
                key: _publicPartiesKey,
                child: _buildPublicPartiesSection(
                  publicParties: filteredPublic,
                  totalActive: activePublicParties.length,
                  isDark: isDark,
                  cardBgColor: cardBgColor,
                  borderColor: borderColor,
                  textPrimary: textPrimary,
                  textMuted: textMuted,
                  textSecondary: textSecondary,
                  inputBgColor: inputBgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderSection({
    required int activeCount,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.25) : const Color(0xFF5B3925).withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      "Watch Party",
                      style: GoogleFonts.outfit(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                    if (activeCount > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEF4444),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "$activeCount LIVE",
                              style: GoogleFonts.inter(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFEF4444),
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  "Watch together in real-time sync with friends, live chat & audio.",
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: textMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          WatchPartyBannerArt(width: 86, height: 76, isDark: isDark),
        ],
      ),
    );
  }

  Widget _buildActionPillsRow({
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
    required Color highlightColor,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          // 1. Join with Code (Selected)
          _buildPillButton(
            index: 0,
            icon: Icons.link_rounded,
            label: "Join with Code",
            isSelected: _selectedActionIndex == 0,
            isDark: isDark,
            cardBgColor: cardBgColor,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textMuted: textMuted,
            highlightColor: highlightColor,
            onTap: () => setState(() => _selectedActionIndex = 0),
          ),
          const SizedBox(width: 8),

          // 2. Scan QR Code
          _buildPillButton(
            index: 1,
            icon: Icons.qr_code_scanner_rounded,
            label: "Scan QR Code",
            isSelected: _selectedActionIndex == 1,
            isDark: isDark,
            cardBgColor: cardBgColor,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textMuted: textMuted,
            highlightColor: highlightColor,
            onTap: () {
              setState(() => _selectedActionIndex = 1);
              showWatchPartyQrSheet(
                context,
                onCodeScanned: (code) {
                  _codeController.text = code;
                  _handleJoinRoom(roomCode: code);
                },
              );
            },
          ),
          const SizedBox(width: 8),

          // 3. Browse Parties
          _buildPillButton(
            index: 2,
            icon: Icons.search_rounded,
            label: "Browse Parties",
            isSelected: _selectedActionIndex == 2,
            isDark: isDark,
            cardBgColor: cardBgColor,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textMuted: textMuted,
            highlightColor: highlightColor,
            onTap: () {
              setState(() => _selectedActionIndex = 2);
              _scrollToPublicParties();
            },
          ),
          const SizedBox(width: 8),

          // 4. + Create Party (Accent Pill)
          GestureDetector(
            onTap: () => _navigateToCreateParty(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: highlightColor,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: highlightColor.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.add, size: 17, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    "Create Party",
                    style: GoogleFonts.outfit(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillButton({
    required int index,
    required IconData icon,
    required String label,
    required bool isSelected,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
    required Color highlightColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? highlightColor : cardBgColor,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isSelected ? highlightColor : borderColor,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: highlightColor.withValues(alpha: 0.28),
                    blurRadius: 7,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 17,
              color: isSelected ? Colors.white : textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 13.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnterPartyCodeCard({
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
    required Color inputBgColor,
    required Color highlightColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with Help & How it works?
          Row(
            children: [
              Text(
                "Enter Party Code",
                style: GoogleFonts.outfit(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => showWatchPartyHowItWorksSheet(context),
                child: Icon(Icons.help_outline_rounded, size: 16, color: textMuted),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => showWatchPartyHowItWorksSheet(context),
                child: Text(
                  "How it works?",
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: highlightColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Code Text Input
          Container(
            decoration: BoxDecoration(
              color: inputBgColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _codeController.text.isNotEmpty ? highlightColor : borderColor,
                width: _codeController.text.isNotEmpty ? 1.5 : 1,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(Icons.pin_rounded, size: 20, color: _codeController.text.isNotEmpty ? highlightColor : textMuted),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _codeController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    cursorColor: highlightColor,
                    onChanged: (_) => setState(() {}),
                    style: GoogleFonts.outfit(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 3.0,
                      color: textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: "Enter 6-digit PIN",
                      hintStyle: GoogleFonts.inter(
                        fontSize: 13.5,
                        letterSpacing: 0,
                        fontWeight: FontWeight.normal,
                        color: textMuted,
                      ),
                      counterText: "",
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onSubmitted: (code) => _handleJoinRoom(roomCode: code),
                  ),
                ),
                if (_codeController.text.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() => _codeController.clear()),
                    child: Icon(Icons.cancel_rounded, size: 18, color: textMuted),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Join Party > Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isJoining
                  ? null
                  : () => _handleJoinRoom(roomCode: _codeController.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: highlightColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: highlightColor.withValues(alpha: 0.6),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: _isJoining
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          "Join Party",
                          style: GoogleFonts.outfit(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right_rounded, size: 20),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentPartiesSection({
    required List<WatchPartyRoomModel> recentParties,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
    required Color textSecondary,
  }) {
    if (recentParties.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "Recent Parties",
              style: GoogleFonts.outfit(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            GestureDetector(
              onTap: () {},
              child: Row(
                children: [
                  Text(
                    "See All",
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.primary),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Horizontal Carousel
        SizedBox(
          height: 215,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: recentParties.length,
            separatorBuilder: (context, index) => const SizedBox(width: 14),
            itemBuilder: (ctx, index) {
              final party = recentParties[index];
              return _buildRecentPartyCard(
                party: party,
                isDark: isDark,
                cardBgColor: cardBgColor,
                borderColor: borderColor,
                textPrimary: textPrimary,
                textMuted: textMuted,
                textSecondary: textSecondary,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecentPartyCard({
    required WatchPartyRoomModel party,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
    required Color textSecondary,
  }) {
    final isLive = party.isActive && !party.isEnded;

    void onCardAction() {
      if (isLive) {
        _onJoinPartyCard(party);
      } else {
        // Party has ended -> instant Replay / Re-host with all video details prefilled!
        _navigateToCreateParty(
          prefillUrl: party.originalUrl.isNotEmpty ? party.originalUrl : party.playableUrl,
          prefillTitle: party.videoTitle,
          prefillThumbnail: party.videoThumbnail,
          prefillCategory: party.videoCategory,
          prefillDuration: party.videoDuration,
          prefillDescription: party.videoDescription,
        );
      }
    }

    return InkWell(
      onTap: onCardAction,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 180,
        decoration: BoxDecoration(
          color: cardBgColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail with Badges
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                children: [
                  CachedNetworkImage(
                    imageUrl: party.videoThumbnail.isNotEmpty
                        ? party.videoThumbnail
                        : 'https://images.unsplash.com/photo-1517604931442-7e0c8ed2963c?w=800&auto=format&fit=crop&q=80',
                    height: 96,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
                    errorWidget: (context, url, error) => Container(
                      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                      child: const Icon(Icons.movie_rounded, color: Colors.grey),
                    ),
                  ),
                  // Status Badge Top-Left (LIVE vs Ended)
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isLive ? const Color(0xFF10B981) : Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isLive) ...[
                            Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            isLive ? "LIVE" : "Ended",
                            style: GoogleFonts.inter(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Privacy Badge Top-Right (Lock for Private, Globe for Public)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            party.isPrivate ? Icons.lock_rounded : Icons.public_rounded,
                            size: 10,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            party.isPrivate ? "PIN" : "Public",
                            style: GoogleFonts.inter(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Viewers Badge Bottom-Left
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.group_rounded, size: 11, color: Colors.white),
                          const SizedBox(width: 4),
                          Text(
                            "${party.participantCount}",
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Duration Badge Bottom-Right
                  if (party.videoDuration.isNotEmpty)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          party.videoDuration,
                          style: GoogleFonts.inter(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Title
            Text(
              party.videoTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 3),

            // Hosted by info
            Row(
              children: [
                Text(
                  "By",
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: textMuted,
                  ),
                ),
                const SizedBox(width: 4),
                ClipOval(
                  child: CachedNetworkImage(
                    imageUrl: party.hostPhoto.isNotEmpty
                        ? party.hostPhoto
                        : 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=120&auto=format&fit=crop&q=80',
                    width: 14,
                    height: 14,
                    fit: BoxFit.cover,
                    errorWidget: (context, url, error) => const Icon(Icons.person, size: 12),
                  ),
                ),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(
                    party.hostName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.primary : const Color(0xFF5B3925),
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),

            // Button: "Join" if live, "Re-host" / "Replay" if ended
            SizedBox(
              width: double.infinity,
              height: 32,
              child: ElevatedButton(
                onPressed: onCardAction,
                style: ElevatedButton.styleFrom(
                  backgroundColor: isLive
                      ? (isDark ? AppColors.primary.withValues(alpha: 0.22) : AppColors.primary.withValues(alpha: 0.12))
                      : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF3F4F6)),
                  foregroundColor: isLive
                      ? AppColors.primary
                      : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)),
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isLive && party.isPrivate) ...[
                      Icon(
                        Icons.lock_rounded,
                        size: 12,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 4),
                    ] else if (!isLive) ...[
                      Icon(
                        Icons.replay_rounded,
                        size: 13,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      isLive ? "Join" : "Re-host",
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPublicPartiesSection({
    required List<WatchPartyRoomModel> publicParties,
    required int totalActive,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
    required Color textSecondary,
    required Color inputBgColor,
  }) {
    final partyProvider = context.read<WatchPartyProvider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  "Public Parties",
                  style: GoogleFonts.outfit(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                if (totalActive > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          "$totalActive LIVE",
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF10B981),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            GestureDetector(
              onTap: () => partyProvider.refreshParties(),
              child: Row(
                children: [
                  Icon(Icons.refresh_rounded, size: 16, color: AppColors.primary),
                  const SizedBox(width: 4),
                  Text(
                    "Refresh",
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Search Active Parties Input
        Container(
          decoration: BoxDecoration(
            color: inputBgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.02),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 19, color: textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: "Search active parties by title, host, or code...",
                    hintStyle: GoogleFonts.inter(
                      fontSize: 13,
                      color: textMuted,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
              if (_searchQuery.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  child: Icon(Icons.cancel_rounded, size: 17, color: textMuted),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Category Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              _buildCategoryChip("All", isDark: isDark, cardBgColor: cardBgColor, borderColor: borderColor, textPrimary: textPrimary),
              const SizedBox(width: 8),
              _buildCategoryChip("Anime", isDark: isDark, cardBgColor: cardBgColor, borderColor: borderColor, textPrimary: textPrimary),
              const SizedBox(width: 8),
              _buildCategoryChip("TV Series", isDark: isDark, cardBgColor: cardBgColor, borderColor: borderColor, textPrimary: textPrimary),
              const SizedBox(width: 8),
              _buildCategoryChip("Movie", isDark: isDark, cardBgColor: cardBgColor, borderColor: borderColor, textPrimary: textPrimary),
              const SizedBox(width: 8),
              _buildCategoryChip("Music", isDark: isDark, cardBgColor: cardBgColor, borderColor: borderColor, textPrimary: textPrimary),
              const SizedBox(width: 8),
              _buildCategoryChip("Sports", isDark: isDark, cardBgColor: cardBgColor, borderColor: borderColor, textPrimary: textPrimary),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Content: Empty State vs List of Active Parties
        if (publicParties.isEmpty)
          _buildEmptyPublicPartiesState(
            isDark: isDark,
            cardBgColor: cardBgColor,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textMuted: textMuted,
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: publicParties.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (ctx, index) {
              final party = publicParties[index];
              return _buildPublicPartyItem(
                party: party,
                isDark: isDark,
                cardBgColor: cardBgColor,
                borderColor: borderColor,
                textPrimary: textPrimary,
                textMuted: textMuted,
                textSecondary: textSecondary,
                inputBgColor: inputBgColor,
              );
            },
          ),
      ],
    );
  }

  Widget _buildEmptyPublicPartiesState({
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
  }) {
    final isFiltered = _searchQuery.isNotEmpty || _selectedCategoryFilter != 'All';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: isDark ? AppColors.primary.withValues(alpha: 0.15) : AppColors.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark ? AppColors.primary.withValues(alpha: 0.3) : AppColors.primary.withValues(alpha: 0.25),
                width: 1.5,
              ),
            ),
            child: Icon(
              Icons.sensors_rounded,
              size: 26,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            isFiltered ? "No Matching Parties" : "No Active Public Parties",
            style: GoogleFonts.outfit(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isFiltered
                ? "No live party matches your search. Try changing keywords or category filter."
                : "There are currently no public parties streaming. Start your own party and friends can join with 1-tap!",
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              color: textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          if (isFiltered)
            TextButton.icon(
              onPressed: () {
                setState(() {
                  _searchQuery = '';
                  _searchController.clear();
                  _selectedCategoryFilter = 'All';
                });
              },
              icon: Icon(Icons.refresh_rounded, size: 16, color: AppColors.primary),
              label: Text(
                "Reset Filters",
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: () => _navigateToCreateParty(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                "Start Watch Party",
                style: GoogleFonts.outfit(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(
    String title, {
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
  }) {
    final isSelected = _selectedCategoryFilter == title;
    return GestureDetector(
      onTap: () => setState(() => _selectedCategoryFilter = title),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : cardBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : borderColor,
          ),
        ),
        child: Text(
          title,
          style: GoogleFonts.outfit(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            color: isSelected ? Colors.white : (isDark ? textPrimary : const Color(0xFF756F68)),
          ),
        ),
      ),
    );
  }

  Widget _buildPublicPartyItem({
    required WatchPartyRoomModel party,
    required bool isDark,
    required Color cardBgColor,
    required Color borderColor,
    required Color textPrimary,
    required Color textMuted,
    required Color textSecondary,
    required Color inputBgColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          // Left Thumbnail with LIVE & Viewers badge
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              children: [
                CachedNetworkImage(
                  imageUrl: party.videoThumbnail.isNotEmpty
                      ? party.videoThumbnail
                      : 'https://images.unsplash.com/photo-1578632767115-351597cf2477?w=800&auto=format&fit=crop&q=80',
                  width: 95,
                  height: 65,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
                  errorWidget: (context, url, error) => Container(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                    child: const Icon(Icons.movie_rounded, color: Colors.grey),
                  ),
                ),
                // Red LIVE badge Top-Left
                Positioned(
                  left: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          "LIVE",
                          style: GoogleFonts.inter(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Viewers badge Bottom-Left
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.group_rounded, size: 10, color: Colors.white),
                        const SizedBox(width: 3),
                        Text(
                          "${party.participantCount}",
                          style: GoogleFonts.inter(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Middle Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  party.videoTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                // Host info
                Row(
                  children: [
                    ClipOval(
                      child: CachedNetworkImage(
                        imageUrl: party.hostPhoto.isNotEmpty
                            ? party.hostPhoto
                            : 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?w=120&auto=format&fit=crop&q=80',
                        width: 13,
                        height: 13,
                        fit: BoxFit.cover,
                        errorWidget: (context, url, error) => const Icon(Icons.person, size: 10),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        party.hostName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF5B3925),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    // Category icon + text
                    Icon(
                      party.videoCategory.toLowerCase().contains("anime")
                          ? Icons.sports_martial_arts_rounded
                          : Icons.movie_outlined,
                      size: 12,
                      color: textMuted,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      party.videoCategory,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Room Code Chip
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: isDark ? inputBgColor : const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        "#${party.roomCode}",
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isDark ? textMuted : const Color(0xFF6B7280),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),

          // Right Soft Blue Join Button (Instant 1-tap join for public)
          SizedBox(
            width: 68,
            height: 34,
            child: ElevatedButton(
              onPressed: () => _onJoinPartyCard(party),
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? AppColors.primary.withValues(alpha: 0.22)
                    : AppColors.primary.withValues(alpha: 0.12),
                foregroundColor: AppColors.primary,
                elevation: 0,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
              ),
              child: Text(
                "Join",
                style: GoogleFonts.outfit(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

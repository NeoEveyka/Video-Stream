import 'dart:io' show Platform;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/direct_connection_model.dart';
import '../../models/in_app_notification_item.dart';
import '../../providers/auth_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../../providers/theme_provider.dart';
import '../../providers/update_provider.dart';
import '../../services/in_app_notification_store.dart';
import '../../utils/constants.dart';
import '../../widgets/cnevoz_brand_header.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  // Filter tabs: 'All', 'Requests', 'Updates', 'Security', 'System'
  String _selectedFilter = 'All';

  static final List<List<Color>> _avatarGradients = [
    [const Color(0xFF6366F1), const Color(0xFF8B5CF6)],
    [const Color(0xFF0EA5E9), const Color(0xFF2563EB)],
    [const Color(0xFF10B981), const Color(0xFF059669)],
    [const Color(0xFFF59E0B), const Color(0xFFD97706)],
    [const Color(0xFFEC4899), const Color(0xFFDB2777)],
    [const Color(0xFF8B5CF6), const Color(0xFF6D28D9)],
    [const Color(0xFF14B8A6), const Color(0xFF0D9488)],
    [const Color(0xFFF43F5E), const Color(0xFFE11D48)],
  ];

  List<Color> _getAvatarGradient(String seed) {
    if (seed.isEmpty) return _avatarGradients[0];
    final hash = seed.codeUnits.fold(0, (prev, elem) => prev + elem);
    return _avatarGradients[hash % _avatarGradients.length];
  }

  String _formatRelativeTime(DateTime dt) {
    if (dt.year < 2000) return 'Just now';
    final now = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('dd MMM, hh:mm a').format(dt);
  }

  @override
  void initState() {
    super.initState();
    // Proactively check update cache on opening notification screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final updateProv = context.read<UpdateProvider>();
      if (updateProv.latestUpdate == null && !updateProv.isChecking) {
        updateProv.checkForUpdates(force: false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final auth = context.watch<AuthProvider>();
    final myUid = auth.userModel.uid;
    final chatProvider = context.watch<DirectChatProvider>();
    final notifStore = context.watch<InAppNotificationStore>();
    final updateProvider = context.watch<UpdateProvider>();

    final connections = chatProvider.connections;
    final incomingRequests = connections.where((c) => c.isIncomingRequest(myUid)).toList();

    // Counts
    final int requestCount = incomingRequests.length;
    final int updateCount = (updateProvider.latestUpdate != null || updateProvider.isUpdateAvailable)
        ? 1
        : notifStore.getCategoryCount(NotificationCategory.update);
    final int securityCount = notifStore.getCategoryCount(NotificationCategory.security);
    final int systemCount = notifStore.getCategoryCount(NotificationCategory.system);
    final int totalCount = requestCount + notifStore.unreadCount;

    final isDark = !theme.isLightTheme;
    final bgDark = const Color(0xFF0B1118);
    final cardBg = isDark ? const Color(0xFF111A24) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2D3D) : const Color(0xFFE5E7EB);

    return Scaffold(
      backgroundColor: isDark ? bgDark : const Color(0xFFF9FAFB),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF0F1722) : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: theme.textPrimaryColor,
            size: 19,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            Text(
              "Notifications",
              style: TextStyle(
                color: theme.textPrimaryColor,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            if (totalCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0070F3), Color(0xFF0091FF)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0070F3).withValues(alpha: 0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  "$totalCount",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          // Refresh / Check for Updates
          IconButton(
            tooltip: "Check for Updates",
            icon: updateProvider.isChecking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0070F3)),
                  )
                : Icon(
                    Icons.sync_rounded,
                    color: theme.textSecondaryColor,
                    size: 21,
                  ),
            onPressed: updateProvider.isChecking
                ? null
                : () async {
                    HapticFeedback.lightImpact();
                    final up = await updateProvider.checkForUpdates(force: true);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(up != null
                              ? "New update available: v${up.version}!"
                              : "CNEVOZ is up to date (v${updateProvider.currentVersion})"),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      );
                    }
                  },
          ),
          // Mark all as read
          IconButton(
            tooltip: "Mark all as read",
            icon: Icon(
              Icons.done_all_rounded,
              color: theme.textSecondaryColor,
              size: 21,
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              notifStore.markAllAsRead();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text("All notifications marked as read"),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
          ),
          // Clear All Options
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: theme.textSecondaryColor, size: 21),
            color: isDark ? const Color(0xFF1A2634) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: borderColor),
            ),
            onSelected: (val) {
              if (val == 'clear_all') {
                _showClearConfirmation(context, notifStore);
              } else if (val == 'check_update') {
                updateProvider.checkForUpdates(force: true);
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'check_update',
                child: Row(
                  children: [
                    const Icon(Icons.system_update_rounded, size: 18, color: Color(0xFF0070F3)),
                    const SizedBox(width: 10),
                    Text(
                      "Check for updates",
                      style: TextStyle(color: theme.textPrimaryColor, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'clear_all',
                child: const Row(
                  children: [
                    Icon(Icons.delete_sweep_outlined, size: 18, color: Color(0xFFEF4444)),
                    SizedBox(width: 10),
                    Text(
                      "Clear notifications",
                      style: TextStyle(color: Color(0xFFEF4444), fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // ── Filter Tabs Bar (Horizontal scrolling pills) ─────────────────
          Container(
            color: isDark ? const Color(0xFF0F1722) : Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _buildFilterTab("All", count: totalCount, isDark: isDark),
                  const SizedBox(width: 8),
                  _buildFilterTab("Requests", count: requestCount, isDark: isDark),
                  const SizedBox(width: 8),
                  _buildFilterTab("Updates", count: updateCount, isDark: isDark, isHighlight: updateCount > 0),
                  const SizedBox(width: 8),
                  _buildFilterTab("Security", count: securityCount, isDark: isDark),
                  const SizedBox(width: 8),
                  _buildFilterTab("System", count: systemCount, isDark: isDark),
                ],
              ),
            ),
          ),
          Divider(height: 1, thickness: 0.8, color: borderColor),

          // ── Notifications Content List ───────────────────────────────────
          Expanded(
            child: _buildNotificationsBody(
              theme: theme,
              isDark: isDark,
              cardBg: cardBg,
              borderColor: borderColor,
              incomingRequests: incomingRequests,
              myUid: myUid,
              chatProvider: chatProvider,
              notifStore: notifStore,
              updateProvider: updateProvider,
            ),
          ),
        ],
      ),
    );
  }

  // ── FILTER TAB PILL ────────────────────────────────────────────────────────
  Widget _buildFilterTab(
    String label, {
    int count = 0,
    required bool isDark,
    bool isHighlight = false,
  }) {
    final isSelected = _selectedFilter == label;

    Color bg;
    Color fg;
    BorderSide border;

    if (isSelected) {
      bg = isDark ? const Color(0xFF0070F3).withValues(alpha: 0.22) : const Color(0xFFD6EBFF);
      fg = const Color(0xFF0070F3);
      border = BorderSide(color: const Color(0xFF0070F3).withValues(alpha: 0.6), width: 1.2);
    } else {
      bg = isDark ? const Color(0xFF16202C) : const Color(0xFFF3F4F6);
      fg = isDark ? const Color(0xFF94A3B8) : const Color(0xFF4B5563);
      border = BorderSide(
        color: isHighlight
            ? const Color(0xFF0070F3).withValues(alpha: 0.4)
            : (isDark ? const Color(0xFF223142) : Colors.transparent),
        width: 1,
      );
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedFilter = label);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.fromBorderSide(border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? const Color(0xFF38BDF8) : fg,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 13,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF0070F3)
                      : (isDark ? const Color(0xFF334155) : const Color(0xFF9CA3AF)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── BODY CONTENT ROUTER ───────────────────────────────────────────────────
  Widget _buildNotificationsBody({
    required ThemeProvider theme,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required List<DirectConnectionModel> incomingRequests,
    required String myUid,
    required DirectChatProvider chatProvider,
    required InAppNotificationStore notifStore,
    required UpdateProvider updateProvider,
  }) {
    final showRequests = _selectedFilter == 'All' || _selectedFilter == 'Requests';
    final showUpdates = _selectedFilter == 'All' || _selectedFilter == 'Updates';
    final showSecurity = _selectedFilter == 'All' || _selectedFilter == 'Security';
    final showSystem = _selectedFilter == 'All' || _selectedFilter == 'System';

    final securityNotifs = notifStore.getByCategory(NotificationCategory.security);
    final systemNotifs = notifStore.getByCategory(NotificationCategory.system);
    final updateNotifs = notifStore.getByCategory(NotificationCategory.update);

    final hasRequests = showRequests && incomingRequests.isNotEmpty;
    final hasUpdates = showUpdates &&
        (updateProvider.latestUpdate != null || updateNotifs.isNotEmpty || _selectedFilter == 'Updates');
    final hasSecurity = showSecurity && securityNotifs.isNotEmpty;
    final hasSystem = showSystem && systemNotifs.isNotEmpty;

    final hasAny = hasRequests || hasUpdates || hasSecurity || hasSystem;

    if (!hasAny) {
      return _buildEmptyState(theme, isDark, _selectedFilter);
    }

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      children: [
        // ── 1. APP UPDATES SECTION (With Direct Download & Install) ─────────
        if (hasUpdates) ...[
          _buildSectionHeader(
            title: "APP UPDATES & RELEASES",
            badge: updateProvider.latestUpdate != null ? "NEW UPDATE" : null,
            badgeColor: const Color(0xFF0070F3),
          ),
          _buildAppUpdateCard(
            theme: theme,
            isDark: isDark,
            cardBg: cardBg,
            borderColor: borderColor,
            updateProvider: updateProvider,
            updateNotifs: updateNotifs,
          ),
          const SizedBox(height: 14),
        ],

        // ── 2. PENDING REQUESTS SECTION ─────────────────────────────────────
        if (hasRequests) ...[
          _buildSectionHeader(
            title: "CONNECTION REQUESTS (${incomingRequests.length})",
            badge: "ACTION REQUIRED",
            badgeColor: const Color(0xFF8B5CF6),
          ),
          ...incomingRequests.map((conn) => _buildFriendRequestCard(
                conn: conn,
                myUid: myUid,
                chatProvider: chatProvider,
                theme: theme,
                isDark: isDark,
                cardBg: cardBg,
                borderColor: borderColor,
              )),
          const SizedBox(height: 14),
        ],

        // ── 3. SECURITY & AUTHENTICATION SECTION ────────────────────────────
        if (hasSecurity) ...[
          _buildSectionHeader(
            title: "SECURITY & AUTHENTICATION",
            badge: "PROTECTED",
            badgeColor: const Color(0xFF10B981),
          ),
          ...securityNotifs.map((item) => _buildSecurityCard(
                item: item,
                theme: theme,
                isDark: isDark,
                cardBg: cardBg,
                borderColor: borderColor,
                notifStore: notifStore,
              )),
          const SizedBox(height: 14),
        ],

        // ── 4. SYSTEM & CNEVOZ ANNOUNCEMENTS SECTION ─────────────────────────
        if (hasSystem) ...[
          _buildSectionHeader(
            title: "CNEVOZ UPDATES & SYSTEM",
            badge: "OFFICIAL",
            badgeColor: const Color(0xFF0284C7),
          ),
          ...systemNotifs.map((item) => _buildSystemCard(
                item: item,
                theme: theme,
                isDark: isDark,
                cardBg: cardBg,
                borderColor: borderColor,
                notifStore: notifStore,
              )),
        ],
      ],
    );
  }

  // ── SECTION HEADER ────────────────────────────────────────────────────────
  Widget _buildSectionHeader({
    required String title,
    String? badge,
    Color? badgeColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF6B7280),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: (badgeColor ?? const Color(0xFF0070F3)).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: (badgeColor ?? const Color(0xFF0070F3)).withValues(alpha: 0.4),
                  width: 0.8,
                ),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  color: badgeColor ?? const Color(0xFF0070F3),
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── 🚀 1. APP UPDATE CARD (DIRECT DOWNLOAD & INSTALL) ─────────────────────
  Widget _buildAppUpdateCard({
    required ThemeProvider theme,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required UpdateProvider updateProvider,
    required List<InAppNotificationItem> updateNotifs,
  }) {
    final update = updateProvider.latestUpdate;
    final isDownloading = updateProvider.isDownloading;
    final isCompleted = updateProvider.isDownloadCompleted;
    final isChecking = updateProvider.isChecking;

    // If no update is found and user is on "Updates" filter, show "Up to Date" status card
    if (update == null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF10B981), Color(0xFF059669)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(
                    child: Icon(Icons.verified_rounded, color: Colors.white, size: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "CNEVOZ is Up to Date",
                        style: TextStyle(
                          color: theme.textPrimaryColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Current Version: v${updateProvider.currentVersion} • All services active",
                        style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0070F3),
                  side: const BorderSide(color: Color(0xFF0070F3)),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: isChecking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0070F3)),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  isChecking ? "Checking for Updates..." : "Check for Updates",
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                onPressed: isChecking
                    ? null
                    : () async {
                        HapticFeedback.lightImpact();
                        await updateProvider.checkForUpdates(force: true);
                      },
              ),
            ),
          ],
        ),
      );
    }

    // 🌟 ACTIVE APP UPDATE CARD
    final notes = update.cleanNotesLines;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF0070F3).withValues(alpha: isDark ? 0.4 : 0.6),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0070F3).withValues(alpha: isDark ? 0.15 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top Row: Header Badge & Version ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0070F3), Color(0xFF00C6FF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0070F3).withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(Icons.rocket_launch_rounded, color: Colors.white, size: 24),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0070F3).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: const Color(0xFF0070F3).withValues(alpha: 0.4),
                              width: 0.8,
                            ),
                          ),
                          child: const Text(
                            "APP UPDATE",
                            style: TextStyle(
                              color: Color(0xFF0070F3),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "v${update.version}",
                            style: TextStyle(
                              color: theme.textPrimaryColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          update.formattedDate,
                          style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      update.title,
                      style: TextStyle(
                        color: theme.textPrimaryColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // ── Specs / Metadata Row ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0D1520) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 14, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                const SizedBox(width: 6),
                Text(
                  "Current: v${updateProvider.currentVersion}",
                  style: TextStyle(
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_forward_rounded, size: 12, color: Color(0xFF9CA3AF)),
                const SizedBox(width: 8),
                Text(
                  "New: v${update.version}",
                  style: const TextStyle(
                    color: Color(0xFF10B981),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    update.formattedSize,
                    style: const TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // ── Release Notes Highlights ──
          if (notes.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 4),
              child: Text(
                "What's New in this Version:",
                style: TextStyle(
                  color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ...notes.take(3).map((note) => Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "• ",
                        style: TextStyle(color: Color(0xFF0070F3), fontWeight: FontWeight.bold),
                      ),
                      Expanded(
                        child: Text(
                          note,
                          style: TextStyle(
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
            const SizedBox(height: 12),
          ],

          // ── ⚡ ACTION ROW: DIRECT DOWNLOAD & INSTALL ──
          if (isDownloading) ...[
            // Progress details
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Downloading APK... ${(updateProvider.downloadProgress * 100).toStringAsFixed(0)}%",
                      style: const TextStyle(
                        color: Color(0xFF0070F3),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      updateProvider.speedText,
                      style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11.5),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: updateProvider.downloadProgress > 0 ? updateProvider.downloadProgress : null,
                    minHeight: 7,
                    backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF0070F3)),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Remaining: ${updateProvider.timeRemaining}",
                      style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
                    ),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        updateProvider.cancelDownload();
                      },
                      child: const Text(
                        "Cancel",
                        style: TextStyle(
                          color: Color(0xFFEF4444),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ] else if (isCompleted) ...[
            // Install Ready Button
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.install_mobile_rounded, size: 18),
                    label: const Text(
                      "Install Update Now",
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                    ),
                    onPressed: () async {
                      HapticFeedback.heavyImpact();
                      final ok = await updateProvider.installDownloadedUpdate();
                      if (!ok && mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(updateProvider.errorMessage ?? "Could not launch installer"),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: "Re-download",
                  icon: const Icon(Icons.download_rounded, color: Color(0xFF0070F3), size: 20),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    updateProvider.startDownload();
                  },
                ),
              ],
            ),
          ] else ...[
            // Direct Download & Install Button
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0070F3),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text(
                      "Download & Install Update",
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    onPressed: () async {
                      HapticFeedback.mediumImpact();
                      await updateProvider.startDownload();
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── 👥 2. FRIEND / CONNECTION REQUEST CARD ────────────────────────────────
  Widget _buildFriendRequestCard({
    required DirectConnectionModel conn,
    required String myUid,
    required DirectChatProvider chatProvider,
    required ThemeProvider theme,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
  }) {
    final senderName = conn.getOtherUserName(myUid);
    final senderPhoto = conn.getOtherUserPhoto(myUid);
    final gradient = _getAvatarGradient(conn.connectionId + senderName);
    final initial = senderName.trim().isNotEmpty ? senderName.trim()[0].toUpperCase() : 'U';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top tag row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                    width: 0.8,
                  ),
                ),
                child: const Text(
                  "FRIEND REQUEST",
                  style: TextStyle(
                    color: Color(0xFF8B5CF6),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _formatRelativeTime(conn.createdAt),
                style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // User info row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: senderPhoto.isEmpty
                      ? LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight)
                      : null,
                ),
                child: ClipOval(
                  child: senderPhoto.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: senderPhoto,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => Center(
                            child: Text(
                              initial,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ),
                        )
                      : Center(
                          child: Text(
                            initial,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(
                      text: TextSpan(
                        style: TextStyle(
                          color: theme.textPrimaryColor,
                          fontSize: 14.5,
                          height: 1.3,
                        ),
                        children: [
                          TextSpan(
                            text: senderName,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const TextSpan(text: " sent you a connection request to stream and watch party together."),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Action Buttons: Accept & Decline
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0070F3),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 9.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text(
                    "Accept",
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    await chatProvider.acceptConnectionRequest(conn.connectionId);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text("Connected with $senderName! You can chat now."),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFEF4444),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    padding: const EdgeInsets.symmetric(vertical: 9.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text(
                    "Decline",
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    await chatProvider.declineConnectionRequest(conn.connectionId);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 🛡️ 3. SECURITY & AUTHENTICATION CARD ──────────────────────────────────
  Widget _buildSecurityCard({
    required InAppNotificationItem item,
    required ThemeProvider theme,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required InAppNotificationStore notifStore,
  }) {
    final type = item.metadata['type']?.toString() ?? 'security';
    final isPasswordChange = type == 'password_change';
    final isLogin = type == 'login';
    final isSignUp = type == 'signup';

    Color accentColor;
    IconData icon;
    String tagLabel;

    if (isPasswordChange) {
      accentColor = const Color(0xFFF59E0B);
      icon = Icons.key_rounded;
      tagLabel = "PASSWORD CHANGED";
    } else if (isLogin) {
      accentColor = const Color(0xFF10B981);
      icon = Icons.lock_open_rounded;
      tagLabel = "SUCCESSFUL LOGIN";
    } else if (isSignUp) {
      accentColor = const Color(0xFF06B6D4);
      icon = Icons.person_add_alt_1_rounded;
      tagLabel = "ACCOUNT CREATED";
    } else {
      accentColor = const Color(0xFF10B981);
      icon = Icons.shield_rounded;
      tagLabel = "SECURITY";
    }

    final device = item.metadata['device']?.toString() ??
        (Platform.isAndroid ? "Android Phone" : (kIsWeb ? "Web Browser" : "Windows PC"));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: item.isRead
              ? borderColor
              : accentColor.withValues(alpha: isDark ? 0.4 : 0.5),
          width: item.isRead ? 1 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Tag & Relative Time
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.4),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  tagLabel,
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const Spacer(),
              if (!item.isRead) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFF0070F3),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                _formatRelativeTime(item.timestamp),
                style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Main Row: Icon + Title & Message
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Icon(icon, color: accentColor, size: 22),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: TextStyle(
                        color: theme.textPrimaryColor,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.message,
                      style: TextStyle(
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF6B7280),
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Structured Metadata Chips
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0D1520) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor, width: 0.6),
            ),
            child: Row(
              children: [
                Icon(Icons.devices_rounded, size: 13, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                const SizedBox(width: 6),
                Text(
                  device,
                  style: TextStyle(
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                const Text("•", style: TextStyle(color: Color(0xFF9CA3AF))),
                const SizedBox(width: 10),
                Icon(Icons.shield_outlined, size: 13, color: accentColor),
                const SizedBox(width: 5),
                Text(
                  "Verified TLS 1.3",
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    notifStore.markAsRead(item.id);
                  },
                  child: Text(
                    item.isRead ? "Read" : "Mark Read",
                    style: TextStyle(
                      color: item.isRead ? const Color(0xFF9CA3AF) : const Color(0xFF0070F3),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── 📢 4. SYSTEM / CNEVOZ ANNOUNCEMENT CARD ──────────────────────────────
  Widget _buildSystemCard({
    required InAppNotificationItem item,
    required ThemeProvider theme,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required InAppNotificationStore notifStore,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tag & Time Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.4),
                    width: 0.8,
                  ),
                ),
                child: const Text(
                  "CNEVOZ OFFICIAL",
                  style: TextStyle(
                    color: Color(0xFF0284C7),
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _formatRelativeTime(item.timestamp),
                style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Content Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Center(
                  child: CnevozLogoIcon(
                    size: 26,
                    useBadge: false,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: TextStyle(
                        color: theme.textPrimaryColor,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.message,
                      style: TextStyle(
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF6B7280),
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── EMPTY STATE ───────────────────────────────────────────────────────────
  Widget _buildEmptyState(ThemeProvider theme, bool isDark, String filter) {
    IconData icon;
    String title;
    String subtitle;

    switch (filter) {
      case 'Requests':
        icon = Icons.people_outline_rounded;
        title = "No Pending Requests";
        subtitle = "When friends invite you to streams or watch parties, their requests will appear here.";
        break;
      case 'Updates':
        icon = Icons.cloud_done_outlined;
        title = "App is Up to Date";
        subtitle = "You are on the latest version of CNEVOZ Streams. Tap 'Check for updates' above to re-check.";
        break;
      case 'Security':
        icon = Icons.security_rounded;
        title = "No Security Alerts";
        subtitle = "Your account is secure. Password changes, new logins, and session activities will be tracked here.";
        break;
      case 'System':
        icon = Icons.notifications_none_rounded;
        title = "No System Notices";
        subtitle = "All system notices and feature updates from CNEVOZ will appear right here.";
        break;
      default:
        icon = Icons.notifications_active_outlined;
        title = "No Notifications Here";
        subtitle = "You are all caught up! New friend requests, system updates, and security alerts will appear here.";
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF16202C) : const Color(0xFFEFF6FF),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark ? const Color(0xFF223142) : const Color(0xFFBFDBFE),
                  width: 1.5,
                ),
              ),
              child: Icon(
                icon,
                color: const Color(0xFF0070F3),
                size: 38,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: TextStyle(
                color: theme.textPrimaryColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF6B7280),
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── CLEAR CONFIRMATION DIALOG ─────────────────────────────────────────────
  void _showClearConfirmation(BuildContext context, InAppNotificationStore store) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text("Clear Notifications?", style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          "Are you sure you want to clear your stored notifications? This action cannot be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              store.clearAll();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Notifications cleared"),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text("Clear All"),
          ),
        ],
      ),
    );
  }
}

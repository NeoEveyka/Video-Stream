import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/direct_chat_message_model.dart';
import '../../models/direct_connection_model.dart';
import '../../models/call_session_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../../providers/direct_call_provider.dart';
import '../../services/direct_chat_service.dart';
import '../../services/chat_theme_service.dart';
import '../../utils/responsive_util.dart';
import '../../utils/constants.dart';
import '../../widgets/cnevoz_brand_header.dart';
import 'direct_chat_screen.dart';
import 'sub_screens/blocked_users_screen.dart';
import 'sub_screens/direct_call_screen.dart';
import 'widgets/chat_qr_connect_sheet.dart';
import 'widgets/friend_requests_view.dart';

/// Ultra Smooth Curved Spring Page Route for Chat Screens
class SmoothChatPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  SmoothChatPageRoute({required this.page})
    : super(
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.08, 0),
              end: Offset.zero,
            ).animate(curved),
            child: FadeTransition(
              opacity: Tween<double>(begin: 0.0, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      );
}

class DirectChatListScreen extends StatefulWidget {
  const DirectChatListScreen({super.key});

  @override
  State<DirectChatListScreen> createState() => _DirectChatListScreenState();
}

class _DirectChatListScreenState extends State<DirectChatListScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedFilter = 'All';
  DirectConnectionModel? _selectedConnection;
  Timer? _presencePollTimer;

  // Curated modern gradient pairs for avatars without photo
  static final List<List<Color>> _avatarGradients = [
    [const Color(0xFF6366F1), const Color(0xFF8B5CF6)], // Indigo to Purple
    [const Color(0xFF0EA5E9), const Color(0xFF2563EB)], // Sky to Blue
    [const Color(0xFF10B981), const Color(0xFF059669)], // Emerald to Teal
    [const Color(0xFFF59E0B), const Color(0xFFD97706)], // Amber to Orange
    [const Color(0xFFEC4899), const Color(0xFFDB2777)], // Pink to Rose
    [const Color(0xFF8B5CF6), const Color(0xFF6D28D9)], // Purple to Deep Purple
    [const Color(0xFF14B8A6), const Color(0xFF0D9488)], // Teal to Dark Teal
    [const Color(0xFFF43F5E), const Color(0xFFE11D48)], // Rose to Dark Rose
    [const Color(0xFF3B82F6), const Color(0xFF1D4ED8)], // Blue to Dark Blue
    [const Color(0xFF84CC16), const Color(0xFF65A30D)], // Lime to Olive
  ];

  List<Color> _getAvatarGradient(String seed) {
    if (seed.isEmpty) return _avatarGradients[0];
    final hash = seed.codeUnits.fold(0, (prev, elem) => prev + elem);
    return _avatarGradients[hash % _avatarGradients.length];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      context.read<DirectChatProvider>().init(auth.userModel);
      context.read<DirectCallProvider>().init(auth.userModel);
    });

    _presencePollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        final auth = context.read<AuthProvider>();
        if (auth.isAuthenticated) {
          DirectChatService.instance.probeAllPeersPresence(auth.userModel.uid);
        }
      }
    });
  }

  @override
  void dispose() {
    _presencePollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _openQrModal({int initialTabIndex = 0}) {
    HapticFeedback.selectionClick();
    ChatQrConnectSheet.show(context, initialTabIndex: initialTabIndex);
  }

  /// Open dedicated modal sheet for reviewing incoming & sent friend requests
  void _openRequestsModal(BuildContext context) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final screenHeight = MediaQuery.of(ctx).size.height;
        return Consumer<DirectChatProvider>(
          builder: (context, chatProvider, _) {
            final auth = context.read<AuthProvider>();
            final myUid = auth.userModel.uid;
            final rawConnections = chatProvider.connections;
            final connections = _deduplicateConnections(rawConnections, myUid);
            final incomingRequests = connections
                .where((c) => c.isIncomingRequest(myUid))
                .toList();
            final outgoingRequests = connections
                .where((c) => c.isOutgoingRequest(myUid))
                .toList();

            return Container(
              height: screenHeight * 0.85,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border(
                  top: BorderSide(color: AppColors.glassBorder, width: 1.2),
                ),
              ),
              child: Column(
                children: [
                  // Top Grabber
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.textMuted.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  // Modal Header
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF6366F1,
                            ).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(
                                0xFF6366F1,
                              ).withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Icon(
                            Icons.people_alt_rounded,
                            color: Color(0xFF818CF8),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Friend Requests",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                incomingRequests.isNotEmpty
                                    ? "${incomingRequests.length} incoming request${incomingRequests.length > 1 ? 's' : ''} pending"
                                    : "No pending incoming requests",
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.close_rounded,
                            color: AppColors.textSecondary,
                            size: 20,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  Divider(color: AppColors.glassBorder, height: 1),
                  Expanded(
                    child: FriendRequestsView(
                      incomingRequests: incomingRequests,
                      outgoingRequests: outgoingRequests,
                      myUid: myUid,
                      onAccept: (connId) async {
                        await chatProvider.acceptConnectionRequest(connId);
                      },
                      onDecline: (connId) async {
                        await chatProvider.declineConnectionRequest(connId);
                      },
                      onCancelSent: (connId) async {
                        await chatProvider.declineConnectionRequest(connId);
                      },
                      onOpenAddFriend: () {
                        Navigator.pop(ctx);
                        _openQrModal(initialTabIndex: 1);
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// Deduplicate connections by peer user ID to ensure NO DUPLICATES anywhere in UI
  List<DirectConnectionModel> _deduplicateConnections(
    List<DirectConnectionModel> connections,
    String myUid,
  ) {
    final Map<String, DirectConnectionModel> uniqueMap = {};
    for (final c in connections) {
      final peerId = c.getOtherUserId(myUid);
      if (!uniqueMap.containsKey(peerId)) {
        uniqueMap[peerId] = c;
      } else {
        final existing = uniqueMap[peerId]!;
        // Prioritize connected over pending, and latest message time
        if (c.isConnected && !existing.isConnected) {
          uniqueMap[peerId] = c;
        } else if (c.lastMessageTime.isAfter(existing.lastMessageTime)) {
          uniqueMap[peerId] = c;
        }
      }
    }
    final list = uniqueMap.values.map((c) {
      if (_selectedConnection != null &&
          (_selectedConnection!.connectionId == c.connectionId ||
              c.getOtherUserId(myUid) ==
                  _selectedConnection!.getOtherUserId(myUid))) {
        return c.copyWithResetUnread(myUid);
      }
      return c;
    }).toList();
    list.sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final auth = context.watch<AuthProvider>();
    final myUid = auth.userModel.uid;
    final chatProvider = context.watch<DirectChatProvider>();
    final rawConnections = chatProvider.connections;
    final connections = _deduplicateConnections(rawConnections, myUid);

    final myCode = chatProvider.userConnectCode.isNotEmpty
        ? chatProvider.userConnectCode
        : myUid.length >= 6
        ? myUid.substring(0, 6).toUpperCase()
        : myUid;

    // REAL USERS ONLY: Filter strictly for connected friends
    final connectedFriends = connections.where((c) => c.isConnected).toList();
    final incomingRequests = connections
        .where((c) => c.isIncomingRequest(myUid))
        .toList();

    // Counts for filter badges
    final unreadCount = connectedFriends
        .where((c) => c.getUnreadCount(myUid) > 0)
        .length;
    final onlineCount = connectedFriends
        .where((c) => c.isOtherUserOnline(myUid))
        .length;

    // Filter connected chats based on search query and selected filter
    final filteredChats = connectedFriends.where((c) {
      final name = c.getOtherUserName(myUid).toLowerCase();
      final lastMsg = c.lastMessage.toLowerCase();
      final matchesSearch =
          _searchQuery.isEmpty ||
          name.contains(_searchQuery.toLowerCase()) ||
          lastMsg.contains(_searchQuery.toLowerCase());
      if (!matchesSearch) return false;

      switch (_selectedFilter) {
        case 'Unread':
          return c.getUnreadCount(myUid) > 0;
        case 'Online':
          return c.isOtherUserOnline(myUid);
        default:
          return true;
      }
    }).toList();

    final isDesktop =
        ResponsiveUtil.isDesktop(context) ||
        MediaQuery.sizeOf(context).width >= 750;

    if (isDesktop &&
        _selectedConnection == null &&
        connectedFriends.isNotEmpty) {
      _selectedConnection = connectedFriends.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        chatProvider.openChat(
          _selectedConnection!.connectionId,
          isUser1: _selectedConnection!.user1Id == myUid,
        );
        chatProvider.markConversationAsRead(_selectedConnection!.connectionId);
      });
    }
    if (_selectedConnection != null && connectedFriends.isNotEmpty) {
      _selectedConnection = connectedFriends.firstWhere(
        (c) => c.connectionId == _selectedConnection!.connectionId,
        orElse: () => connectedFriends.first,
      );
      if (_selectedConnection!.getUnreadCount(myUid) > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          chatProvider.markConversationAsRead(
            _selectedConnection!.connectionId,
          );
        });
      }
    }

    if (isDesktop) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Row(
          children: [
            // Left Master Pane
            SizedBox(
              width: 400,
              child: Scaffold(
                backgroundColor: AppColors.background,
                appBar: _buildScreenAppBar(
                  myCode,
                  incomingCount: incomingRequests.length,
                  isDesktop: true,
                ),
                body: _buildChatsBody(
                  auth: auth,
                  myCode: myCode,
                  chatProvider: chatProvider,
                  connectedFriends: connectedFriends,
                  filteredChats: filteredChats,
                  incomingRequests: incomingRequests,
                  unreadCount: unreadCount,
                  onlineCount: onlineCount,
                  myUid: myUid,
                  isDesktop: true,
                ),
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: AppColors.glassBorder,
            ),
            // Right Detail Pane
            Expanded(
              child: _selectedConnection != null
                  ? DirectChatScreen(
                      key: ValueKey(_selectedConnection!.connectionId),
                      connection: _selectedConnection!,
                      isEmbedded: true,
                    )
                  : _buildDesktopPlaceholder(),
            ),
          ],
        ),
      );
    }

    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;

    // Phone / Mobile Layout (Clean, Systematic, No Duplicate Bottom Bar)
    return Scaffold(
      backgroundColor: isLight ? const Color(0xFFF8FAFC) : AppColors.background,
      appBar: _buildScreenAppBar(
        myCode,
        incomingCount: incomingRequests.length,
        isDesktop: false,
      ),
      body: SafeArea(
        top: false,
        child: _buildChatsBody(
          auth: auth,
          myCode: myCode,
          chatProvider: chatProvider,
          connectedFriends: connectedFriends,
          filteredChats: filteredChats,
          incomingRequests: incomingRequests,
          unreadCount: unreadCount,
          onlineCount: onlineCount,
          myUid: myUid,
          isDesktop: false,
        ),
      ),
    );
  }

  AppBar _buildScreenAppBar(
    String myCode, {
    required int incomingCount,
    required bool isDesktop,
  }) {
    final canPop = Navigator.of(context).canPop();
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;

    return AppBar(
      backgroundColor: isLight ? Colors.white : AppColors.cardBg,
      toolbarHeight: 62,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleSpacing: canPop ? 0 : 16,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
        statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
      ),
      leading: canPop
          ? Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Center(
                child: _buildActionButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: "Back",
                  isLight: isLight,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
            )
          : null,
      title: const CnevozBrandHeader(
        iconSize: 36,
        fontSize: 19,
        showBadge: true,
        showTag: true,
        tagText: "CHAT",
        showSubtitle: true,
        subtitle: "Direct Messenger",
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          color: isLight ? const Color(0xFFE2E8F0) : AppColors.glassBorder,
          height: 1.0,
        ),
      ),
      actions: [
        // 1. Add Friend / Connect Button
        _buildActionButton(
          icon: Icons.person_add_alt_1_rounded,
          tooltip: "Add Friend via PIN or QR",
          isLight: isLight,
          onTap: () => _openQrModal(initialTabIndex: 1),
        ),
        const SizedBox(width: 8),

        // 2. Notifications Bell with Requests Badge
        _buildActionButton(
          icon: Icons.notifications_none_rounded,
          tooltip: "Friend Requests",
          badgeCount: incomingCount,
          isLight: isLight,
          onTap: () => _openRequestsModal(context),
        ),
        const SizedBox(width: 8),

        // 3. 3-Dots Menu Button
        Theme(
          data: theme.copyWith(
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: PopupMenuButton<String>(
            tooltip: "More Options",
            offset: const Offset(0, 48),
            color: isLight ? Colors.white : AppColors.cardBg,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isLight
                    ? const Color(0xFFE2E8F0)
                    : AppColors.glassBorder,
                width: 1,
              ),
            ),
            onSelected: (value) {
              HapticFeedback.selectionClick();
              if (value == 'add_friend') {
                _openQrModal(initialTabIndex: 1);
              } else if (value == 'qr_connect') {
                _openQrModal(initialTabIndex: 0);
              } else if (value == 'blocked') {
                BlockedUsersScreen.show(context);
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'add_friend',
                child: Row(
                  children: [
                    Icon(
                      Icons.person_add_alt_1_rounded,
                      color: isLight
                          ? const Color(0xFF4B5563)
                          : const Color(0xFF94A3B8),
                      size: 19,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      "Add Friend via PIN/QR",
                      style: TextStyle(
                        color: isLight ? const Color(0xFF1F2937) : Colors.white,
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'qr_connect',
                child: Row(
                  children: [
                    Icon(
                      Icons.qr_code_2_rounded,
                      color: isLight
                          ? const Color(0xFF4B5563)
                          : const Color(0xFF94A3B8),
                      size: 19,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      "My QR Code & PIN",
                      style: TextStyle(
                        color: isLight ? const Color(0xFF1F2937) : Colors.white,
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(height: 1),
              const PopupMenuItem(
                value: 'blocked',
                child: Row(
                  children: [
                    Icon(
                      Icons.block_rounded,
                      color: Color(0xFFEF4444),
                      size: 19,
                    ),
                    SizedBox(width: 12),
                    Text(
                      "Blocked Contacts",
                      style: TextStyle(
                        color: Color(0xFFEF4444),
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isLight
                    ? const Color(0xFFF1F5F9)
                    : const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isLight
                      ? const Color(0xFFE2E8F0)
                      : const Color(0xFF334155),
                  width: 1,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.more_vert_rounded,
                color: isLight
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFF1F5F9),
                size: 20,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    int badgeCount = 0,
    bool isLight = true,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Ink(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isLight
                  ? const Color(0xFFF1F5F9)
                  : const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isLight
                    ? const Color(0xFFE2E8F0)
                    : const Color(0xFF334155),
                width: 1,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  color: isLight
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFF1F5F9),
                  size: 20,
                ),
                if (badgeCount > 0)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1689D5),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isLight
                              ? Colors.white
                              : const Color(0xFF1E293B),
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        badgeCount > 9 ? '9+' : '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChatsBody({
    required AuthProvider auth,
    required String myCode,
    required DirectChatProvider chatProvider,
    required List<DirectConnectionModel> connectedFriends,
    required List<DirectConnectionModel> filteredChats,
    required List<DirectConnectionModel> incomingRequests,
    required int unreadCount,
    required int onlineCount,
    required String myUid,
    required bool isDesktop,
  }) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;

    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.surface,
      onRefresh: () async {
        await chatProvider.init(auth.userModel);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          // 1. Structured Header: Requests Banner, Title with PIN pill, Filter Chips, Search Bar
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (incomingRequests.isNotEmpty)
                  _buildIncomingRequestsNoticeBanner(incomingRequests.length),

                // Top Header Row: "Chats" Title & My PIN quick-copy pill
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Text(
                            "Chats",
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                              letterSpacing: -0.5,
                            ),
                          ),
                          if (connectedFriends.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppColors.primaryLight.withValues(alpha: 0.4),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                "${connectedFriends.length}",
                                style: TextStyle(
                                  color: AppColors.primaryLight,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),

                      // Quick Connect PIN Pill with Copy Action
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Clipboard.setData(ClipboardData(text: myCode));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Row(
                                children: [
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Text("Your Connect PIN ($myCode) copied!"),
                                ],
                              ),
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 2),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isLight
                                ? const Color(0xFFF3F4F6)
                                : AppColors.cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isLight
                                  ? const Color(0xFFE5E7EB)
                                  : AppColors.glassBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.tag_rounded,
                                size: 13,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                "PIN: $myCode",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.copy_rounded,
                                size: 12,
                                color: AppColors.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Filter Chips Row
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        _buildFilterChip("All", count: connectedFriends.length, isLight: isLight),
                        const SizedBox(width: 8),
                        _buildFilterChip("Unread", count: unreadCount, isLight: isLight),
                        const SizedBox(width: 8),
                        _buildFilterChip("Online", count: onlineCount, isLight: isLight),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Search Bar Pill
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: isLight
                          ? const Color(0xFFF3F4F6)
                          : AppColors.cardBg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: _searchQuery.isNotEmpty
                            ? AppColors.primary
                            : (isLight
                                ? const Color(0xFFE5E7EB)
                                : AppColors.glassBorder),
                        width: 1.0,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_rounded,
                          color: _searchQuery.isNotEmpty
                              ? AppColors.primary
                              : AppColors.textMuted,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Theme(
                            data: Theme.of(context).copyWith(
                              inputDecorationTheme: const InputDecorationTheme(
                                filled: false,
                                fillColor: Colors.transparent,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                errorBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                focusedErrorBorder: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                            child: TextField(
                              controller: _searchController,
                              onChanged: (val) =>
                                  setState(() => _searchQuery = val),
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: InputDecoration(
                                isCollapsed: true,
                                filled: false,
                                fillColor: Colors.transparent,
                                hintText: "Search chats or messages...",
                                hintStyle: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 14,
                                  fontWeight: FontWeight.normal,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                errorBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                focusedErrorBorder: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: isLight
                                    ? const Color(0xFFE5E7EB)
                                    : AppColors.surfaceLight,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.close_rounded,
                                color: AppColors.textSecondary,
                                size: 14,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),

          // 2. Real Chats List or Empty States
          if (filteredChats.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _searchQuery.isNotEmpty
                  ? _buildNoSearchResults()
                  : _buildModernEmptyState(myCode),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.only(bottom: 24),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final conn = filteredChats[index];
                    return _buildConnectionCard(
                      conn,
                      myUid,
                      chatProvider: chatProvider,
                      isDesktop: isDesktop,
                      isSelected:
                          isDesktop &&
                          _selectedConnection?.connectionId ==
                              conn.connectionId,
                    );
                  },
                  childCount: filteredChats.length,
                  addRepaintBoundaries: true,
                  addAutomaticKeepAlives: true,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Banner when there are incoming requests
  Widget _buildIncomingRequestsNoticeBanner(int count) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primaryLight.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primaryLight.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.person_add_rounded,
              color: AppColors.primaryLight,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  count == 1
                      ? "1 Friend Request Pending"
                      : "$count Friend Requests Pending",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                Text(
                  "Tap to review and start chatting",
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              _openRequestsModal(context);
            },
            child: const Text(
              "View",
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  /// Helper to render message subtitle with smart media & typing detection
  Widget _buildLastMessageSubtitle(DirectConnectionModel conn, String myUid) {
    if (conn.isBlockedByMe(myUid)) {
      return const Row(
        children: [
          Icon(Icons.block_rounded, color: Color(0xFFEF4444), size: 12),
          SizedBox(width: 4),
          Expanded(
            child: Text(
              "You blocked this contact",
              style: TextStyle(
                color: Color(0xFFEF4444),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }
    if (conn.isBlockedByOther(myUid)) {
      return const Text(
        "Contact unavailable",
        style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12.5),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    if (conn.isOtherUserTyping(myUid)) {
      return const Row(
        children: [
          Text(
            "typing...",
            style: TextStyle(
              color: Color(0xFF10B981),
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              fontStyle: FontStyle.italic,
            ),
          ),
          SizedBox(width: 5),
          SizedBox(
            width: 10,
            height: 10,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: Color(0xFF10B981),
            ),
          ),
        ],
      );
    }

    // Direct synchronization with actual messages inside the chat
    final memoryMsgs = DirectChatService.instance.getMemoryMessages(conn.connectionId) ??
        DirectChatService.instance.getMemoryMessages(
          DirectConnectionModel.getCanonicalId(conn.user1Id, conn.user2Id),
        );

    final DirectChatMessageModel? latestMessage = (memoryMsgs != null && memoryMsgs.isNotEmpty)
        ? memoryMsgs.last
        : null;

    final bool hasNoMessages = memoryMsgs != null ? memoryMsgs.isEmpty : conn.lastMessage.trim().isEmpty;

    final String lastMsg = latestMessage != null
        ? latestMessage.text.trim()
        : (hasNoMessages ? '' : conn.lastMessage.trim());

    final String lastType = latestMessage != null
        ? latestMessage.type.name.toLowerCase()
        : (hasNoMessages ? 'text' : conn.lastMessageType.toLowerCase());

    final bool isMeSender = latestMessage != null
        ? latestMessage.senderId == myUid
        : (hasNoMessages ? false : conn.lastMessageSenderId == myUid);

    final isOnline = conn.isOtherUserOnline(myUid);

    IconData? mediaIcon;
    String displayMsg = lastMsg;

    if (lastType == 'image' ||
        lastMsg == 'Sent a photo' ||
        lastMsg.startsWith('[photo]') ||
        lastMsg.toLowerCase().endsWith('.png') ||
        lastMsg.toLowerCase().endsWith('.jpg') ||
        lastMsg.toLowerCase().endsWith('.jpeg') ||
        lastMsg.toLowerCase().endsWith('.webp')) {
      mediaIcon = Icons.photo_camera_rounded;
      displayMsg = "Photo";
    } else if (lastType == 'video' ||
        lastMsg.toLowerCase().endsWith('.mp4') ||
        lastMsg.toLowerCase().endsWith('.mkv') ||
        lastMsg.toLowerCase().endsWith('.mov')) {
      mediaIcon = Icons.videocam_rounded;
      displayMsg = "Video";
    } else if (lastType == 'audio' ||
        lastType == 'voice' ||
        lastMsg.toLowerCase().endsWith('.mp3') ||
        lastMsg.toLowerCase().endsWith('.m4a') ||
        lastMsg.toLowerCase().endsWith('.aac') ||
        lastMsg.toLowerCase().endsWith('.wav')) {
      mediaIcon = Icons.mic_rounded;
      displayMsg = "Voice message";
    } else if (lastType == 'call') {
      mediaIcon = Icons.phone_in_talk_rounded;
      displayMsg = lastMsg.isNotEmpty ? lastMsg : "Call";
    } else if (lastType == 'file') {
      mediaIcon = Icons.insert_drive_file_rounded;
      displayMsg = "Document";
    } else if (lastMsg.isEmpty) {
      if (isOnline) {
        return const Text(
          "Online • Say Hi 👋",
          style: TextStyle(
            color: Color(0xFF10B981),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }
      displayMsg = "Tap to chat";
    }

    final unread = conn.getUnreadCount(myUid);

    // Canonical WhatsApp / Telegram tick system: Faithful mirror of inner chat
    Widget? tickIcon;
    if (isMeSender && lastMsg.isNotEmpty) {
      final MessageDeliveryStatus status = latestMessage?.status ??
          (conn.getOtherUserUnreadCount(myUid) == 0
              ? MessageDeliveryStatus.read
              : (isOnline ? MessageDeliveryStatus.delivered : MessageDeliveryStatus.sent));

      final currentTheme = ChatThemeService.instance.currentTheme;
      final accentTick = currentTheme.accentColor;

      switch (status) {
        case MessageDeliveryStatus.sending:
          tickIcon = const Icon(
            Icons.access_time_rounded,
            size: 13,
            color: Color(0xFF9CA3AF),
          );
          break;
        case MessageDeliveryStatus.sent:
          tickIcon = const Icon(
            Icons.check_rounded,
            size: 14,
            color: Color(0xFF9CA3AF),
          );
          break;
        case MessageDeliveryStatus.delivered:
          tickIcon = const Icon(
            Icons.done_all_rounded,
            size: 15,
            color: Color(0xFF9CA3AF),
          );
          break;
        case MessageDeliveryStatus.read:
          tickIcon = Icon(
            Icons.done_all_rounded,
            size: 15,
            color: accentTick,
          );
          break;
        case MessageDeliveryStatus.failed:
          tickIcon = const Icon(
            Icons.error_outline_rounded,
            size: 14,
            color: Color(0xFFEF4444),
          );
          break;
      }
    }

    return Row(
      children: [
        if (tickIcon != null) ...[tickIcon, const SizedBox(width: 4)],
        if (mediaIcon != null) ...[
          Icon(
            mediaIcon,
            size: 15,
            color: unread > 0
                ? AppColors.textPrimary
                : AppColors.textSecondary,
          ),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            displayMsg,
            style: TextStyle(
              color: unread > 0
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
              fontSize: 13.5,
              fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.normal,
              height: 1.25,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label, {int count = 0, bool isLight = false}) {
    final isSelected = _selectedFilter == label;
    final selectedBg = isLight
        ? const Color(0xFFD6EBFF)
        : AppColors.primary.withValues(alpha: 0.22);
    final unselectedBg = isLight
        ? const Color(0xFFF3F4F6)
        : AppColors.cardBg;
    final selectedBorder = isLight
        ? const Color(0xFF0070F3).withValues(alpha: 0.3)
        : AppColors.primaryLight.withValues(alpha: 0.5);
    final unselectedBorder = isLight
        ? Colors.transparent
        : AppColors.glassBorder;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _selectedFilter = label);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : unselectedBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? selectedBorder : unselectedBorder,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? AppColors.primaryLight
                    : AppColors.textSecondary,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 13,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primary
                      : (isLight
                          ? const Color(0xFF9CA3AF)
                          : AppColors.surfaceLight),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: TextStyle(
                    color: isSelected || isLight ? Colors.white : AppColors.textSecondary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar(
    DirectConnectionModel conn,
    String otherName,
    String otherPhoto,
    bool isOnline,
  ) {
    final isGroup =
        conn.connectionId.contains('party') ||
        conn.connectionId.contains('group') ||
        otherName.toLowerCase().contains('watch party');

    final gradientColors = _getAvatarGradient(conn.connectionId + otherName);
    final initial = otherName.trim().isNotEmpty
        ? otherName.trim()[0].toUpperCase()
        : 'U';

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: otherPhoto.isEmpty
                ? LinearGradient(
                    colors: gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: AppColors.surfaceLight,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipOval(
            child: otherPhoto.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: otherPhoto,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          initial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    errorWidget: (context, url, error) => Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: gradientColors,
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          initial,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: isGroup
                        ? const Icon(
                            Icons.groups_rounded,
                            color: Colors.white,
                            size: 24,
                          )
                        : Text(
                            initial,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                            ),
                          ),
                  ),
          ),
        ),

        // Online status dot
        if (isOnline)
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surface, width: 2.2),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF22C55E).withValues(alpha: 0.45),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Modern Responsive Connection Card
  Widget _buildConnectionCard(
    DirectConnectionModel conn,
    String myUid, {
    required DirectChatProvider chatProvider,
    bool isDesktop = false,
    bool isSelected = false,
  }) {
    final otherName = conn.getOtherUserName(myUid);
    final otherPhoto = conn.getOtherUserPhoto(myUid);
    final otherUid = conn.getOtherUserId(myUid);
    final unread = conn.getUnreadCount(myUid);
    final isOnline = conn.isOtherUserOnline(myUid);
    final memoryMsgs = DirectChatService.instance.getMemoryMessages(conn.connectionId) ??
        DirectChatService.instance.getMemoryMessages(
          DirectConnectionModel.getCanonicalId(conn.user1Id, conn.user2Id),
        );
    final DirectChatMessageModel? latestMsg = (memoryMsgs != null && memoryMsgs.isNotEmpty)
        ? memoryMsgs.last
        : null;
    final bool hasNoMsgs = memoryMsgs != null ? memoryMsgs.isEmpty : conn.lastMessage.trim().isEmpty;
    final timeStr = hasNoMsgs
        ? ''
        : _formatMessageTime(latestMsg?.timestamp ?? conn.lastMessageTime);

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.primary.withValues(alpha: 0.15)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HapticFeedback.selectionClick();
                if (isDesktop) {
                  setState(() => _selectedConnection = conn);
                  chatProvider.markConversationAsRead(conn.connectionId);
                } else {
                  Navigator.of(context).push(
                    SmoothChatPageRoute(
                      page: DirectChatScreen(connection: conn),
                    ),
                  );
                }
              },
              onLongPress: () {
                HapticFeedback.mediumImpact();
                _showChatOptionsBottomSheet(
                  conn,
                  otherName,
                  otherPhoto,
                  otherUid,
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    // 1. Avatar with Online dot
                    _buildAvatar(conn, otherName, otherPhoto, isOnline),
                    const SizedBox(width: 14),

                    // 2. Name & Subtitle Preview
                    Expanded(
                      child: Column(
                         crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  otherName,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 16,
                                    fontWeight: unread > 0
                                        ? FontWeight.w800
                                        : FontWeight.w700,
                                    letterSpacing: -0.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (chatProvider.isChatMuted(
                                conn.connectionId,
                              )) ...[
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.notifications_off_rounded,
                                  size: 14,
                                  color: AppColors.textMuted,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          _buildLastMessageSubtitle(conn, myUid),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),

                    // 3. Trailing Column: Timestamp & Solid Blue Unread Badge
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (timeStr.isNotEmpty)
                          Text(
                            timeStr,
                            style: TextStyle(
                              color: unread > 0
                                  ? AppColors.primaryLight
                                  : AppColors.textMuted,
                              fontSize: 12,
                              fontWeight: unread > 0
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                            ),
                          ),
                        const SizedBox(height: 4),
                        if (unread > 0)
                          Container(
                            constraints: const BoxConstraints(
                              minWidth: 20,
                              minHeight: 20,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0084FF),
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF0084FF,
                                  ).withValues(alpha: 0.35),
                                  blurRadius: 5,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                unread > 99 ? "99+" : unread.toString(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          )
                        else
                          const SizedBox(height: 20),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Clean Divider
        Padding(
          padding: const EdgeInsets.only(left: 76, right: 20),
          child: Divider(
            height: 1,
            thickness: 0.6,
            color: AppColors.glassBorder.withValues(alpha: 0.35),
          ),
        ),
      ],
    );
  }

  /// Long-press bottom sheet actions for chat card
  void _showChatOptionsBottomSheet(
    DirectConnectionModel conn,
    String otherName,
    String otherPhoto,
    String otherUid,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textMuted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: AppColors.primary,
                        backgroundImage: otherPhoto.isNotEmpty
                            ? CachedNetworkImageProvider(otherPhoto)
                            : null,
                        child: otherPhoto.isEmpty
                            ? Text(
                                otherName.isNotEmpty
                                    ? otherName[0].toUpperCase()
                                    : 'U',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          otherName,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Divider(color: AppColors.glassBorder, height: 1),
                const SizedBox(height: 6),
                ListTile(
                  leading: Icon(
                    Icons.chat_bubble_outline_rounded,
                    color: AppColors.textSecondary,
                  ),
                  title: Text(
                    "Open Chat",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DirectChatScreen(connection: conn),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.call_rounded,
                    color: Color(0xFF10B981),
                  ),
                  title: Text(
                    "Voice Call",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    final callProvider = context.read<DirectCallProvider>();
                    final call = await callProvider.makeCall(
                      receiverId: otherUid,
                      receiverName: otherName,
                      receiverPhoto: otherPhoto,
                      callType: DirectCallType.audio,
                    );
                    if (call != null && mounted) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DirectCallScreen(call: call),
                        ),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.videocam_rounded,
                    color: Color(0xFF38BDF8),
                  ),
                  title: Text(
                    "Video Call",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    final callProvider = context.read<DirectCallProvider>();
                    final call = await callProvider.makeCall(
                      receiverId: otherUid,
                      receiverName: otherName,
                      receiverPhoto: otherPhoto,
                      callType: DirectCallType.video,
                    );
                    if (call != null && mounted) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DirectCallScreen(call: call),
                        ),
                      );
                    }
                  },
                ),
                Divider(color: AppColors.glassBorder, height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFEF4444),
                  ),
                  title: const Text(
                    "Delete Chat",
                    style: TextStyle(
                      color: Color(0xFFEF4444),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _showDeleteChatDialog(conn, otherName);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showDeleteChatDialog(DirectConnectionModel conn, String otherName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          "Delete Chat",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          "Are you sure you want to remove the conversation with $otherName? Messages on this device will be cleared.",
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text("Cancel", style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await context.read<DirectChatProvider>().deleteConnection(
                conn.connectionId,
              );
            },
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }

  String _formatMessageTime(DateTime dt) {
    if (dt.year < 2000) return '';
    final now = DateTime.now();
    final isToday =
        now.year == dt.year && now.month == dt.month && now.day == dt.day;
    if (isToday) {
      return DateFormat('h:mm a').format(dt);
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (yesterday.year == dt.year &&
        yesterday.month == dt.month &&
        yesterday.day == dt.day) {
      return 'Yesterday';
    }
    if (now.difference(dt).inDays < 7) {
      return DateFormat('EEE').format(dt);
    }
    return DateFormat('dd/MM/yy').format(dt);
  }

  /// Modern Structured Empty State (Systematic Onboarding for Real Users)
  Widget _buildModernEmptyState(String myCode) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      child: Column(
        children: [
          const SizedBox(height: 12),
          // Central Glowing Graphic Card
          Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                  blurRadius: 24,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.forum_rounded,
              color: Colors.white,
              size: 36,
            ),
          ),
          const SizedBox(height: 18),

          Text(
            "Connect & Chat with Friends",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 19,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Add friends using their 6-digit PIN or scan their QR code to begin real-time messaging, watch parties, and video calls.",
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 20),

          // PIN Copy Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "YOUR CONNECT PIN",
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      myCode,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 3,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: const Text(
                    "Copy",
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Clipboard.setData(ClipboardData(text: myCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("PIN $myCode copied to clipboard!"),
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Primary Actions
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0070F3),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  onPressed: () => _openQrModal(initialTabIndex: 1),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                  label: const Text(
                    "Add Friend",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0070F3),
                    side: const BorderSide(
                      color: Color(0xFF0070F3),
                      width: 1.2,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _openQrModal(initialTabIndex: 0),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                  label: const Text(
                    "My QR Code",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Features Cards
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.glassBorder),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor,
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                _buildFeatureItem(
                  icon: Icons.lock_outline_rounded,
                  iconColor: const Color(0xFF10B981),
                  title: "Direct & Safe Connections",
                  desc:
                      "Chats connect securely once friend request is accepted",
                ),
                Divider(color: AppColors.glassBorder, height: 16),
                _buildFeatureItem(
                  icon: Icons.video_call_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  title: "HD Video & Voice Calls",
                  desc: "High quality calling directly with your contacts",
                ),
                Divider(color: AppColors.glassBorder, height: 16),
                _buildFeatureItem(
                  icon: Icons.movie_outlined,
                  iconColor: const Color(0xFFF59E0B),
                  title: "Watch Videos Together",
                  desc: "Stream and synchronize playback with your friends",
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildFeatureItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String desc,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                desc,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNoSearchResults() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off_rounded, color: AppColors.textMuted, size: 44),
          const SizedBox(height: 10),
          Text(
            "No chats matching '$_searchQuery'",
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopPlaceholder() {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.glassBorder),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowColor,
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.forum_rounded,
                size: 36,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              "Select a Conversation",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "Choose a friend from the left sidebar to start messaging.\nPress Enter to send messages & Shift+Enter for a new line.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

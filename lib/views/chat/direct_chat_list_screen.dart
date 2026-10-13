import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/direct_connection_model.dart';
import '../../models/call_session_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/direct_chat_provider.dart';
import '../../providers/direct_call_provider.dart';
import '../../services/direct_chat_service.dart';
import '../../utils/responsive_util.dart';
import '../../utils/constants.dart';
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
  DirectConnectionModel? _selectedConnection;
  Timer? _presencePollTimer;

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
            final incomingRequests = connections.where((c) => c.isIncomingRequest(myUid)).toList();
            final outgoingRequests = connections.where((c) => c.isOutgoingRequest(myUid)).toList();

            return Container(
              height: screenHeight * 0.85,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.35)),
                          ),
                          child: const Icon(Icons.people_alt_rounded, color: Color(0xFF818CF8), size: 20),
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
                          icon: Icon(Icons.close_rounded, color: AppColors.textSecondary, size: 20),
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

  /// Custom 3-Lines (Chota-Bada Staggered Bars) Icon
  Widget _buildThreeLinesIcon() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 17,
            height: 2.2,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 3.5),
          Container(
            width: 11,
            height: 2.2,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 3.5),
          Container(
            width: 15,
            height: 2.2,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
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
           c.getOtherUserId(myUid) == _selectedConnection!.getOtherUserId(myUid))) {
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

    // Separate Connected Friends from Requests
    final connectedFriends = connections.where((c) => c.isConnected).toList();
    final incomingRequests = connections.where((c) => c.isIncomingRequest(myUid)).toList();

    // Filter connected chats based on search query
    final filteredChats = connectedFriends.where((c) {
      final name = c.getOtherUserName(myUid).toLowerCase();
      return _searchQuery.isEmpty || name.contains(_searchQuery.toLowerCase());
    }).toList();

    final isDesktop = ResponsiveUtil.isDesktop(context) || MediaQuery.sizeOf(context).width >= 750;

    if (isDesktop && _selectedConnection == null && connectedFriends.isNotEmpty) {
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
          chatProvider.markConversationAsRead(_selectedConnection!.connectionId);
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
                  myUid: myUid,
                  isDesktop: true,
                ),
              ),
            ),
            VerticalDivider(width: 1, thickness: 1, color: AppColors.glassBorder),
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

    // Phone / Mobile Layout
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildScreenAppBar(
        myCode,
        incomingCount: incomingRequests.length,
        isDesktop: false,
      ),
      body: SafeArea(
        child: _buildChatsBody(
          auth: auth,
          myCode: myCode,
          chatProvider: chatProvider,
          connectedFriends: connectedFriends,
          filteredChats: filteredChats,
          incomingRequests: incomingRequests,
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
    return AppBar(
      backgroundColor: AppColors.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(color: AppColors.glassBorder, height: 1),
      ),
      centerTitle: false,
      titleSpacing: 16,
      automaticallyImplyLeading: false,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Icons.forum_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Chats & Calls",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 19,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.lock_rounded, color: Color(0xFF10B981), size: 10),
                  const SizedBox(width: 2.5),
                  const Text(
                    "End-to-End Encrypted",
                    style: TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.1,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      actions: [
        // 1. Requests Option with Live Badge
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceLight,
                foregroundColor: AppColors.primaryLight,
                padding: const EdgeInsets.all(8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: AppColors.glassBorder),
                ),
              ),
              icon: const Icon(Icons.people_alt_rounded, size: 20),
              tooltip: "Friend Requests",
              onPressed: () => _openRequestsModal(context),
            ),
            if (incomingCount > 0)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.surface, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.5),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Text(
                    incomingCount > 9 ? "9+" : incomingCount.toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 8),

        // 2. Staggered 3-Lines (Chota-Bada) Menu Button
        PopupMenuButton<String>(
          icon: _buildThreeLinesIcon(),
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: AppColors.glassBorder,
            ),
          ),
          offset: const Offset(0, 48),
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
                  const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF818CF8), size: 20),
                  const SizedBox(width: 12),
                  Text(
                    "Add & Connect Friend",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'qr_connect',
              child: Row(
                children: [
                  const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFF38BDF8), size: 20),
                  const SizedBox(width: 12),
                  Text(
                    "QR Connect & Share",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const PopupMenuDivider(height: 1),
            PopupMenuItem(
              value: 'blocked',
              child: Row(
                children: [
                  const Icon(Icons.block_rounded, color: Color(0xFFEF4444), size: 20),
                  const SizedBox(width: 12),
                  Text(
                    "Blocked Contacts",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(width: 12),
      ],
    );
  }

  Widget _buildChatsBody({
    required AuthProvider auth,
    required String myCode,
    required DirectChatProvider chatProvider,
    required List<DirectConnectionModel> connectedFriends,
    required List<DirectConnectionModel> filteredChats,
    required List<DirectConnectionModel> incomingRequests,
    required String myUid,
    required bool isDesktop,
  }) {
    return RefreshIndicator(
      color: AppColors.primary,
      backgroundColor: AppColors.surface,
      onRefresh: () async {
        await chatProvider.init(auth.userModel);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics()),
        slivers: [
          // 1. Scrollable top sections: Requests Notice, Friends Story Carousel, Search Bar
          SliverToBoxAdapter(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (incomingRequests.isNotEmpty)
                  _buildIncomingRequestsNoticeBanner(incomingRequests.length),
                _buildFriendsStoryCarousel(
                  connectedFriends: connectedFriends,
                  myUid: myUid,
                  auth: auth,
                  isDesktop: isDesktop,
                ),
                _buildSearchBar(),
                const SizedBox(height: 8),
              ],
            ),
          ),

          // 2. Main Chats List or Empty States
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
                      isSelected: isDesktop &&
                          _selectedConnection?.connectionId == conn.connectionId,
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

  /// Added Friends Story Format Carousel
  Widget _buildFriendsStoryCarousel({
    required List<DirectConnectionModel> connectedFriends,
    required String myUid,
    required AuthProvider auth,
    required bool isDesktop,
  }) {
    return Container(
      height: 98,
      margin: const EdgeInsets.fromLTRB(0, 4, 0, 8),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 1 + connectedFriends.length,
        itemBuilder: (context, index) {
          if (index == 0) {
            // First item: User's Profile / Add Friend Story Capsule
            final user = auth.userModel;
            final userPhoto = user.photoUrl;
            final userName = user.displayName.isNotEmpty ? user.displayName : "You";

            return Padding(
              padding: const EdgeInsets.only(right: 14),
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _openQrModal(initialTabIndex: 1);
                },
                borderRadius: BorderRadius.circular(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.6),
                              width: 2,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 26,
                            backgroundColor: AppColors.surfaceLight,
                            backgroundImage: userPhoto.isNotEmpty
                                ? CachedNetworkImageProvider(userPhoto)
                                : null,
                            onBackgroundImageError: (_, _) {},
                            child: userPhoto.isEmpty
                                ? Text(
                                    userName[0].toUpperCase(),
                                    style: const TextStyle(
                                      color: Color(0xFF818CF8),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                              ),
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.background, width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF6366F1).withValues(alpha: 0.5),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.add, color: Colors.white, size: 13),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 64,
                      child: Text(
                        "Add Friend",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final conn = connectedFriends[index - 1];
          final name = conn.getOtherUserName(myUid);
          final photo = conn.getOtherUserPhoto(myUid);
          final isOnline = conn.isOtherUserOnline(myUid);
          final unread = conn.getUnreadCount(myUid);

          return Padding(
            padding: const EdgeInsets.only(right: 14),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                if (isDesktop) {
                  setState(() => _selectedConnection = conn);
                  context.read<DirectChatProvider>().markConversationAsRead(conn.connectionId);
                } else {
                  Navigator.of(context).push(
                    SmoothChatPageRoute(
                      page: DirectChatScreen(connection: conn),
                    ),
                  );
                }
              },
              borderRadius: BorderRadius.circular(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: isOnline
                                ? [const Color(0xFF10B981), const Color(0xFF06B6D4)]
                                : [AppColors.primary.withValues(alpha: 0.5), AppColors.glassBorder],
                          ),
                          boxShadow: isOnline
                              ? [
                                  BoxShadow(
                                    color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                        child: CircleAvatar(
                          radius: 26,
                          backgroundColor: AppColors.primary,
                          backgroundImage: photo.isNotEmpty
                              ? CachedNetworkImageProvider(photo)
                              : null,
                          onBackgroundImageError: (_, _) {},
                          child: photo.isEmpty
                              ? Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                )
                              : null,
                        ),
                      ),
                      if (isOnline)
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.background,
                                width: 2.2,
                              ),
                            ),
                          ),
                        ),
                      if (unread > 0)
                        Positioned(
                          top: -1,
                          right: -1,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.background, width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFEF4444).withValues(alpha: 0.5),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: Text(
                              unread > 9 ? "9+" : unread.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: 64,
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isOnline ? AppColors.textPrimary : AppColors.textSecondary,
                        fontSize: 11.5,
                        fontWeight: isOnline ? FontWeight.bold : FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
            child: Icon(Icons.person_add_rounded,
                color: AppColors.primaryLight, size: 18),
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
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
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
            child: const Text("View",
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  /// Search Bar
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowColor.withValues(alpha: 0.4),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (val) => setState(() => _searchQuery = val),
          style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
          decoration: InputDecoration(
            hintText: "Search chats & friends...",
            hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13),
            prefixIcon: Icon(Icons.search_rounded,
                color: AppColors.textMuted, size: 20),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(Icons.clear_rounded,
                        color: AppColors.textMuted, size: 16),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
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
      return Text(
        "Contact unavailable",
        style: TextStyle(
          color: AppColors.textMuted,
          fontSize: 12.5,
        ),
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

    final lastMsg = conn.lastMessage.trim();
    final lastType = conn.lastMessageType.toLowerCase();
    final unread = conn.getUnreadCount(myUid);
    final isOnline = conn.isOtherUserOnline(myUid);

    IconData? mediaIcon;
    String displayMsg = lastMsg;

    if (lastType == 'image' ||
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
            fontWeight: FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }
      displayMsg = "Tap to chat";
    }

    return Row(
      children: [
        if (mediaIcon != null) ...[
          Icon(
            mediaIcon,
            size: 13.5,
            color: unread > 0 ? const Color(0xFF818CF8) : AppColors.textMuted,
          ),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            displayMsg,
            style: TextStyle(
              color: unread > 0 ? AppColors.textPrimary : AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.normal,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  /// Modern Responsive Connection Card for Accepted Chats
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
    final timeStr = _formatMessageTime(conn.lastMessageTime);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected
            ? AppColors.primary.withValues(alpha: 0.16)
            : AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected
              ? AppColors.primary
              : (unread > 0
                  ? const Color(0xFF6366F1).withValues(alpha: 0.4)
                  : AppColors.glassBorder),
          width: isSelected ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor.withValues(alpha: 0.6),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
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
            _showChatOptionsBottomSheet(conn, otherName, otherPhoto, otherUid);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                // Avatar with live status dot and Hero animation
                Hero(
                  tag: 'chat_avatar_${conn.connectionId}',
                  child: Material(
                    type: MaterialType.transparency,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CircleAvatar(
                          radius: 25,
                          backgroundColor: AppColors.primary,
                          backgroundImage: otherPhoto.isNotEmpty
                              ? CachedNetworkImageProvider(otherPhoto)
                              : null,
                          onBackgroundImageError: (_, _) {},
                          child: otherPhoto.isEmpty
                              ? Text(
                                  otherName.isNotEmpty
                                      ? otherName[0].toUpperCase()
                                      : 'U',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 17,
                                  ),
                                )
                              : null,
                        ),
                        if (isOnline)
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981),
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: AppColors.cardBg, width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),

                // Name & Subtitle Preview + Right-aligned Time & Unread Badge
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Top Row: Name on Left, Time pinned on Right
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    otherName,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -0.2,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (conn.isBlockedByMe(myUid))
                                  Container(
                                    margin: const EdgeInsets.only(left: 6),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEF4444)
                                          .withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: const Color(0xFFEF4444)
                                            .withValues(alpha: 0.4),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.block_rounded,
                                            color: Color(0xFFEF4444), size: 10),
                                        SizedBox(width: 3),
                                        Text(
                                          "Blocked",
                                          style: TextStyle(
                                            color: Color(0xFFEF4444),
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (timeStr.isNotEmpty)
                            Text(
                              timeStr,
                              style: TextStyle(
                                color: unread > 0
                                    ? const Color(0xFF818CF8)
                                    : AppColors.textMuted,
                                fontSize: 11.5,
                                fontWeight: unread > 0
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),

                      // Bottom Row: Message / Typing on Left, Unread Badge on Right
                      Row(
                        children: [
                          Expanded(
                            child: _buildLastMessageSubtitle(conn, myUid),
                          ),
                          if (unread > 0)
                            Container(
                              margin: const EdgeInsets.only(left: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                                ),
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF6366F1)
                                        .withValues(alpha: 0.4),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: Text(
                                unread > 99 ? "99+" : unread.toString(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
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
                                otherName.isNotEmpty ? otherName[0].toUpperCase() : 'U',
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
                  leading: Icon(Icons.chat_bubble_outline_rounded,
                      color: AppColors.textSecondary),
                  title: Text("Open Chat",
                      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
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
                  leading: const Icon(Icons.call_rounded, color: Color(0xFF10B981)),
                  title: Text("Voice Call",
                      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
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
                  leading: const Icon(Icons.videocam_rounded, color: Color(0xFF38BDF8)),
                  title: Text("Video Call",
                      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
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
                  leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
                  title: const Text("Delete Chat",
                      style: TextStyle(
                          color: Color(0xFFEF4444), fontWeight: FontWeight.w600)),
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
          style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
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
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await context
                  .read<DirectChatProvider>()
                  .deleteConnection(conn.connectionId);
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
    final isToday = now.year == dt.year && now.month == dt.month && now.day == dt.day;
    if (isToday) {
      return DateFormat('hh:mm a').format(dt);
    } else if (now.difference(dt).inDays < 7) {
      return DateFormat('EEE').format(dt);
    } else {
      return DateFormat('dd/MM/yy').format(dt);
    }
  }

  /// Modern Structured Empty State
  Widget _buildModernEmptyState(String myCode) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      child: Column(
        children: [
          const SizedBox(height: 10),
          // Central Glowing QR Graphic Card
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                  blurRadius: 28,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(Icons.qr_code_scanner_rounded,
                color: Colors.white, size: 38),
          ),
          const SizedBox(height: 18),

          Text(
            "Connect & Chat with Friends",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Send a request by scanning their QR code or sharing your 6-digit PIN. Messaging unlocks as soon as the request is accepted.",
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 20),

          // Primary Actions
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  onPressed: () => _openQrModal(initialTabIndex: 1),
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: const Text(
                    "Scan QR Code",
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: BorderSide(
                        color: AppColors.primary.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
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
                  title: "Safe Connection Requests",
                  desc:
                      "Chat opens only when both friends accept the connection",
                ),
                Divider(color: AppColors.glassBorder, height: 16),
                _buildFeatureItem(
                  icon: Icons.video_call_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  title: "HD Audio & Video Calls",
                  desc: "Direct WebRTC calling with zero media lag",
                ),
                Divider(color: AppColors.glassBorder, height: 16),
                _buildFeatureItem(
                  icon: Icons.movie_outlined,
                  iconColor: const Color(0xFFF59E0B),
                  title: "Watch Videos Together",
                  desc: "Synced party playback with your friends",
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
                    fontWeight: FontWeight.bold),
              ),
              Text(
                desc,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5),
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
          Icon(Icons.search_off_rounded,
              color: AppColors.textMuted, size: 44),
          const SizedBox(height: 10),
          Text(
            "No chats matching '$_searchQuery'",
            style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w600),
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
              child: const Icon(Icons.forum_rounded, size: 36, color: Colors.white),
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

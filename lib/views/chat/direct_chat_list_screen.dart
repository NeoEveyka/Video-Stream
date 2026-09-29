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
import '../../utils/responsive_util.dart';
import 'direct_chat_screen.dart';
import 'sub_screens/blocked_users_screen.dart';
import 'sub_screens/direct_call_screen.dart';
import 'widgets/chat_qr_connect_sheet.dart';
import 'widgets/friend_requests_view.dart';

class DirectChatListScreen extends StatefulWidget {
  const DirectChatListScreen({super.key});

  @override
  State<DirectChatListScreen> createState() => _DirectChatListScreenState();
}

class _DirectChatListScreenState extends State<DirectChatListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _filterType = 'all'; // 'all', 'online', 'unread'
  int _mainTabIndex = 0; // 0 = Chats, 1 = Requests
  DirectConnectionModel? _selectedConnection;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = context.read<AuthProvider>();
      context.read<DirectChatProvider>().init(auth.userModel);
      context.read<DirectCallProvider>().init(auth.userModel);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openQrModal({int initialTabIndex = 0}) {
    HapticFeedback.selectionClick();
    ChatQrConnectSheet.show(context, initialTabIndex: initialTabIndex);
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
    final list = uniqueMap.values.toList();
    list.sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
    return list;
  }

  @override
  Widget build(BuildContext context) {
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
    final outgoingRequests = connections.where((c) => c.isOutgoingRequest(myUid)).toList();

    // Filter connected chats based on search and category filter
    final filteredChats = connectedFriends.where((c) {
      final name = c.getOtherUserName(myUid).toLowerCase();
      final matchesSearch = _searchQuery.isEmpty || name.contains(_searchQuery.toLowerCase());
      if (!matchesSearch) return false;

      if (_filterType == 'online') {
        return c.isOtherUserOnline(myUid);
      } else if (_filterType == 'unread') {
        return c.getUnreadCount(myUid) > 0;
      }
      return true;
    }).toList();

    final onlineCount = connectedFriends.where((c) => c.isOtherUserOnline(myUid)).length;
    final unreadCount = connectedFriends.where((c) => c.getUnreadCount(myUid) > 0).length;

    final isDesktop = ResponsiveUtil.isDesktop(context) || MediaQuery.sizeOf(context).width >= 750;

    if (isDesktop && _selectedConnection == null && connectedFriends.isNotEmpty) {
      _selectedConnection = connectedFriends.first;
    }
    if (_selectedConnection != null && connectedFriends.isNotEmpty) {
      _selectedConnection = connectedFriends.firstWhere(
        (c) => c.connectionId == _selectedConnection!.connectionId,
        orElse: () => connectedFriends.first,
      );
    }

    if (isDesktop) {
      return Scaffold(
        backgroundColor: const Color(0xFF0B0F19),
        body: Row(
          children: [
            // Left Master Pane
            SizedBox(
              width: 400,
              child: Scaffold(
                backgroundColor: const Color(0xFF0F172A),
                appBar: _buildScreenAppBar(
                  myCode,
                  incomingCount: incomingRequests.length,
                  isDesktop: true,
                ),
                body: Column(
                  children: [
                    _buildMainTabSelector(
                      chatsCount: connectedFriends.length,
                      requestsCount: incomingRequests.length,
                      unreadCount: unreadCount,
                    ),
                    Expanded(
                      child: _mainTabIndex == 0
                          ? _buildChatsBody(
                              auth: auth,
                              myCode: myCode,
                              chatProvider: chatProvider,
                              connectedFriends: connectedFriends,
                              filteredChats: filteredChats,
                              incomingRequests: incomingRequests,
                              onlineCount: onlineCount,
                              unreadCount: unreadCount,
                              myUid: myUid,
                              isDesktop: true,
                            )
                          : FriendRequestsView(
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
                              onOpenAddFriend: () => _openQrModal(initialTabIndex: 1),
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1, thickness: 1, color: Colors.white12),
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
      backgroundColor: const Color(0xFF0B0F19),
      appBar: _buildScreenAppBar(
        myCode,
        incomingCount: incomingRequests.length,
        isDesktop: false,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Sleek Segmented Switcher: [ Chats ] [ Requests ]
            _buildMainTabSelector(
              chatsCount: connectedFriends.length,
              requestsCount: incomingRequests.length,
              unreadCount: unreadCount,
            ),

            // Tab View Body
            Expanded(
              child: _mainTabIndex == 0
                  ? _buildChatsBody(
                      auth: auth,
                      myCode: myCode,
                      chatProvider: chatProvider,
                      connectedFriends: connectedFriends,
                      filteredChats: filteredChats,
                      incomingRequests: incomingRequests,
                      onlineCount: onlineCount,
                      unreadCount: unreadCount,
                      myUid: myUid,
                      isDesktop: false,
                    )
                  : FriendRequestsView(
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
                      onOpenAddFriend: () => _openQrModal(initialTabIndex: 1),
                    ),
            ),
          ],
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
      backgroundColor: const Color(0xFF0F172A),
      elevation: 0,
      centerTitle: false,
      titleSpacing: 8,
      automaticallyImplyLeading: false,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
        tooltip: "Back to Home",
        onPressed: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        },
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.forum_rounded, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Chats & Calls",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  letterSpacing: -0.3,
                ),
              ),
              Row(
                children: [
                  Icon(Icons.lock_rounded, color: Color(0xFF10B981), size: 10),
                  SizedBox(width: 3),
                  Text(
                    "End-to-End Encrypted",
                    style: TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      actions: [
        // Add Friend Button
        IconButton.filledTonal(
          style: IconButton.styleFrom(
            backgroundColor: const Color(0xFF1E293B),
            foregroundColor: const Color(0xFF818CF8),
            padding: const EdgeInsets.all(8),
          ),
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
          tooltip: "Add Friend",
          onPressed: () => _openQrModal(initialTabIndex: 1),
        ),
        const SizedBox(width: 4),
        // Consolidated QR Code Scanner Button
        Stack(
          children: [
            IconButton.filledTonal(
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFF1E293B),
                foregroundColor: const Color(0xFF818CF8),
                padding: const EdgeInsets.all(8),
              ),
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
              tooltip: "QR Connect & Share",
              onPressed: () => _openQrModal(initialTabIndex: 0),
            ),
            if (incomingCount > 0 && _mainTabIndex != 1)
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEF4444),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 4),
        // More Options Menu (Blocked Contacts, etc.)
        PopupMenuButton<String>(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.more_vert_rounded,
                color: Color(0xFF818CF8), size: 20),
          ),
          color: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Colors.white.withValues(alpha: 0.1),
            ),
          ),
          onSelected: (value) {
            if (value == 'blocked') {
              HapticFeedback.selectionClick();
              BlockedUsersScreen.show(context);
            }
          },
          itemBuilder: (ctx) => [
            const PopupMenuItem(
              value: 'blocked',
              child: Row(
                children: [
                  Icon(Icons.block_rounded, color: Color(0xFFEF4444), size: 20),
                  SizedBox(width: 12),
                  Text(
                    "Blocked Contacts",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  /// Modern Segmented Header Switcher: [ Chats ] [ Requests ]
  Widget _buildMainTabSelector({
    required int chatsCount,
    required int requestsCount,
    required int unreadCount,
  }) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 6),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          // Chats Tab
          Expanded(
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _mainTabIndex = 0);
              },
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: _mainTabIndex == 0
                      ? const Color(0xFF6366F1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _mainTabIndex == 0
                      ? [
                          BoxShadow(
                            color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.chat_bubble_rounded,
                      size: 16,
                      color: _mainTabIndex == 0 ? Colors.white : Colors.white60,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "Chats",
                      style: TextStyle(
                        color: _mainTabIndex == 0 ? Colors.white : Colors.white70,
                        fontSize: 13.5,
                        fontWeight: _mainTabIndex == 0
                            ? FontWeight.bold
                            : FontWeight.w600,
                      ),
                    ),
                    if (unreadCount > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          unreadCount.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),

          // Requests Tab
          Expanded(
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _mainTabIndex = 1);
              },
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: _mainTabIndex == 1
                      ? const Color(0xFF6366F1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _mainTabIndex == 1
                      ? [
                          BoxShadow(
                            color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.people_alt_rounded,
                      size: 16,
                      color: _mainTabIndex == 1 ? Colors.white : Colors.white60,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "Requests",
                      style: TextStyle(
                        color: _mainTabIndex == 1 ? Colors.white : Colors.white70,
                        fontSize: 13.5,
                        fontWeight: _mainTabIndex == 1
                            ? FontWeight.bold
                            : FontWeight.w600,
                      ),
                    ),
                    if (requestsCount > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6.5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  const Color(0xFFEF4444).withValues(alpha: 0.5),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: Text(
                          requestsCount.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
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
    required int onlineCount,
    required int unreadCount,
    required String myUid,
    required bool isDesktop,
  }) {
    final bgColor = isDesktop ? const Color(0xFF0F172A) : const Color(0xFF0B0F19);

    return RefreshIndicator(
      color: const Color(0xFF6366F1),
      backgroundColor: const Color(0xFF1E293B),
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
                const SizedBox(height: 4),
              ],
            ),
          ),

          // 2. Sticky Pinned Filter Chips ("All Chats", "Online", "Unread")
          if (connectedFriends.isNotEmpty)
            SliverPersistentHeader(
              pinned: true,
              delegate: _FilterChipsHeaderDelegate(
                height: 48,
                backgroundColor: bgColor,
                child: _buildFilterChips(
                  connectedFriends.length,
                  onlineCount,
                  unreadCount,
                ),
              ),
            ),

          // 3. Main Chats List or Empty States
          if (filteredChats.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _searchQuery.isNotEmpty
                  ? _buildNoSearchResults()
                  : _buildModernEmptyState(myCode),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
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
      height: 94,
      margin: const EdgeInsets.fromLTRB(0, 4, 0, 6),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: 1 + connectedFriends.length,
        itemBuilder: (context, index) {
          if (index == 0) {
            // First item: User's Profile Story / Add Friend Story Capsule
            final user = auth.userModel;
            final userPhoto = user.photoUrl;
            final userName = user.displayName.isNotEmpty ? user.displayName : "You";

            return Padding(
              padding: const EdgeInsets.only(right: 12),
              child: InkWell(
                onTap: () => _openQrModal(initialTabIndex: 1),
                borderRadius: BorderRadius.circular(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.6),
                              width: 1.8,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 25,
                            backgroundColor: const Color(0xFF1E293B),
                            backgroundImage: userPhoto.isNotEmpty
                                ? CachedNetworkImageProvider(userPhoto)
                                : null,
                            child: userPhoto.isEmpty
                                ? Text(
                                    userName[0].toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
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
                            width: 19,
                            height: 19,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                              ),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFF0F172A), width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                            child: const Icon(Icons.add, color: Colors.white, size: 13),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    const SizedBox(
                      width: 62,
                      child: Text(
                        "Add Friend",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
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
            padding: const EdgeInsets.only(right: 12),
            child: InkWell(
              onTap: () {
                if (isDesktop) {
                  setState(() => _selectedConnection = conn);
                } else {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => DirectChatScreen(connection: conn),
                    ),
                  );
                }
              },
              borderRadius: BorderRadius.circular(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: isOnline
                                ? [const Color(0xFF10B981), const Color(0xFF06B6D4)]
                                : [const Color(0xFF6366F1), const Color(0xFF334155)],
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
                          radius: 25,
                          backgroundColor: const Color(0xFF1E293B),
                          backgroundImage: photo.isNotEmpty
                              ? CachedNetworkImageProvider(photo)
                              : null,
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
                                color: const Color(0xFF0F172A),
                                width: 2.2,
                              ),
                            ),
                          ),
                        ),
                      if (unread > 0)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              unread.toString(),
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
                  const SizedBox(height: 5),
                  SizedBox(
                    width: 62,
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isOnline ? Colors.white : Colors.white70,
                        fontSize: 11,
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
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF312E81).withValues(alpha: 0.8),
            const Color(0xFF1E293B),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.25),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_add_rounded,
                color: Color(0xFF818CF8), size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  count == 1
                      ? "1 Friend Request Pending"
                      : "$count Friend Requests Pending",
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const Text(
                  "Tap to review and start chatting",
                  style: TextStyle(color: Colors.white60, fontSize: 11),
                ),
              ],
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _mainTabIndex = 1);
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (val) => setState(() => _searchQuery = val),
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            hintText: "Search chats...",
            hintStyle: const TextStyle(color: Colors.white38, fontSize: 12.5),
            prefixIcon: const Icon(Icons.search_rounded,
                color: Colors.white54, size: 18),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded,
                        color: Colors.white54, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
      ),
    );
  }

  /// Category Filter Chips (All, Online, Unread)
  Widget _buildFilterChips(int totalCount, int onlineCount, int unreadCount) {
    return Container(
      height: 36,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        children: [
          _buildChip(
            label: "All Chats ($totalCount)",
            isSelected: _filterType == 'all',
            onTap: () => setState(() => _filterType = 'all'),
          ),
          const SizedBox(width: 8),
          _buildChip(
            label: "Online ($onlineCount)",
            isSelected: _filterType == 'online',
            icon: Icons.circle,
            iconColor: const Color(0xFF10B981),
            onTap: () => setState(() => _filterType = 'online'),
          ),
          const SizedBox(width: 8),
          _buildChip(
            label: "Unread ($unreadCount)",
            isSelected: _filterType == 'unread',
            icon: Icons.mark_chat_unread_rounded,
            iconColor: unreadCount > 0 ? const Color(0xFF818CF8) : null,
            onTap: () => setState(() => _filterType = 'unread'),
          ),
        ],
      ),
    );
  }

  Widget _buildChip({
    required String label,
    required bool isSelected,
    IconData? icon,
    Color? iconColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF6366F1) : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF818CF8)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: icon == Icons.circle ? 6 : 13,
                color: isSelected ? Colors.white : (iconColor ?? Colors.white60),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.white70,
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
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
    final isTyping = conn.isOtherUserTyping(myUid);
    final timeStr = _formatMessageTime(conn.lastMessageTime);

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      decoration: BoxDecoration(
        color: isSelected
            ? const Color(0xFF6366F1).withValues(alpha: 0.2)
            : const Color(0xFF1E293B).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected
              ? const Color(0xFF818CF8)
              : (unread > 0
                  ? const Color(0xFF6366F1).withValues(alpha: 0.4)
                  : Colors.white.withValues(alpha: 0.06)),
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            if (isDesktop) {
              setState(() => _selectedConnection = conn);
            } else {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DirectChatScreen(connection: conn),
                ),
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                // Avatar with live status dot
                Stack(
                  children: [
                    CircleAvatar(
                      radius: 23,
                      backgroundColor: const Color(0xFF6366F1),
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
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: const Color(0xFF1E293B), width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),

                // Name & Subtitle Preview
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Name & Time
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              otherName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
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
                          const Spacer(),
                          if (timeStr.isNotEmpty)
                            Text(
                              timeStr,
                              style: TextStyle(
                                color: unread > 0
                                    ? const Color(0xFF818CF8)
                                    : Colors.white38,
                                fontSize: 11,
                                fontWeight: unread > 0
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),

                      // Message Preview / Typing status
                      Row(
                        children: [
                          Expanded(
                            child: conn.isBlockedByMe(myUid)
                                ? const Text(
                                    "You blocked this contact",
                                    style: TextStyle(
                                      color: Color(0xFFEF4444),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : conn.isBlockedByOther(myUid)
                                    ? const Text(
                                        "Contact unavailable",
                                        style: TextStyle(
                                          color: Colors.white38,
                                          fontSize: 12,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      )
                                    : isTyping
                                        ? const Row(
                                            children: [
                                              Text(
                                                "typing",
                                                style: TextStyle(
                                                  color: Color(0xFF10B981),
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  fontStyle: FontStyle.italic,
                                                ),
                                              ),
                                              SizedBox(width: 4),
                                              SizedBox(
                                                width: 10,
                                                height: 10,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 1.5,
                                                  color: Color(0xFF10B981),
                                                ),
                                              ),
                                            ],
                                          )
                                        : isOnline && conn.lastMessage.isEmpty
                                            ? const Text(
                                                "Online • Say Hi 👋",
                                                style: TextStyle(
                                                  color: Color(0xFF10B981),
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              )
                                            : Text(
                                                conn.lastMessage.isNotEmpty
                                                    ? conn.lastMessage
                                                    : "Tap to chat",
                                                style: TextStyle(
                                                  color: unread > 0
                                                      ? Colors.white
                                                      : Colors.white60,
                                                  fontSize: 12,
                                                  fontWeight: unread > 0
                                                      ? FontWeight.w600
                                                      : FontWeight.normal,
                                                ),
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                              ),
                          ),

                          // Unread Badge
                          if (unread > 0)
                            Container(
                              margin: const EdgeInsets.only(left: 6),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6366F1),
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
                                unread.toString(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Quick Call Actions Menu & Delete Chat
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded,
                      color: Colors.white38, size: 18),
                  color: const Color(0xFF1E293B),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  onSelected: (val) {
                    if (val == 'chat') {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DirectChatScreen(connection: conn),
                        ),
                      );
                    } else if (val == 'call' || val == 'video') {
                      final isVideo = val == 'video';
                      final callProvider = context.read<DirectCallProvider>();
                      () async {
                        final call = await callProvider.makeCall(
                          receiverId: otherUid,
                          receiverName: otherName,
                          receiverPhoto: otherPhoto,
                          callType: isVideo
                              ? DirectCallType.video
                              : DirectCallType.audio,
                        );
                        if (call != null && mounted) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => DirectCallScreen(call: call),
                            ),
                          );
                        }
                      }();
                    } else if (val == 'delete') {
                      _showDeleteChatDialog(conn, otherName);
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'chat',
                      child: Row(
                        children: [
                          Icon(Icons.chat_bubble_outline_rounded,
                              color: Colors.white70, size: 18),
                          SizedBox(width: 8),
                          Text("Open Chat",
                              style:
                                  TextStyle(color: Colors.white, fontSize: 13)),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'call',
                      child: Row(
                        children: [
                          Icon(Icons.call_rounded,
                              color: Color(0xFF10B981), size: 18),
                          SizedBox(width: 8),
                          Text("Voice Call",
                              style:
                                  TextStyle(color: Colors.white, fontSize: 13)),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'video',
                      child: Row(
                        children: [
                          Icon(Icons.videocam_rounded,
                              color: Color(0xFF38BDF8), size: 18),
                          SizedBox(width: 8),
                          Text("Video Call",
                              style:
                                  TextStyle(color: Colors.white, fontSize: 13)),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(height: 1),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded,
                              color: Color(0xFFEF4444), size: 18),
                          SizedBox(width: 8),
                          Text("Delete Chat",
                              style: TextStyle(
                                  color: Color(0xFFEF4444), fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDeleteChatDialog(DirectConnectionModel conn, String otherName) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          "Delete Chat",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Text(
          "Are you sure you want to remove the conversation with $otherName? Messages on this device will be cleared.",
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("Cancel", style: TextStyle(color: Colors.white60)),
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

          const Text(
            "Connect & Chat with Friends",
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            "Send a request by scanning their QR code or sharing your 6-digit PIN. Messaging unlocks as soon as the request is accepted.",
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white60,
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
                    backgroundColor: const Color(0xFF6366F1),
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
                    foregroundColor: Colors.white,
                    side: BorderSide(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.5)),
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
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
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
                const Divider(color: Colors.white10, height: 16),
                _buildFeatureItem(
                  icon: Icons.video_call_rounded,
                  iconColor: const Color(0xFF38BDF8),
                  title: "HD Audio & Video Calls",
                  desc: "Direct WebRTC calling with zero media lag",
                ),
                const Divider(color: Colors.white10, height: 16),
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
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold),
              ),
              Text(
                desc,
                style: const TextStyle(color: Colors.white54, fontSize: 10.5),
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
          const Icon(Icons.search_off_rounded,
              color: Colors.white38, size: 44),
          const SizedBox(height: 10),
          Text(
            "No chats matching '$_searchQuery'",
            style: const TextStyle(
                color: Colors.white70,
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
          color: const Color(0xFF1E293B).withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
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
            const Text(
              "Select a Conversation",
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              "Choose a friend from the left sidebar to start messaging.\nPress Enter to send messages & Shift+Enter for a new line.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white54,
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

class _FilterChipsHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double height;
  final Color backgroundColor;

  _FilterChipsHeaderDelegate({
    required this.child,
    this.height = 48.0,
    required this.backgroundColor,
  });

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: backgroundColor,
        border: overlapsContent
            ? Border(
                bottom: BorderSide(
                  color: Colors.white.withValues(alpha: 0.08),
                  width: 1.0,
                ),
              )
            : null,
      ),
      alignment: Alignment.centerLeft,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _FilterChipsHeaderDelegate oldDelegate) {
    return oldDelegate.child != child ||
        oldDelegate.height != height ||
        oldDelegate.backgroundColor != backgroundColor;
  }
}

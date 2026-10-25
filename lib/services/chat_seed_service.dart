import '../models/direct_chat_message_model.dart';
import '../models/direct_connection_model.dart';

/// Pre-populated seed contacts & conversations matching CNEVOZ screenshots exactly
class ChatSeedService {
  static final ChatSeedService instance = ChatSeedService._internal();
  ChatSeedService._internal();

  // In-memory messages per connection ID
  final Map<String, List<DirectChatMessageModel>> _connectionMessages = {};
  final Map<String, DirectConnectionModel> _seededConnections = {};
  bool _initialized = false;

  // Custom avatars matching the screenshot portraits
  static const String elykaPhoto =
      'https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=400&q=80';
  static const String arjunPhoto =
      'https://images.unsplash.com/photo-1539571696357-5a69c17a67c6?auto=format&fit=crop&w=400&q=80';
  static const String meeraPhoto =
      'https://images.unsplash.com/photo-1517841905240-472988babdf9?auto=format&fit=crop&w=400&q=80';
  static const String karanPhoto =
      'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=400&q=80';
  static const String snehaPhoto =
      'https://images.unsplash.com/photo-1524504388940-b1c1722653e1?auto=format&fit=crop&w=400&q=80';
  static const String rohanPhoto =
      'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?auto=format&fit=crop&w=400&q=80';
  static const String dramaPoster =
      'https://images.unsplash.com/photo-1518199266791-5375a83190b7?auto=format&fit=crop&w=800&q=80';

  void init(String myUid) {
    if (_initialized && _seededConnections.isNotEmpty) return;
    _initialized = true;

    final now = DateTime.now();
    final today1120 = DateTime(now.year, now.month, now.day, 11, 20);
    final today1045 = DateTime(now.year, now.month, now.day, 10, 45);
    final today0932 = DateTime(now.year, now.month, now.day, 9, 32);
    final yesterday = now.subtract(const Duration(days: 1));
    final monday = now.subtract(const Duration(days: 2));
    final sunday = now.subtract(const Duration(days: 3));

    // 1. Elyka
    _seededConnections['seed_elyka'] = DirectConnectionModel(
      connectionId: 'seed_elyka',
      user1Id: myUid,
      user1Name: 'You',
      user2Id: 'user_elyka',
      user2Name: 'Elyka',
      user2Photo: elykaPhoto,
      status: 'connected',
      lastMessage: 'Hey! Have you watched\nA Love So Beautiful? 💙',
      lastMessageSenderId: 'user_elyka',
      lastMessageTime: today1120,
      unreadCountUser1: 2,
      user2Online: true,
      user2Typing: true,
      createdAt: now.subtract(const Duration(days: 10)),
    );

    // 2. Arjun
    _seededConnections['seed_arjun'] = DirectConnectionModel(
      connectionId: 'seed_arjun',
      user1Id: myUid,
      user1Name: 'You',
      user2Id: 'user_arjun',
      user2Name: 'Arjun',
      user2Photo: arjunPhoto,
      status: 'connected',
      lastMessage: "Let's watch together later?",
      lastMessageSenderId: 'user_arjun',
      lastMessageTime: today1045,
      unreadCountUser1: 1,
      user2Online: true,
      createdAt: now.subtract(const Duration(days: 12)),
    );

    // 3. Watch Party 🎬
    _seededConnections['seed_watch_party'] = DirectConnectionModel(
      connectionId: 'seed_watch_party',
      user1Id: myUid,
      user1Name: 'You',
      user2Id: 'group_watch_party',
      user2Name: 'Watch Party 🎬',
      user2Photo: elykaPhoto, // Group uses custom 3-avatar cluster
      status: 'connected',
      lastMessage: 'Riya: Episode 3 was amazing! 😍',
      lastMessageSenderId: 'user_riya',
      lastMessageTime: today0932,
      unreadCountUser1: 12,
      user2Online: true,
      createdAt: now.subtract(const Duration(days: 14)),
    );

    // 4. Meera
    _seededConnections['seed_meera'] = DirectConnectionModel(
      connectionId: 'seed_meera',
      user1Id: myUid,
      user1Name: 'You',
      user2Id: 'user_meera',
      user2Name: 'Meera',
      user2Photo: meeraPhoto,
      status: 'connected',
      lastMessage: 'Which episode are you on?',
      lastMessageSenderId: 'user_meera',
      lastMessageTime: yesterday,
      unreadCountUser1: 0,
      createdAt: now.subtract(const Duration(days: 15)),
    );

    // 5. Karan
    _seededConnections['seed_karan'] = DirectConnectionModel(
      connectionId: 'seed_karan',
      user1Id: myUid,
      user1Name: 'You',
      user2Id: 'user_karan',
      user2Name: 'Karan',
      user2Photo: karanPhoto,
      status: 'connected',
      lastMessage: '📷 Sent a photo',
      lastMessageType: 'image',
      lastMessageSenderId: 'user_karan',
      lastMessageTime: yesterday,
      unreadCountUser1: 0,
      createdAt: now.subtract(const Duration(days: 20)),
    );

    // 6. Sneha
    _seededConnections['seed_sneha'] = DirectConnectionModel(
      connectionId: 'seed_sneha',
      user1Id: myUid,
      user1Name: 'You',
      user2Id: 'user_sneha',
      user2Name: 'Sneha',
      user2Photo: snehaPhoto,
      status: 'connected',
      lastMessage: "Yes! Let's do a watch party 💙",
      lastMessageSenderId: 'user_sneha',
      lastMessageTime: monday,
      unreadCountUser1: 0,
      createdAt: now.subtract(const Duration(days: 22)),
    );

    // 7. CNEVOZ Official
    _seededConnections['seed_cnevoz_official'] = DirectConnectionModel(
      connectionId: 'seed_cnevoz_official',
      user1Id: myUid,
      user1Name: 'You',
      user2Id: 'official_cnevoz',
      user2Name: 'CNEVOZ Official',
      user2Photo: 'assets/images/app_logo.png',
      status: 'connected',
      lastMessage: 'New series added: Ratasan 🔥',
      lastMessageSenderId: 'official_cnevoz',
      lastMessageTime: monday,
      unreadCountUser1: 0,
      createdAt: now.subtract(const Duration(days: 30)),
    );

    // 8. Rohan
    _seededConnections['seed_rohan'] = DirectConnectionModel(
      connectionId: 'seed_rohan',
      user1Id: myUid,
      user1Name: 'You',
      user2Id: 'user_rohan',
      user2Name: 'Rohan',
      user2Photo: rohanPhoto,
      status: 'connected',
      lastMessage: 'Okayy 👍',
      lastMessageSenderId: 'user_rohan',
      lastMessageTime: sunday,
      unreadCountUser1: 0,
      createdAt: now.subtract(const Duration(days: 35)),
    );

    // Initialize Elyka's exact conversation from Screenshot 2
    _connectionMessages['seed_elyka'] = [
      DirectChatMessageModel(
        id: 'msg_elyka_1',
        chatId: 'seed_elyka',
        senderId: 'user_elyka',
        senderName: 'Elyka',
        senderPhoto: elykaPhoto,
        receiverId: myUid,
        text: 'Hey! Have you watched\nA Love So Beautiful? 💙',
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 20),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_2',
        chatId: 'seed_elyka',
        senderId: myUid,
        senderName: 'You',
        receiverId: 'user_elyka',
        text: "Yes! It's so good 😭",
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 22),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_3',
        chatId: 'seed_elyka',
        senderId: 'user_elyka',
        senderName: 'Elyka',
        senderPhoto: elykaPhoto,
        receiverId: myUid,
        text: 'Which episode are you on?',
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 23),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_4',
        chatId: 'seed_elyka',
        senderId: myUid,
        senderName: 'You',
        receiverId: 'user_elyka',
        text: 'Episode 3 🍿\nThe scenes are so cute 🥺',
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 24),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_5',
        chatId: 'seed_elyka',
        senderId: 'user_elyka',
        senderName: 'Elyka',
        senderPhoto: elykaPhoto,
        receiverId: myUid,
        text: 'Same! Want to watch together later? 🎬',
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 26),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_6',
        chatId: 'seed_elyka',
        senderId: myUid,
        senderName: 'You',
        receiverId: 'user_elyka',
        text: "Yes! Let's do a watch party 💙",
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 26),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_7',
        chatId: 'seed_elyka',
        senderId: 'user_elyka',
        senderName: 'Elyka',
        senderPhoto: elykaPhoto,
        receiverId: myUid,
        text: "I'll make a room on CNEVOZ\nand invite you 😃",
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 28),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_8',
        chatId: 'seed_elyka',
        senderId: 'user_elyka',
        senderName: 'Elyka',
        senderPhoto: elykaPhoto,
        receiverId: myUid,
        text: '🎬 A Love So Beautiful',
        type: DirectMessageType.linkShare,
        extraData: {
          'shareType': 'video',
          'title': 'A Love So Beautiful',
          'subtitle': 'S1 E3 • 45 min left',
          'quality': 'HD',
          'duration': '45 min',
          'thumbnailUrl': dramaPoster,
          'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
        },
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 28),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_9',
        chatId: 'seed_elyka',
        senderId: myUid,
        senderName: 'You',
        receiverId: 'user_elyka',
        text: 'Okayy! See you there ❤️',
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 29),
      ),
      DirectChatMessageModel(
        id: 'msg_elyka_10',
        chatId: 'seed_elyka',
        senderId: 'user_elyka',
        senderName: 'Elyka',
        senderPhoto: elykaPhoto,
        receiverId: myUid,
        text: 'Sure! 😊',
        status: MessageDeliveryStatus.read,
        timestamp: DateTime(now.year, now.month, now.day, 11, 30),
      ),
    ];
  }

  List<DirectConnectionModel> getSeedConnections(String myUid) {
    init(myUid);
    return _seededConnections.values.toList();
  }

  List<DirectChatMessageModel> getMessagesForConnection(String connectionId, String myUid) {
    init(myUid);
    if (_connectionMessages.containsKey(connectionId)) {
      return List<DirectChatMessageModel>.from(_connectionMessages[connectionId]!);
    }
    return [];
  }

  void addMessage(String connectionId, DirectChatMessageModel msg) {
    _connectionMessages.putIfAbsent(connectionId, () => []);
    _connectionMessages[connectionId]!.add(msg);

    // Update connection last message
    if (_seededConnections.containsKey(connectionId)) {
      final old = _seededConnections[connectionId]!;
      _seededConnections[connectionId] = DirectConnectionModel(
        connectionId: old.connectionId,
        user1Id: old.user1Id,
        user1Name: old.user1Name,
        user1Photo: old.user1Photo,
        user2Id: old.user2Id,
        user2Name: old.user2Name,
        user2Photo: old.user2Photo,
        status: old.status,
        lastMessage: msg.text,
        lastMessageType: msg.type.name,
        lastMessageSenderId: msg.senderId,
        lastMessageTime: msg.timestamp,
        unreadCountUser1: 0,
        unreadCountUser2: old.unreadCountUser2,
        createdAt: old.createdAt,
        user1Typing: old.user1Typing,
        user2Typing: false,
        user1Online: old.user1Online,
        user2Online: old.user2Online,
      );
    }
  }

  void sendMessage({
    required String connectionId,
    required String senderId,
    required String senderName,
    required String receiverId,
    required String text,
  }) {
    final msg = DirectChatMessageModel(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      chatId: connectionId,
      senderId: senderId,
      senderName: senderName,
      receiverId: receiverId,
      text: text,
      timestamp: DateTime.now(),
      status: MessageDeliveryStatus.delivered,
    );
    addMessage(connectionId, msg);
  }

  void markAsRead(String connectionId) {
    if (_seededConnections.containsKey(connectionId)) {
      final old = _seededConnections[connectionId]!;
      _seededConnections[connectionId] = DirectConnectionModel(
        connectionId: old.connectionId,
        user1Id: old.user1Id,
        user1Name: old.user1Name,
        user1Photo: old.user1Photo,
        user2Id: old.user2Id,
        user2Name: old.user2Name,
        user2Photo: old.user2Photo,
        status: old.status,
        lastMessage: old.lastMessage,
        lastMessageType: old.lastMessageType,
        lastMessageSenderId: old.lastMessageSenderId,
        lastMessageTime: old.lastMessageTime,
        unreadCountUser1: 0,
        unreadCountUser2: old.unreadCountUser2,
        createdAt: old.createdAt,
        user1Typing: old.user1Typing,
        user2Typing: old.user2Typing,
        user1Online: old.user1Online,
        user2Online: old.user2Online,
      );
    }
  }
}

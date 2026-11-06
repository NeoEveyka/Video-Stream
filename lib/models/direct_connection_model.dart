import '../services/chat_privacy_service.dart';

class DirectConnectionModel {
  final String connectionId; // Format: min(uidA, uidB)_max(uidA, uidB)
  final String user1Id;
  final String user1Name;
  final String user1Photo;
  final String user2Id;
  final String user2Name;
  final String user2Photo;
  final String status; // 'connected', 'pending', 'rejected', 'blocked'
  final String requestedBy; // UID of user who sent the friend/connection request
  final String blockedBy; // UID of user who performed the block (empty if not blocked)
  final String lastMessage;
  final String lastMessageType;
  final String lastMessageSenderId;
  final DateTime lastMessageTime;
  final int unreadCountUser1;
  final int unreadCountUser2;
  final DateTime createdAt;

  // Real-time Status indicators
  final bool user1Typing;
  final bool user2Typing;
  final bool user1Online;
  final bool user2Online;
  final DateTime? user1LastSeen;
  final DateTime? user2LastSeen;

  // Disappearing Messages: 0 = Off, 24 = 24 Hours, 168 = 7 Days
  final int disappearingTimerHours;

  DirectConnectionModel({
    required this.connectionId,
    required this.user1Id,
    required this.user1Name,
    this.user1Photo = '',
    required this.user2Id,
    required this.user2Name,
    this.user2Photo = '',
    this.status = 'connected',
    this.requestedBy = '',
    this.blockedBy = '',
    this.lastMessage = '',
    this.lastMessageType = 'text',
    this.lastMessageSenderId = '',
    required this.lastMessageTime,
    this.unreadCountUser1 = 0,
    this.unreadCountUser2 = 0,
    required this.createdAt,
    this.user1Typing = false,
    this.user2Typing = false,
    this.user1Online = false,
    this.user2Online = false,
    this.user1LastSeen,
    this.user2LastSeen,
    this.disappearingTimerHours = 0,
  });

  /// Helper getters for request status
  static String getCanonicalId(String uid1, String uid2) {
    if (uid1.compareTo(uid2) < 0) {
      return "${uid1}_$uid2";
    }
    return "${uid2}_$uid1";
  }

  /// Parse the two user IDs from a connectionId string even when user IDs contain underscores (e.g. usr_xxx_usr_yyy, guest_android_123_guest_android_456)
  static (String, String)? parseUserIds(String id) {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return null;

    // Pattern 1: regex for usr_xxx_usr_yyy or guest_xxx_guest_yyy or combination with nested underscores
    final match = RegExp(r'^((?:usr|guest)_[a-zA-Z0-9_]+)_((?:usr|guest)_[a-zA-Z0-9_]+)$').firstMatch(trimmed);
    if (match != null) {
      return (match.group(1)!, match.group(2)!);
    }

    // Pattern 2: split by boundary between second user identifier (_usr_ or _guest_)
    final secondMarker = RegExp(r'_(?=(?:usr|guest)_)');
    final secondMatch = secondMarker.firstMatch(trimmed);
    if (secondMatch != null && secondMatch.start > 0) {
      final p1 = trimmed.substring(0, secondMatch.start);
      final p2 = trimmed.substring(secondMatch.start + 1);
      if (p1.isNotEmpty && p2.isNotEmpty) {
        return (p1, p2);
      }
    }

    // Pattern 3: split by underscore with 4 parts e.g. ["usr", "abc", "usr", "def"]
    final parts = trimmed.split('_');
    if (parts.length == 4 && (parts[0] == 'usr' || parts[0] == 'guest') && (parts[2] == 'usr' || parts[2] == 'guest')) {
      return ("${parts[0]}_${parts[1]}", "${parts[2]}_${parts[3]}");
    }

    // Pattern 4: general 2 parts
    if (parts.length == 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return (parts[0], parts[1]);
    }

    return null;
  }

  /// Canonicalize any connection/chat ID string into min(A, B)_max(A, B)
  static String canonicalize(String rawId, [String? fallbackUid1, String? fallbackUid2]) {
    if (fallbackUid1 != null && fallbackUid2 != null &&
        fallbackUid1.isNotEmpty && fallbackUid2.isNotEmpty &&
        fallbackUid1 != fallbackUid2) {
      return getCanonicalId(fallbackUid1, fallbackUid2);
    }
    final pair = parseUserIds(rawId);
    if (pair != null) {
      return getCanonicalId(pair.$1, pair.$2);
    }
    return rawId.trim();
  }

  /// Robustly extract peer user ID from connectionId (min(A, B)_max(A, B))
  /// Immune to any underscores in the user IDs themselves (e.g. guest_android_123, usr_3qs47...)
  static String extractPeerId(String connectionId, String myUid) {
    if (connectionId.isEmpty || myUid.isEmpty) return '';
    if (connectionId.startsWith('${myUid}_')) {
      final rem = connectionId.substring(myUid.length + 1);
      if (rem.isNotEmpty && rem != myUid) return rem;
    }
    if (connectionId.endsWith('_$myUid')) {
      final rem = connectionId.substring(0, connectionId.length - myUid.length - 1);
      if (rem.isNotEmpty && rem != myUid) return rem;
    }
    final pair = parseUserIds(connectionId);
    if (pair != null) {
      if (pair.$1 == myUid && pair.$2 != myUid) return pair.$2;
      if (pair.$2 == myUid && pair.$1 != myUid) return pair.$1;
    }
    return '';
  }

  bool get isPending => status == 'pending';
  bool get isConnected => status == 'connected' || status == 'accepted';
  bool get isRejected => status == 'rejected';
  bool get isBlocked => status == 'blocked';

  bool isBlockedByMe(String myId) => isBlocked && blockedBy == myId;
  bool isBlockedByOther(String myId) => isBlocked && blockedBy.isNotEmpty && blockedBy != myId;

  bool isIncomingRequest(String myId) => isPending && (requestedBy.isEmpty || requestedBy != myId);
  bool isOutgoingRequest(String myId) => isPending && requestedBy == myId;

  /// Helper to get the other user's info for a given current user ID
  String getOtherUserId(String myId) {
    if (myId.isNotEmpty) {
      if (myId == user1Id) return user2Id;
      if (myId == user2Id) return user1Id;
      final peer = extractPeerId(connectionId, myId);
      if (peer.isNotEmpty) return peer;
    }
    return user2Id.isNotEmpty ? user2Id : user1Id;
  }

  String getOtherUserName(String myId) {
    if (myId.isNotEmpty) {
      if (myId == user1Id) return user2Name.isNotEmpty ? user2Name : 'Friend';
      if (myId == user2Id) return user1Name.isNotEmpty ? user1Name : 'Friend';
    }
    final otherId = getOtherUserId(myId);
    if (otherId.isNotEmpty) {
      if (otherId == user1Id && otherId != myId) return user1Name.isNotEmpty ? user1Name : 'Friend';
      if (otherId == user2Id && otherId != myId) return user2Name.isNotEmpty ? user2Name : 'Friend';
    }
    return user2Name.isNotEmpty ? user2Name : (user1Name.isNotEmpty ? user1Name : 'Friend');
  }

  String getOtherUserPhoto(String myId) {
    if (myId.isNotEmpty) {
      if (myId == user1Id) return user2Photo;
      if (myId == user2Id) return user1Photo;
    }
    final otherId = getOtherUserId(myId);
    if (otherId.isNotEmpty) {
      if (otherId == user1Id && otherId != myId) return user1Photo;
      if (otherId == user2Id && otherId != myId) return user2Photo;
    }
    return '';
  }

  int getUnreadCount(String myId) {
    if (myId.isEmpty) return 0;
    if (myId == user1Id) return unreadCountUser1;
    if (myId == user2Id) return unreadCountUser2;
    return 0;
  }

  int getOtherUserUnreadCount(String myId) {
    if (myId.isEmpty) return 0;
    if (myId == user1Id) return unreadCountUser2;
    if (myId == user2Id) return unreadCountUser1;
    return 0;
  }

  bool isOtherUserTyping(String myId) {
    if (myId == user1Id) return user2Typing;
    if (myId == user2Id) return user1Typing;
    return false;
  }

  bool isOtherUserOnline(String myId) {
    // 🛡️ Reciprocal Privacy (WhatsApp policy): If the current user has turned off their own
    // Live Online Status, they are not allowed to see any other user's online status either.
    if (ChatPrivacyService.instance.hideOnlineStatus) {
      return false;
    }
    if (myId == user1Id) return user2Online;
    if (myId == user2Id) return user1Online;
    return false;
  }

  DateTime? getOtherUserLastSeen(String myId) {
    // 🛡️ Reciprocal Privacy (WhatsApp policy): If the current user has turned off their own
    // Last Seen, they are not allowed to see any other user's last seen timestamp either.
    if (ChatPrivacyService.instance.hideLastSeen) {
      return null;
    }
    if (myId == user1Id) return user2LastSeen;
    if (myId == user2Id) return user1LastSeen;
    return null;
  }

  String getFormattedLastSeen(String myId) {
    // 🛡️ Reciprocal Privacy check:
    final hideOnline = ChatPrivacyService.instance.hideOnlineStatus;
    if (!hideOnline && isOtherUserOnline(myId)) {
      return "Online";
    }

    final hideLastSeen = ChatPrivacyService.instance.hideLastSeen;
    if (hideLastSeen) {
      return "";
    }

    final dt = getOtherUserLastSeen(myId);
    if (dt == null) return "";

    final now = DateTime.now();
    final difference = now.difference(dt);

    if (difference.isNegative || difference.inSeconds < 45) {
      return "Last seen just now";
    }

    if (difference.inMinutes < 60) {
      final mins = difference.inMinutes;
      return "Last seen $mins min${mins > 1 ? 's' : ''} ago";
    }

    final isToday = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    if (isToday) {
      final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final ampm = dt.hour >= 12 ? "PM" : "AM";
      return "Last seen today at $hour:$minute $ampm";
    }

    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday = dt.year == yesterday.year && dt.month == yesterday.month && dt.day == yesterday.day;
    if (isYesterday) {
      final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      final ampm = dt.hour >= 12 ? "PM" : "AM";
      return "Last seen yesterday at $hour:$minute $ampm";
    }

    const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    final monthName = months[dt.month - 1];
    final hour = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? "PM" : "AM";

    if (dt.year == now.year) {
      return "Last seen ${dt.day} $monthName at $hour:$minute $ampm";
    }

    return "Last seen ${dt.day} $monthName ${dt.year} at $hour:$minute $ampm";
  }

  DirectConnectionModel copyWithUserTyping({
    required String userId,
    required bool isTyping,
  }) {
    if (userId == user1Id) {
      return copyWith(user1Typing: isTyping);
    } else if (userId == user2Id) {
      return copyWith(user2Typing: isTyping);
    }
    return this;
  }

  DirectConnectionModel copyWithUserOnline({
    required String userId,
    required bool isOnline,
    DateTime? lastSeen,
  }) {
    if (userId == user1Id) {
      final updatedLastSeen = isOnline
          ? (user1LastSeen ?? DateTime.now())
          : (lastSeen ?? (user1Online ? DateTime.now() : user1LastSeen));
      return copyWith(
        user1Online: isOnline,
        user1LastSeen: updatedLastSeen,
      );
    } else if (userId == user2Id) {
      final updatedLastSeen = isOnline
          ? (user2LastSeen ?? DateTime.now())
          : (lastSeen ?? (user2Online ? DateTime.now() : user2LastSeen));
      return copyWith(
        user2Online: isOnline,
        user2LastSeen: updatedLastSeen,
      );
    }
    return this;
  }

  DirectConnectionModel copyWithResetUnread(String myId) {
    if (myId == user1Id) {
      return copyWith(unreadCountUser1: 0);
    } else if (myId == user2Id) {
      return copyWith(unreadCountUser2: 0);
    }
    return this;
  }

  bool get hasDisappearingMessages => disappearingTimerHours > 0;

  Map<String, dynamic> toMap() {
    return {
      'connectionId': connectionId,
      'user1Id': user1Id,
      'user1Name': user1Name,
      'user1Photo': user1Photo,
      'user2Id': user2Id,
      'user2Name': user2Name,
      'user2Photo': user2Photo,
      'status': status,
      'requestedBy': requestedBy,
      'blockedBy': blockedBy,
      'lastMessage': lastMessage,
      'lastMessageType': lastMessageType,
      'lastMessageSenderId': lastMessageSenderId,
      'lastMessageTime': lastMessageTime.toIso8601String(),
      'unreadCountUser1': unreadCountUser1,
      'unreadCountUser2': unreadCountUser2,
      'createdAt': createdAt.toIso8601String(),
      'participants': [user1Id, user2Id],
      'user1Typing': user1Typing,
      'user2Typing': user2Typing,
      'user1Online': user1Online,
      'user2Online': user2Online,
      'user1LastSeen': user1LastSeen?.toIso8601String(),
      'user2LastSeen': user2LastSeen?.toIso8601String(),
      'disappearingTimerHours': disappearingTimerHours,
    };
  }

  factory DirectConnectionModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime parseTime(dynamic val) {
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    DateTime? parseNullableTime(dynamic val) {
      if (val == null) return null;
      if (val is String) {
        final parsed = DateTime.tryParse(val);
        if (parsed != null && parsed.year > 1971) return parsed;
        final numVal = int.tryParse(val);
        if (numVal != null && numVal > 0) {
          final ms = numVal < 10000000000 ? numVal * 1000 : numVal;
          return DateTime.fromMillisecondsSinceEpoch(ms);
        }
      } else if (val is num && val > 0) {
        final ms = val.toInt() < 10000000000 ? val.toInt() * 1000 : val.toInt();
        return DateTime.fromMillisecondsSinceEpoch(ms);
      }
      return null;
    }

    final u1 = map['user1Id']?.toString() ?? '';
    final u2 = map['user2Id']?.toString() ?? '';
    final effectiveConnId = (u1.isNotEmpty && u2.isNotEmpty && u1 != u2)
        ? DirectConnectionModel.getCanonicalId(u1, u2)
        : (docId.isNotEmpty ? DirectConnectionModel.canonicalize(docId) : '');

    return DirectConnectionModel(
      connectionId: effectiveConnId,
      user1Id: u1,
      user1Name: map['user1Name'] ?? 'User',
      user1Photo: map['user1Photo'] ?? '',
      user2Id: map['user2Id'] ?? '',
      user2Name: map['user2Name'] ?? 'User',
      user2Photo: map['user2Photo'] ?? '',
      status: map['status'] ?? 'connected',
      requestedBy: map['requestedBy'] ?? '',
      blockedBy: map['blockedBy'] ?? '',
      lastMessage: map['lastMessage'] ?? '',
      lastMessageType: map['lastMessageType'] ?? 'text',
      lastMessageSenderId: map['lastMessageSenderId'] ?? '',
      lastMessageTime: parseTime(map['lastMessageTime']),
      unreadCountUser1: (map['unreadCountUser1'] as int?) ?? 0,
      unreadCountUser2: (map['unreadCountUser2'] as int?) ?? 0,
      createdAt: parseTime(map['createdAt']),
      user1Typing: false,
      user2Typing: false,
      user1Online: false,
      user2Online: false,
      user1LastSeen: parseNullableTime(map['user1LastSeen']),
      user2LastSeen: parseNullableTime(map['user2LastSeen']),
      disappearingTimerHours: (map['disappearingTimerHours'] as int?) ?? 0,
    );
  }

  DirectConnectionModel copyWith({
    String? connectionId,
    String? user1Id,
    String? user1Name,
    String? user1Photo,
    String? user2Id,
    String? user2Name,
    String? user2Photo,
    String? status,
    String? requestedBy,
    String? blockedBy,
    String? lastMessage,
    String? lastMessageType,
    String? lastMessageSenderId,
    DateTime? lastMessageTime,
    int? unreadCountUser1,
    int? unreadCountUser2,
    DateTime? createdAt,
    bool? user1Typing,
    bool? user2Typing,
    bool? user1Online,
    bool? user2Online,
    DateTime? user1LastSeen,
    DateTime? user2LastSeen,
    int? disappearingTimerHours,
  }) {
    return DirectConnectionModel(
      connectionId: connectionId ?? this.connectionId,
      user1Id: user1Id ?? this.user1Id,
      user1Name: user1Name ?? this.user1Name,
      user1Photo: user1Photo ?? this.user1Photo,
      user2Id: user2Id ?? this.user2Id,
      user2Name: user2Name ?? this.user2Name,
      user2Photo: user2Photo ?? this.user2Photo,
      status: status ?? this.status,
      requestedBy: requestedBy ?? this.requestedBy,
      blockedBy: blockedBy ?? this.blockedBy,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageType: lastMessageType ?? this.lastMessageType,
      lastMessageSenderId: lastMessageSenderId ?? this.lastMessageSenderId,
      lastMessageTime: lastMessageTime ?? this.lastMessageTime,
      unreadCountUser1: unreadCountUser1 ?? this.unreadCountUser1,
      unreadCountUser2: unreadCountUser2 ?? this.unreadCountUser2,
      createdAt: createdAt ?? this.createdAt,
      user1Typing: user1Typing ?? this.user1Typing,
      user2Typing: user2Typing ?? this.user2Typing,
      user1Online: user1Online ?? this.user1Online,
      user2Online: user2Online ?? this.user2Online,
      user1LastSeen: user1LastSeen ?? this.user1LastSeen,
      user2LastSeen: user2LastSeen ?? this.user2LastSeen,
      disappearingTimerHours: disappearingTimerHours ?? this.disappearingTimerHours,
    );
  }
}

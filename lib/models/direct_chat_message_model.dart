import 'direct_connection_model.dart';

enum DirectMessageType {
  text,
  image,
  video,
  audio,
  location,
  callLog,
  watchPartyInvite,
  linkShare,
  connectionRequest,
  connectionAccepted,
  systemNotice,
}

enum MessageDeliveryStatus {
  sending,
  sent,
  delivered,
  read,
  failed,
}

class DirectChatMessageModel {
  final String id;
  final String chatId;
  final String senderId;
  final String senderName;
  final String senderPhoto;
  final String receiverId;
  final String text;
  final DirectMessageType type;
  final String? mediaUrl; // Cloudflare R2 URL
  String? localFilePath; // Device offline path (mutable cache)
  final DateTime? expiresAt; // 7-day R2 expiry timestamp
  final int? mediaDurationSeconds; // For video/audio (max 30 mins = 1800s)
  final int? fileSizeBytes;
  final String? fileHash;
  final MessageDeliveryStatus status;
  final DateTime timestamp;
  final DateTime? deliveredAt; // Exact timestamp when message was delivered to recipient
  final DateTime? readAt; // Exact timestamp when message was seen/read by recipient

  // Quoted Reply Fields
  final String? replyToMessageId;
  final String? replyToText;
  final String? replyToSenderName;

  // Emoji Reactions: Map<userId, emoji>
  final Map<String, String> reactions;

  // Soft deletion
  final bool isDeleted;

  // Extra metadata (e.g. roomCode, videoTitle, videoUrl for watch party/link sharing)
  final Map<String, dynamic>? extraData;

  DirectChatMessageModel({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.senderName,
    this.senderPhoto = '',
    required this.receiverId,
    required this.text,
    this.type = DirectMessageType.text,
    this.mediaUrl,
    this.localFilePath,
    this.expiresAt,
    this.mediaDurationSeconds,
    this.fileSizeBytes,
    this.fileHash,
    this.status = MessageDeliveryStatus.sent,
    required this.timestamp,
    this.deliveredAt,
    this.readAt,
    this.replyToMessageId,
    this.replyToText,
    this.replyToSenderName,
    this.reactions = const {},
    this.isDeleted = false,
    this.extraData,
  });

  /// Check if disappearing message or cloud media timer has expired
  bool get isExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  /// Check if the 7-day cloud link has expired
  bool get isCloudExpired => isExpired;

  /// Has valid offline local file on phone
  bool get hasLocalFile => localFilePath != null && localFilePath!.isNotEmpty;

  /// Compatibility aliases
  String get recipientId => receiverId;
  DateTime get createdAt => timestamp;
  String? get imageUrl => mediaUrl;
  String? get localPath => localFilePath;

  /// Check if media path points to local device filesystem storage
  bool get isLocalPath {
    final path = localFilePath ?? mediaUrl;
    if (path == null || path.isEmpty) return false;
    return path.startsWith('/data/') ||
        path.startsWith('/storage/') ||
        path.startsWith('file://') ||
        path.contains('LinkStream_Chat_Media');
  }

  /// Check if this message is a sticker (e.g. from GBoard, keyboard sticker packs, animated WebP/GIF)
  bool get isSticker =>
      type == DirectMessageType.image &&
      (extraData?['isSticker'] == true ||
          extraData?['format'] == 'sticker' ||
          extraData?['format'] == 'gif' ||
          text.trim().toLowerCase() == 'sticker' ||
          text.trim() == '🎨 Sticker');

  /// Check if this message is quoting another message
  bool get isReplying =>
      replyToMessageId != null && replyToMessageId!.isNotEmpty;

  /// Check if this message is a ephemeral view-once media message
  bool get isViewOnce =>
      (extraData?['isViewOnce'] == true) || (extraData?['viewMode'] != null);

  /// Check if this media file has AES-256 E2EE binary encryption applied
  bool get isMediaEncrypted => extraData?['isEncrypted'] == true;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'chatId': chatId,
      'connectionId': chatId,
      'senderId': senderId,
      'senderName': senderName,
      'senderPhoto': senderPhoto,
      'receiverId': receiverId,
      'recipientId': receiverId,
      'text': text,
      'encryptedText': text,
      'type': type.name,
      'mediaUrl': mediaUrl,
      'localFilePath': localFilePath,
      'expiresAt': expiresAt?.toIso8601String(),
      'mediaDurationSeconds': mediaDurationSeconds,
      'fileSizeBytes': fileSizeBytes,
      'fileHash': fileHash ?? extraData?['fileHash'],
      'status': status.name,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'createdAt': timestamp.millisecondsSinceEpoch,
      'deliveredAt': deliveredAt?.millisecondsSinceEpoch,
      'readAt': readAt?.millisecondsSinceEpoch,
      'replyToMessageId': replyToMessageId,
      'replyToText': replyToText,
      'replyToSenderName': replyToSenderName,
      'reactions': reactions,
      'isDeleted': isDeleted,
      'extraData': extraData,
    };
  }

  factory DirectChatMessageModel.fromMap(
      Map<String, dynamic> map, String docId) {
    DateTime parseTime(dynamic val, [String? fallbackId]) {
      if (val != null) {
        if (val is String) {
          final trimmed = val.trim();
          final parsed = DateTime.tryParse(trimmed);
          if (parsed != null && parsed.year > 1971) return parsed;
          final numVal = num.tryParse(trimmed);
          if (numVal != null && numVal > 0) {
            final ms = numVal.toInt() < 10000000000 ? numVal.toInt() * 1000 : numVal.toInt();
            final dt = DateTime.fromMillisecondsSinceEpoch(ms);
            if (dt.year > 1971) return dt;
          }
        } else if (val is num && val > 0) {
          final ms = val.toInt() < 10000000000 ? val.toInt() * 1000 : val.toInt();
          final dt = DateTime.fromMillisecondsSinceEpoch(ms);
          if (dt.year > 1971) return dt;
        }
      }

      // Check if message ID has embedded timestamp (e.g. "uid_1728054000000_...")
      if (fallbackId != null && fallbackId.contains('_')) {
        final parts = fallbackId.split('_');
        for (final p in parts) {
          final n = num.tryParse(p);
          if (n != null && n > 1000000000) {
            final ms = n.toInt() < 10000000000 ? n.toInt() * 1000 : n.toInt();
            final dt = DateTime.fromMillisecondsSinceEpoch(ms);
            if (dt.year > 1971 && dt.year < 2100) return dt;
          }
        }
      }

      return DateTime.now();
    }

    DirectMessageType parseType(String? t) {
      switch (t) {
        case 'image':
          return DirectMessageType.image;
        case 'video':
          return DirectMessageType.video;
        case 'audio':
        case 'voice':
          return DirectMessageType.audio;
        case 'location':
          return DirectMessageType.location;
        case 'callLog':
        case 'call_log':
          return DirectMessageType.callLog;
        case 'watchPartyInvite':
        case 'watch_party_invite':
          return DirectMessageType.watchPartyInvite;
        case 'linkShare':
        case 'link_share':
          return DirectMessageType.linkShare;
        case 'connectionRequest':
        case 'connection_request':
          return DirectMessageType.connectionRequest;
        case 'connectionAccepted':
        case 'connection_accepted':
          return DirectMessageType.connectionAccepted;
        case 'systemNotice':
        case 'system_notice':
        case 'system':
          return DirectMessageType.systemNotice;
        default:
          return DirectMessageType.text;
      }
    }

    MessageDeliveryStatus parseStatus(String? s) {
      switch (s) {
        case 'sending':
          return MessageDeliveryStatus.sending;
        case 'delivered':
          return MessageDeliveryStatus.delivered;
        case 'read':
          return MessageDeliveryStatus.read;
        case 'failed':
          return MessageDeliveryStatus.failed;
        default:
          return MessageDeliveryStatus.sent;
      }
    }

    Map<String, String> parseReactions(dynamic val) {
      if (val is Map) {
        return val.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
      return {};
    }

    final id = docId.isNotEmpty ? docId : (map['id']?.toString() ?? '');
    String extractText() {
      for (final key in [
        'text',
        'content',
        'message',
        'body',
        'previewText',
        'preview_text',
        'encryptedText',
        'encrypted_text',
      ]) {
        final val = map[key]?.toString();
        if (val != null && val.trim().isNotEmpty) {
          return val;
        }
      }
      return '';
    }

    final rawText = extractText();
    final rawSender = map['senderId']?.toString() ?? map['sender_id']?.toString() ?? '';
    final rawReceiver = map['receiverId']?.toString() ??
        map['recipientId']?.toString() ??
        map['recipient_id']?.toString() ??
        map['receiver_id']?.toString() ??
        '';

    var resolvedChatId = map['chatId']?.toString() ??
        map['chat_id']?.toString() ??
        map['connectionId']?.toString() ??
        map['connection_id']?.toString() ??
        '';
    if (rawSender.isNotEmpty && rawReceiver.isNotEmpty && rawSender != rawReceiver) {
      resolvedChatId = DirectConnectionModel.getCanonicalId(rawSender, rawReceiver);
    } else if (resolvedChatId.isNotEmpty) {
      resolvedChatId = DirectConnectionModel.canonicalize(resolvedChatId);
    }

    final msgType = parseType(map['type']?.toString());
    var cleanText = rawText;
    if (cleanText.contains('ðŸ') || cleanText.contains('Ã')) {
      cleanText = cleanText
          .replaceAll(RegExp(r'ðŸ[^\s"]*?\s*Photo'), '📷 Photo')
          .replaceAll('ðŸ“· Photo', '📷 Photo')
          .replaceAll('ðŸ”· Photo', '📷 Photo')
          .replaceAll('ðŸ“·', '📷')
          .replaceAll('ðŸ”·', '📷')
          .replaceAll('ðŸ˜ƒ', '😃')
          .replaceAll('ðŸŽ¥', '🎥')
          .replaceAll('ðŸŽ¤', '🎤');
    }
    if (msgType == DirectMessageType.image) {
      if (cleanText.trim() == 'Photo' || cleanText.contains('ðŸ')) {
        cleanText = '📷 Photo';
      }
    }

    final bool parsedIsDeleted = (map['isDeleted'] == true) ||
        (map['is_deleted'] == 1) ||
        (map['is_deleted'] == true) ||
        (map['is_deleted'] == '1') ||
        (map['status'] == 'deleted') ||
        (cleanText == '🚫 This message was deleted') ||
        (map['extraData'] is Map &&
            (map['extraData']['isDeleted'] == true ||
                map['extraData']['isDeleted'] == 1)) ||
        (map['extra_data'] is Map &&
            (map['extra_data']['isDeleted'] == true ||
                map['extra_data']['isDeleted'] == 1));

    if (parsedIsDeleted) {
      cleanText = '🚫 This message was deleted';
    }

    return DirectChatMessageModel(
      id: id,
      chatId: resolvedChatId,
      senderId: rawSender,
      senderName: map['senderName']?.toString() ?? map['sender_name']?.toString() ?? '',
      senderPhoto: map['senderPhoto']?.toString() ?? map['sender_photo']?.toString() ?? '',
      receiverId: rawReceiver,
      text: parsedIsDeleted ? '🚫 This message was deleted' : cleanText,
      type: msgType,
      mediaUrl: parsedIsDeleted
          ? null
          : (map['mediaUrl']?.toString() ??
              map['media_url']?.toString() ??
              map['url']?.toString()),
      localFilePath: map['localFilePath']?.toString() ?? map['local_file_path']?.toString(),
      expiresAt: map['expiresAt'] != null
          ? parseTime(map['expiresAt'])
          : (map['expires_at'] != null ? parseTime(map['expires_at']) : null),
      mediaDurationSeconds: int.tryParse(map['mediaDurationSeconds']?.toString() ??
          map['media_duration_seconds']?.toString() ??
          ''),
      fileSizeBytes: int.tryParse(map['fileSizeBytes']?.toString() ??
          map['file_size_bytes']?.toString() ??
          ''),
      fileHash: map['fileHash']?.toString() ??
          map['file_hash']?.toString() ??
          (map['extraData'] is Map ? map['extraData']['fileHash']?.toString() : null) ??
          (map['extra_data'] is Map ? map['extra_data']['fileHash']?.toString() : null),
      status: parseStatus(map['status']?.toString()),
      timestamp: parseTime(
        map['timestamp'] ??
            map['sentAt'] ??
            map['sent_at'] ??
            map['sentTime'] ??
            map['sent_time'] ??
            map['time'] ??
            map['createdAt'] ??
            map['created_at'],
        id,
      ),
      deliveredAt: map['deliveredAt'] != null
          ? parseTime(map['deliveredAt'])
          : (map['delivered_at'] != null
              ? parseTime(map['delivered_at'])
              : (map['deliveredTime'] != null
                  ? parseTime(map['deliveredTime'])
                  : null)),
      readAt: map['readAt'] != null
          ? parseTime(map['readAt'])
          : (map['read_at'] != null
              ? parseTime(map['read_at'])
              : (map['readTime'] != null
                  ? parseTime(map['readTime'])
                  : (map['seenAt'] != null
                      ? parseTime(map['seenAt'])
                      : null))),
      replyToMessageId: map['replyToMessageId']?.toString() ??
          map['reply_to_message_id']?.toString() ??
          map['replyToId']?.toString(),
      replyToText: map['replyToText']?.toString() ?? map['reply_to_text']?.toString(),
      replyToSenderName:
          map['replyToSenderName']?.toString() ?? map['reply_to_sender_name']?.toString(),
      reactions: parseReactions(map['reactions']),
      isDeleted: parsedIsDeleted,
      extraData: () {
        Map<String, dynamic>? ed;
        if (map['extraData'] is Map) {
          ed = Map<String, dynamic>.from(map['extraData']);
        } else if (map['extra_data'] is Map) {
          ed = Map<String, dynamic>.from(map['extra_data']);
        }
        final rootThumb = map['thumbnailUrl']?.toString() ??
            map['thumbnail_url']?.toString() ??
            map['thumb']?.toString();
        if (rootThumb != null && rootThumb.isNotEmpty) {
          ed = (ed != null) ? Map<String, dynamic>.from(ed) : <String, dynamic>{};
          ed.putIfAbsent('thumb', () => rootThumb);
        }
        return ed;
      }(),
    );
  }

  DirectChatMessageModel copyWith({
    String? id,
    String? chatId,
    String? senderId,
    String? senderName,
    String? senderPhoto,
    String? receiverId,
    String? text,
    DirectMessageType? type,
    String? mediaUrl,
    String? localFilePath,
    DateTime? expiresAt,
    int? mediaDurationSeconds,
    int? fileSizeBytes,
    String? fileHash,
    MessageDeliveryStatus? status,
    DateTime? timestamp,
    DateTime? deliveredAt,
    DateTime? readAt,
    String? replyToMessageId,
    String? replyToText,
    String? replyToSenderName,
    Map<String, String>? reactions,
    bool? isDeleted,
    Map<String, dynamic>? extraData,
  }) {
    return DirectChatMessageModel(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderPhoto: senderPhoto ?? this.senderPhoto,
      receiverId: receiverId ?? this.receiverId,
      text: text ?? this.text,
      type: type ?? this.type,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      localFilePath: localFilePath ?? this.localFilePath,
      expiresAt: expiresAt ?? this.expiresAt,
      mediaDurationSeconds: mediaDurationSeconds ?? this.mediaDurationSeconds,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      fileHash: fileHash ?? this.fileHash,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      readAt: readAt ?? this.readAt,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      replyToText: replyToText ?? this.replyToText,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
      reactions: reactions ?? this.reactions,
      isDeleted: isDeleted ?? this.isDeleted,
      extraData: extraData ?? this.extraData,
    );
  }
}

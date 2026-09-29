enum MessageType {
  chat,
  reaction,
  system,
}

class WatchPartyMessageModel {
  final String id;
  final String senderId;
  final String senderName;
  final String senderPhoto;
  final String text; // message text or emoji character (e.g. '🔥')
  final MessageType type;
  final DateTime timestamp;

  WatchPartyMessageModel({
    required this.id,
    required this.senderId,
    required this.senderName,
    this.senderPhoto = '',
    required this.text,
    this.type = MessageType.chat,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'senderId': senderId,
      'senderName': senderName,
      'senderPhoto': senderPhoto,
      'text': text,
      'type': type.name,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory WatchPartyMessageModel.fromMap(Map<String, dynamic> map, String docId) {
    return WatchPartyMessageModel(
      id: docId,
      senderId: map['senderId'] ?? '',
      senderName: map['senderName'] ?? 'User',
      senderPhoto: map['senderPhoto'] ?? '',
      text: map['text'] ?? '',
      type: MessageType.values.firstWhere(
        (e) => e.name == map['type'],
        orElse: () => MessageType.chat,
      ),
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp']) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

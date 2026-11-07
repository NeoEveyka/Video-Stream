enum NotificationCategory {
  all,
  request,
  update,
  security,
  system,
}

class InAppNotificationItem {
  final String id;
  final NotificationCategory category;
  final String title;
  final String message;
  final DateTime timestamp;
  final bool isRead;
  final Map<String, dynamic> metadata;

  const InAppNotificationItem({
    required this.id,
    required this.category,
    required this.title,
    required this.message,
    required this.timestamp,
    this.isRead = false,
    this.metadata = const {},
  });

  InAppNotificationItem copyWith({
    String? id,
    NotificationCategory? category,
    String? title,
    String? message,
    DateTime? timestamp,
    bool? isRead,
    Map<String, dynamic>? metadata,
  }) {
    return InAppNotificationItem(
      id: id ?? this.id,
      category: category ?? this.category,
      title: title ?? this.title,
      message: message ?? this.message,
      timestamp: timestamp ?? this.timestamp,
      isRead: isRead ?? this.isRead,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.name,
        'title': title,
        'message': message,
        'timestamp': timestamp.millisecondsSinceEpoch,
        'isRead': isRead,
        'metadata': metadata,
      };

  factory InAppNotificationItem.fromJson(Map<String, dynamic> json) {
    NotificationCategory cat = NotificationCategory.system;
    try {
      final catStr = json['category']?.toString() ?? 'system';
      cat = NotificationCategory.values.firstWhere(
        (c) => c.name.toLowerCase() == catStr.toLowerCase(),
        orElse: () => NotificationCategory.system,
      );
    } catch (_) {}

    return InAppNotificationItem(
      id: json['id']?.toString() ??
          'notif_${DateTime.now().millisecondsSinceEpoch}',
      category: cat,
      title: json['title']?.toString() ?? 'Notification',
      message: json['message']?.toString() ?? '',
      timestamp: json['timestamp'] is int
          ? DateTime.fromMillisecondsSinceEpoch(json['timestamp'] as int)
          : (int.tryParse(json['timestamp']?.toString() ?? '') != null
              ? DateTime.fromMillisecondsSinceEpoch(
                  int.parse(json['timestamp'].toString()))
              : DateTime.now()),
      isRead: json['isRead'] == true,
      metadata: json['metadata'] is Map
          ? Map<String, dynamic>.from(json['metadata'] as Map)
          : {},
    );
  }
}

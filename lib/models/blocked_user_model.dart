class BlockedUserModel {
  final String userId;
  final String userName;
  final String userPhoto;
  final String connectionId;
  final DateTime blockedAt;

  const BlockedUserModel({
    required this.userId,
    required this.userName,
    this.userPhoto = '',
    required this.connectionId,
    required this.blockedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      'userPhoto': userPhoto,
      'connectionId': connectionId,
      'blockedAt': blockedAt.toIso8601String(),
    };
  }

  factory BlockedUserModel.fromMap(Map<String, dynamic> map) {
    return BlockedUserModel(
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? 'User',
      userPhoto: map['userPhoto'] ?? '',
      connectionId: map['connectionId'] ?? '',
      blockedAt: map['blockedAt'] != null
          ? (DateTime.tryParse(map['blockedAt']) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

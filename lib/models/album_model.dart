import 'link_model.dart';

class AlbumCountResult {
  final int videoCount;
  final int photoCount;
  final int subAlbumCount;

  AlbumCountResult({
    required this.videoCount,
    required this.photoCount,
    required this.subAlbumCount,
  });
}

class AlbumModel {
  final String id;
  final String userId;
  final String userName;
  final String userAvatar;
  final String title;
  final String description;
  final bool isPublic;
  final DateTime createdAt;
  final String coverUrl;
  final List<String> linkIds;

  // Monetization, Sale Type & Subscription Duration System
  final bool isPaid; // Is Published for Sale
  final double price; // Sale amount in ₹ (Primary / Legacy Price)
  final String saleType; // 'lifetime' (Direct Sale - Permanent), 'subscription' (Rental Access), or 'multi_tier'
  final String subscriptionDuration; // '1_day', '7_days', '1_month', '1_year'
  final Map<String, double> tierPrices; // Map of planKey ('lifetime', '1_day', '7_days', '1_month', '1_year') -> price in ₹
  final Map<String, String> purchaseTypes; // Map of uid -> selected planKey
  final Map<String, String> purchaseExpiries; // Map of uid -> ISO8601 string expiration date timestamp
  final List<String> purchasedUserIds;
  final List<String> demoLinkIds; // List of Link IDs selected as free demo videos
  final String demoLinkId; // ID of free demo video link (legacy single demo)
  final String demoLinkTitle; // Title of free demo video
  final String demoLinkUrl; // Playable URL of free demo video
  final List<String> savedByUsers; // List of UIDs who bookmarked this album
  final int sortOrder; // Custom display sequence order set by Admin (0, 1, 2, 3...)
  final String? parentAlbumId; // Parent Album ID if nested inside another album
  final String? parentAlbumTitle; // Parent Album Title
  final List<String> subAlbumIds; // List of child/sub-album IDs contained within this album

  // Aggregated Hierarchical Counter System
  final int videoCount; // Accumulated video count across this album & all descendant sub-albums
  final int photoCount; // Accumulated photo count across this album & all descendant sub-albums
  final int subAlbumCount; // Accumulated folder/sub-album count contained within this album

  /// If true, the album thumbnail/cover is portrait (vertical 9:16 / 3:4) format.
  /// Defaults to false (horizontal 16:9). Set by admin when uploading portrait cover images.
  final bool thumbnailIsPortrait;

  AlbumModel({
    required this.id,
    required this.userId,
    this.userName = 'User',
    this.userAvatar = '',
    required this.title,
    this.description = '',
    this.isPublic = false,
    required this.createdAt,
    this.coverUrl = '',
    this.linkIds = const [],
    this.isPaid = false,
    this.price = 0.0,
    this.saleType = 'lifetime',
    this.subscriptionDuration = '1_month',
    this.tierPrices = const {},
    this.purchaseTypes = const {},
    this.purchaseExpiries = const {},
    this.purchasedUserIds = const [],
    this.demoLinkIds = const [],
    this.demoLinkId = '',
    this.demoLinkTitle = '',
    this.demoLinkUrl = '',
    this.savedByUsers = const [],
    this.sortOrder = 0,
    this.parentAlbumId,
    this.parentAlbumTitle,
    this.subAlbumIds = const [],
    this.videoCount = 0,
    this.photoCount = 0,
    this.subAlbumCount = 0,
    this.thumbnailIsPortrait = false,
  });

  bool isSavedBy(String uid) => savedByUsers.contains(uid);

  bool isPurchasedBy(String uid) => purchasedUserIds.contains(uid);

  /// Calculates exact aggregated video, photo, and sub-album counts across this album and all descendant sub-albums.
  static AlbumCountResult calculateCounts(
    AlbumModel album,
    List<AlbumModel> Function(String parentId) getSubAlbumsFunc,
    List<LinkModel> allLinks,
  ) {
    // 1. Recursive Tree Traversal of all descendant sub-albums
    final Set<String> visitedAlbumIds = {album.id};
    final List<AlbumModel> targetAlbums = [album];
    int idx = 0;
    while (idx < targetAlbums.length) {
      final curr = targetAlbums[idx];
      final subs = getSubAlbumsFunc(curr.id);
      for (final s in subs) {
        if (!visitedAlbumIds.contains(s.id)) {
          visitedAlbumIds.add(s.id);
          targetAlbums.add(s);
        }
      }
      idx++;
    }

    final int subFolderCount = album.subAlbumIds.isNotEmpty
        ? album.subAlbumIds.length
        : (album.subAlbumCount > 0
            ? album.subAlbumCount
            : (targetAlbums.length - 1));

    // 2. Aggregate links across target albums
    final Set<String> targetAlbumIds = targetAlbums.map((a) => a.id).toSet();
    final Set<String> targetLinkIds = targetAlbums.expand((a) => a.linkIds).toSet();

    final Set<String> seenIds = {};
    int totalVideos = 0;
    int totalPhotos = 0;

    for (final l in allLinks) {
      if (!seenIds.contains(l.id)) {
        if ((l.albumId != null && targetAlbumIds.contains(l.albumId)) || targetLinkIds.contains(l.id)) {
          seenIds.add(l.id);
          if (l.isImage) {
            totalPhotos++;
          } else {
            totalVideos++;
          }
        }
      }
    }

    int displayVideos = totalVideos;
    int displayPhotos = totalPhotos;

    // Only fallback if no actual links were found in memory
    if (displayVideos == 0 && displayPhotos == 0) {
      if (album.videoCount > 0 || album.photoCount > 0) {
        displayVideos = album.videoCount;
        displayPhotos = album.photoCount;
      } else if (targetLinkIds.isNotEmpty) {
        displayVideos = targetLinkIds.length;
      }
    }

    return AlbumCountResult(
      videoCount: displayVideos,
      photoCount: displayPhotos,
      subAlbumCount: subFolderCount,
    );
  }

  /// Returns user-friendly subscription duration label
  static String getDurationLabel(String? duration) {
    switch (duration) {
      case '1_day':
        return '24 Hours (1 Day)';
      case '7_days':
        return '7 Days (1 Week)';
      case '1_month':
        return '1 Month (30 Days)';
      case '1_year':
        return '1 Year (365 Days)';
      case 'lifetime':
        return 'Direct Lifetime Access';
      default:
        return 'Direct Lifetime Access';
    }
  }

  /// Calculates Duration object for chosen plan key
  static Duration getDurationForPlan(String planKey) {
    switch (planKey) {
      case '1_day':
        return const Duration(days: 1);
      case '7_days':
        return const Duration(days: 7);
      case '1_month':
        return const Duration(days: 30);
      case '1_year':
        return const Duration(days: 365);
      default:
        return const Duration(days: 365 * 100);
    }
  }

  /// Returns a map of available active pricing tiers for this album
  Map<String, double> getAvailableTiers() {
    final Map<String, double> result = {};
    tierPrices.forEach((key, val) {
      if (val > 0) result[key] = val;
    });
    if (result.isNotEmpty) return result;

    // Fallback if legacy single price album
    if (saleType == 'subscription') {
      result[subscriptionDuration] = price;
    } else {
      result['lifetime'] = price;
    }
    return result;
  }

  /// Calculates Duration object for chosen subscription setting
  Duration getParsedSubscriptionDuration() {
    return getDurationForPlan(subscriptionDuration);
  }

  /// Gets subscription expiry date for user or returns null if lifetime
  DateTime? getSubscriptionExpiry(String uid) {
    final userPlan = purchaseTypes[uid] ?? saleType;
    if (userPlan == 'lifetime') return null;
    final expiryStr = purchaseExpiries[uid];
    if (expiryStr == null || expiryStr.trim().isEmpty) return null;
    return DateTime.tryParse(expiryStr);
  }

  /// Checks if a user's subscription access has expired
  bool isSubscriptionExpired(String uid) {
    final userPlan = purchaseTypes[uid] ?? saleType;
    if (userPlan == 'lifetime') return false;
    final expiry = getSubscriptionExpiry(uid);
    if (expiry == null) return false;
    return DateTime.now().isAfter(expiry);
  }

  /// Returns explicit coverUrl or fallbacks to the first inner video thumbnail
  String getEffectiveCoverUrl(List<LinkModel> allLinks) {
    if (coverUrl.trim().isNotEmpty) {
      return coverUrl.trim();
    }
    for (final link in allLinks) {
      if ((linkIds.contains(link.id) || link.albumId == id) &&
          link.thumbnailUrl.trim().isNotEmpty) {
        return link.thumbnailUrl.trim();
      }
    }
    return '';
  }

  /// Checks if a given user has unlocked access to this album (including checking parent album unlock status & subscription expiration)
  bool isUnlockedForUser(String currentUserId, {AlbumModel? parentAlbum, List<AlbumModel>? allAlbums}) {
    // 1. Owner always has access
    if (currentUserId.isNotEmpty && userId == currentUserId) return true;

    // 2. Direct purchase on this album
    if (purchasedUserIds.contains(currentUserId)) {
      if (saleType == 'subscription' && isSubscriptionExpired(currentUserId)) {
        return false; // Subscription expired!
      }
      return true;
    }

    // 3. Check direct parent if provided
    if (parentAlbum != null) {
      if (currentUserId.isNotEmpty && parentAlbum.userId == currentUserId) return true;
      if (parentAlbum.purchasedUserIds.contains(currentUserId)) {
        if (parentAlbum.saleType == 'subscription' && parentAlbum.isSubscriptionExpired(currentUserId)) {
          return false;
        }
        return true;
      }
      if (parentAlbum.isPaid) {
        return false; // Parent album is paid & not purchased by user!
      }
    }

    // 4. Check parent chain in allAlbums list if provided
    if (allAlbums != null) {
      final Set<String> visited = {id};
      String? currentId = id;
      String? pId = parentAlbumId;

      while ((pId != null && pId.trim().isNotEmpty) || currentId != null) {
        if (pId != null && pId.trim().isNotEmpty && visited.contains(pId)) break;
        if (pId != null && pId.trim().isNotEmpty) visited.add(pId);

        AlbumModel? match;
        if (pId != null && pId.trim().isNotEmpty) {
          match = allAlbums.where((a) => a.id == pId).firstOrNull;
        }
        if (match == null && currentId != null) {
          match = allAlbums.where((a) => a.subAlbumIds.contains(currentId)).firstOrNull;
        }

        if (match == null) break;

        if (currentUserId.isNotEmpty && match.userId == currentUserId) return true;
        if (match.purchasedUserIds.contains(currentUserId)) {
          if (match.saleType == 'subscription' && match.isSubscriptionExpired(currentUserId)) {
            return false;
          }
          return true;
        }
        if (match.isPaid) {
          return false; // Parent/ancestor album is paid & not purchased by user!
        }

        currentId = match.id;
        pId = match.parentAlbumId;
      }
    }

    // 5. If this album itself is paid, require purchase
    if (isPaid) return false;

    // 6. Free access if neither this album nor any parent album is paid
    return true;
  }

  /// Checks if a given link ID is designated as a free demo video
  bool isDemoLink(String linkId) {
    if (demoLinkIds.contains(linkId)) return true;
    if (demoLinkId.isNotEmpty && demoLinkId == linkId) return true;
    return false;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'userName': userName,
      'userAvatar': userAvatar,
      'title': title,
      'description': description,
      'isPublic': isPublic,
      'createdAt': createdAt.toIso8601String(),
      'coverUrl': coverUrl,
      'linkIds': linkIds,
      'isPaid': isPaid,
      'price': price,
      'saleType': saleType,
      'subscriptionDuration': subscriptionDuration,
      'tierPrices': tierPrices,
      'purchaseTypes': purchaseTypes,
      'purchaseExpiries': purchaseExpiries,
      'purchasedUserIds': purchasedUserIds,
      'demoLinkIds': demoLinkIds,
      'demoLinkId': demoLinkId,
      'demoLinkTitle': demoLinkTitle,
      'demoLinkUrl': demoLinkUrl,
      'savedByUsers': savedByUsers,
      'sortOrder': sortOrder,
      'parentAlbumId': parentAlbumId,
      'parentAlbumTitle': parentAlbumTitle,
      'subAlbumIds': subAlbumIds,
      'videoCount': videoCount,
      'photoCount': photoCount,
      'subAlbumCount': subAlbumCount,
      'thumbnailIsPortrait': thumbnailIsPortrait,
    };
  }

  factory AlbumModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime parsedDate;
    if (map['createdAt'] is String) {
      parsedDate = DateTime.tryParse(map['createdAt']) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }

    final rawLinkIds = map['linkIds'];
    List<String> parsedLinkIds = [];
    if (rawLinkIds is List) {
      parsedLinkIds = rawLinkIds.map((e) => e.toString()).toList();
    }

    final rawPurchased = map['purchasedUserIds'];
    List<String> parsedPurchased = [];
    if (rawPurchased is List) {
      parsedPurchased = rawPurchased.map((e) => e.toString()).toList();
    }

    final rawDemoLinkIds = map['demoLinkIds'];
    List<String> parsedDemoLinkIds = [];
    if (rawDemoLinkIds is List) {
      parsedDemoLinkIds = rawDemoLinkIds.map((e) => e.toString()).toList();
    }
    final singleDemoId = map['demoLinkId'] ?? '';
    if (singleDemoId.isNotEmpty && !parsedDemoLinkIds.contains(singleDemoId)) {
      parsedDemoLinkIds.add(singleDemoId);
    }

    final rawSaved = map['savedByUsers'];
    List<String> parsedSaved = [];
    if (rawSaved is List) {
      parsedSaved = rawSaved.map((e) => e.toString()).toList();
    }

    final rawSubAlbums = map['subAlbumIds'];
    List<String> parsedSubAlbumIds = [];
    if (rawSubAlbums is List) {
      parsedSubAlbumIds = rawSubAlbums.map((e) => e.toString()).toList();
    }

    final rawExpiries = map['purchaseExpiries'];
    Map<String, String> parsedExpiries = {};
    if (rawExpiries is Map) {
      rawExpiries.forEach((key, value) {
        parsedExpiries[key.toString()] = value.toString();
      });
    }

    final rawTierPrices = map['tierPrices'];
    Map<String, double> parsedTierPrices = {};
    if (rawTierPrices is Map) {
      rawTierPrices.forEach((key, value) {
        if (value is num) {
          parsedTierPrices[key.toString()] = value.toDouble();
        }
      });
    }

    final rawPurchaseTypes = map['purchaseTypes'];
    Map<String, String> parsedPurchaseTypes = {};
    if (rawPurchaseTypes is Map) {
      rawPurchaseTypes.forEach((key, value) {
        parsedPurchaseTypes[key.toString()] = value.toString();
      });
    }

    return AlbumModel(
      id: docId,
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? 'Anonymous',
      userAvatar: map['userAvatar'] ?? '',
      title: map['title'] ?? 'Untitled Album',
      description: map['description'] ?? '',
      isPublic: map['isPublic'] ?? false,
      createdAt: parsedDate,
      coverUrl: map['coverUrl'] ?? '',
      linkIds: parsedLinkIds,
      isPaid: map['isPaid'] ?? false,
      price: (map['price'] as num?)?.toDouble() ?? 0.0,
      saleType: map['saleType'] ?? 'lifetime',
      subscriptionDuration: map['subscriptionDuration'] ?? '1_month',
      tierPrices: parsedTierPrices,
      purchaseTypes: parsedPurchaseTypes,
      purchaseExpiries: parsedExpiries,
      purchasedUserIds: parsedPurchased,
      demoLinkIds: parsedDemoLinkIds,
      demoLinkId: singleDemoId,
      demoLinkTitle: map['demoLinkTitle'] ?? '',
      demoLinkUrl: map['demoLinkUrl'] ?? '',
      savedByUsers: parsedSaved,
      sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 0,
      parentAlbumId: map['parentAlbumId'],
      parentAlbumTitle: map['parentAlbumTitle'],
      subAlbumIds: parsedSubAlbumIds,
      videoCount: (map['videoCount'] as num?)?.toInt() ?? 0,
      photoCount: (map['photoCount'] as num?)?.toInt() ?? 0,
      subAlbumCount: (map['subAlbumCount'] as num?)?.toInt() ?? 0,
      thumbnailIsPortrait: map['thumbnailIsPortrait'] as bool? ?? false,
    );
  }

  AlbumModel copyWith({
    String? id,
    String? userId,
    String? userName,
    String? userAvatar,
    String? title,
    String? description,
    bool? isPublic,
    DateTime? createdAt,
    String? coverUrl,
    List<String>? linkIds,
    bool? isPaid,
    double? price,
    String? saleType,
    String? subscriptionDuration,
    Map<String, double>? tierPrices,
    Map<String, String>? purchaseTypes,
    Map<String, String>? purchaseExpiries,
    List<String>? purchasedUserIds,
    List<String>? demoLinkIds,
    String? demoLinkId,
    String? demoLinkTitle,
    String? demoLinkUrl,
    List<String>? savedByUsers,
    int? sortOrder,
    String? parentAlbumId,
    String? parentAlbumTitle,
    List<String>? subAlbumIds,
    int? videoCount,
    int? photoCount,
    int? subAlbumCount,
    bool? thumbnailIsPortrait,
  }) {
    return AlbumModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userAvatar: userAvatar ?? this.userAvatar,
      title: title ?? this.title,
      description: description ?? this.description,
      isPublic: isPublic ?? this.isPublic,
      createdAt: createdAt ?? this.createdAt,
      coverUrl: coverUrl ?? this.coverUrl,
      linkIds: linkIds ?? this.linkIds,
      isPaid: isPaid ?? this.isPaid,
      price: price ?? this.price,
      saleType: saleType ?? this.saleType,
      subscriptionDuration: subscriptionDuration ?? this.subscriptionDuration,
      tierPrices: tierPrices ?? this.tierPrices,
      purchaseTypes: purchaseTypes ?? this.purchaseTypes,
      purchaseExpiries: purchaseExpiries ?? this.purchaseExpiries,
      purchasedUserIds: purchasedUserIds ?? this.purchasedUserIds,
      demoLinkIds: demoLinkIds ?? this.demoLinkIds,
      demoLinkId: demoLinkId ?? this.demoLinkId,
      demoLinkTitle: demoLinkTitle ?? this.demoLinkTitle,
      demoLinkUrl: demoLinkUrl ?? this.demoLinkUrl,
      savedByUsers: savedByUsers ?? this.savedByUsers,
      sortOrder: sortOrder ?? this.sortOrder,
      parentAlbumId: parentAlbumId ?? this.parentAlbumId,
      parentAlbumTitle: parentAlbumTitle ?? this.parentAlbumTitle,
      subAlbumIds: subAlbumIds ?? this.subAlbumIds,
      videoCount: videoCount ?? this.videoCount,
      photoCount: photoCount ?? this.photoCount,
      subAlbumCount: subAlbumCount ?? this.subAlbumCount,
      thumbnailIsPortrait: thumbnailIsPortrait ?? this.thumbnailIsPortrait,
    );
  }
}

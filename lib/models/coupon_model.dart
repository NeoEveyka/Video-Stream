import 'album_model.dart';

class CouponModel {
  final String id;
  final String code; // Uppercase. Starts with 'US' for User, 'AM' for Admin
  final String createdByUserId;
  final String createdByUserName;
  final bool isAdminGlobal; // true if created by Admin (AM...)
  final String discountType; // 'percentage' (e.g., 20%) or 'flat' (e.g., ₹50)
  final double discountValue; // Amount or percentage
  final DateTime? expiryDate;
  final int maxUses;
  final int usedCount;
  final bool isActive;

  CouponModel({
    required this.id,
    required this.code,
    required this.createdByUserId,
    this.createdByUserName = 'Creator',
    this.isAdminGlobal = false,
    this.discountType = 'percentage',
    required this.discountValue,
    this.expiryDate,
    this.maxUses = 100,
    this.usedCount = 0,
    this.isActive = true,
  });

  /// Validates whether coupon code satisfies naming rules
  static bool isValidCodeFormat(String code, bool isAdmin) {
    final uppercaseCode = code.trim().toUpperCase();
    if (uppercaseCode.length < 3) return false;
    if (isAdmin) {
      return uppercaseCode.startsWith('AM');
    } else {
      return uppercaseCode.startsWith('US');
    }
  }

  /// Checks whether coupon is valid for a specific album
  bool isValidForAlbum(AlbumModel album) {
    if (!isActive) return false;
    if (usedCount >= maxUses) return false;
    if (expiryDate != null && DateTime.now().isAfter(expiryDate!)) return false;

    // Admin coupon (AM...) works globally on all albums
    if (isAdminGlobal || code.toUpperCase().startsWith('AM')) {
      return true;
    }

    // User coupon (US...) works ONLY on albums created by the coupon owner
    return createdByUserId == album.userId;
  }

  /// Calculates final price after applying coupon
  double calculateDiscountedPrice(double originalPrice) {
    if (discountType == 'percentage') {
      final discount = (originalPrice * (discountValue / 100));
      final finalPrice = originalPrice - discount;
      return finalPrice < 0 ? 0 : finalPrice;
    } else {
      final finalPrice = originalPrice - discountValue;
      return finalPrice < 0 ? 0 : finalPrice;
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'code': code.toUpperCase(),
      'createdByUserId': createdByUserId,
      'createdByUserName': createdByUserName,
      'isAdminGlobal': isAdminGlobal,
      'discountType': discountType,
      'discountValue': discountValue,
      'expiryDate': expiryDate?.toIso8601String(),
      'maxUses': maxUses,
      'usedCount': usedCount,
      'isActive': isActive,
    };
  }

  factory CouponModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime? parsedExpiry;
    if (map['expiryDate'] is String) {
      parsedExpiry = DateTime.tryParse(map['expiryDate']);
    }

    return CouponModel(
      id: docId,
      code: (map['code'] ?? '').toString().toUpperCase(),
      createdByUserId: map['createdByUserId'] ?? '',
      createdByUserName: map['createdByUserName'] ?? 'User',
      isAdminGlobal: map['isAdminGlobal'] ?? false,
      discountType: map['discountType'] ?? 'percentage',
      discountValue: (map['discountValue'] as num?)?.toDouble() ?? 0.0,
      expiryDate: parsedExpiry,
      maxUses: (map['maxUses'] as num?)?.toInt() ?? 100,
      usedCount: (map['usedCount'] as num?)?.toInt() ?? 0,
      isActive: map['isActive'] ?? true,
    );
  }

  CouponModel copyWith({
    String? id,
    String? code,
    String? createdByUserId,
    String? createdByUserName,
    bool? isAdminGlobal,
    String? discountType,
    double? discountValue,
    DateTime? expiryDate,
    int? maxUses,
    int? usedCount,
    bool? isActive,
  }) {
    return CouponModel(
      id: id ?? this.id,
      code: code ?? this.code,
      createdByUserId: createdByUserId ?? this.createdByUserId,
      createdByUserName: createdByUserName ?? this.createdByUserName,
      isAdminGlobal: isAdminGlobal ?? this.isAdminGlobal,
      discountType: discountType ?? this.discountType,
      discountValue: discountValue ?? this.discountValue,
      expiryDate: expiryDate ?? this.expiryDate,
      maxUses: maxUses ?? this.maxUses,
      usedCount: usedCount ?? this.usedCount,
      isActive: isActive ?? this.isActive,
    );
  }
}

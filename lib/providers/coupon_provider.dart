import 'dart:async';
import 'package:flutter/material.dart';
import '../models/album_model.dart';
import '../models/coupon_model.dart';

/// Coupon Provider managing User & Admin Promo Coupons
class CouponProvider extends ChangeNotifier {
  final List<CouponModel> _userCoupons = [];
  final List<CouponModel> _adminCoupons = [];
  bool _isLoading = false;

  List<CouponModel> get userCoupons => _userCoupons;
  List<CouponModel> get adminCoupons => _adminCoupons;
  bool get isLoading => _isLoading;

  /// Listen to current user's generated coupons
  Future<void> listenToUserCoupons(String userId) async {
    if (userId.isEmpty) return;
  }

  /// Listen to Admin Global Coupons
  Future<void> listenToAdminCoupons() async {}

  /// Create a new Coupon (Validates code format: US... for User, AM... for Admin)
  Future<String?> createCoupon(CouponModel coupon, bool isAdmin) async {
    final codeUpper = coupon.code.trim().toUpperCase();

    if (isAdmin) {
      if (!codeUpper.startsWith('AM')) {
        return "Admin coupon code MUST start with 'AM' (e.g. AMVIP50)";
      }
    } else {
      if (!codeUpper.startsWith('US')) {
        return "User coupon code MUST start with 'US' (e.g. US50OFF)";
      }
    }

    _isLoading = true;
    notifyListeners();

    try {
      final finalCoupon = CouponModel(
        id: codeUpper,
        code: codeUpper,
        createdByUserId: coupon.createdByUserId,
        createdByUserName: coupon.createdByUserName,
        isAdminGlobal: isAdmin,
        discountType: coupon.discountType,
        discountValue: coupon.discountValue,
        expiryDate: coupon.expiryDate,
        maxUses: coupon.maxUses,
        usedCount: 0,
        isActive: true,
      );

      if (isAdmin) {
        _adminCoupons.removeWhere((c) => c.code == codeUpper);
        _adminCoupons.insert(0, finalCoupon);
      } else {
        _userCoupons.removeWhere((c) => c.code == codeUpper);
        _userCoupons.insert(0, finalCoupon);
      }

      _isLoading = false;
      notifyListeners();
      return null;
    } catch (e) {
      debugPrint("createCoupon Error: $e");
      _isLoading = false;
      notifyListeners();
      return "Failed to create coupon: $e";
    }
  }

  /// Validate & Apply Coupon code for an Album Purchase
  Future<({CouponModel? coupon, String? error})> validateCoupon({
    required String code,
    required AlbumModel album,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      return (coupon: null, error: "Please enter a coupon code");
    }

    try {
      CouponModel? coupon;

      // Check local cache
      coupon ??= _adminCoupons.cast<CouponModel?>().firstWhere(
            (c) => c?.code == cleanCode,
            orElse: () => _userCoupons.cast<CouponModel?>().firstWhere(
                  (c) => c?.code == cleanCode,
                  orElse: () => null,
                ),
          );

      if (coupon == null) {
        return (coupon: null, error: "Invalid coupon code '$cleanCode'");
      }

      if (!coupon.isActive) {
        return (coupon: null, error: "This coupon is currently inactive.");
      }

      if (coupon.usedCount >= coupon.maxUses) {
        return (coupon: null, error: "Coupon usage limit reached.");
      }

      if (coupon.expiryDate != null &&
          DateTime.now().isAfter(coupon.expiryDate!)) {
        return (coupon: null, error: "This coupon has expired.");
      }

      if (cleanCode.startsWith('US')) {
        if (coupon.createdByUserId != album.userId) {
          return (
            coupon: null,
            error:
                "User coupon '$cleanCode' is only valid for albums created by ${coupon.createdByUserName}."
          );
        }
      }

      if (!coupon.isValidForAlbum(album)) {
        return (coupon: null, error: "Coupon is not applicable to this album.");
      }

      return (coupon: coupon, error: null);
    } catch (e) {
      debugPrint("validateCoupon Error: $e");
      return (coupon: null, error: "Error checking coupon code.");
    }
  }

  /// Increment coupon usage count after successful purchase
  Future<void> incrementCouponUses(String couponCode) async {
    try {
      final codeUpper = couponCode.toUpperCase();
      for (int i = 0; i < _userCoupons.length; i++) {
        if (_userCoupons[i].code == codeUpper) {
          _userCoupons[i] = _userCoupons[i].copyWith(
            usedCount: _userCoupons[i].usedCount + 1,
          );
        }
      }
      for (int i = 0; i < _adminCoupons.length; i++) {
        if (_adminCoupons[i].code == codeUpper) {
          _adminCoupons[i] = _adminCoupons[i].copyWith(
            usedCount: _adminCoupons[i].usedCount + 1,
          );
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint("incrementCouponUses Error: $e");
    }
  }
}

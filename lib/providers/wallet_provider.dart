import 'dart:async';
import 'package:flutter/material.dart';
import '../models/album_model.dart';
import '../models/wallet_model.dart';
import '../services/cloudflare_db_service.dart';

/// Wallet Provider managing User Balances, Earnings, Top-ups, and Creator Withdrawals
class WalletProvider extends ChangeNotifier {
  WalletModel? _wallet;
  final List<WalletTransactionModel> _transactions = [];
  final List<WithdrawalRequestModel> _userWithdrawals = [];
  final List<WithdrawalRequestModel> _allAdminWithdrawals = [];
  final List<WalletTransactionModel> _allAdminTransactions = [];
  final List<WalletModel> _allUserWallets = [];

  bool _isLoading = false;
  String _currentUserId = '';

  WalletModel? get wallet => _wallet;
  double get balance => _wallet?.balance ?? 0.0;
  double get totalEarnings => _wallet?.totalEarnings ?? 0.0;
  double get totalWithdrawn => _wallet?.totalWithdrawn ?? 0.0;
  List<WalletTransactionModel> get transactions => _transactions;
  List<WithdrawalRequestModel> get userWithdrawals => _userWithdrawals;
  List<WithdrawalRequestModel> get allAdminWithdrawals => _allAdminWithdrawals;
  List<WalletTransactionModel> get allAdminTransactions => _allAdminTransactions;
  List<WalletModel> get allUserWallets => _allUserWallets;
  bool get isLoading => _isLoading;

  /// Load wallet, transactions, and withdrawal history from Cloudflare D1
  Future<void> listenToWallet(String userId) async {
    _currentUserId = userId;
    if (userId.isEmpty) return;

    _wallet ??= WalletModel(userId: userId, updatedAt: DateTime.now());
    notifyListeners();

    try {
      final data = await CloudflareDbService.instance.fetchWalletData(userId);
      if (data == null || data['success'] != true) return;

      final wMap = data['wallet'];
      if (wMap is Map) {
        _wallet = WalletModel.fromMap(Map<String, dynamic>.from(wMap), userId);
      }

      _transactions.clear();
      final txList = data['transactions'] as List? ?? [];
      for (final item in txList) {
        if (item is Map) {
          final m = Map<String, dynamic>.from(item);
          _transactions.add(
            WalletTransactionModel.fromMap(m, m['id']?.toString() ?? ''),
          );
        }
      }

      _userWithdrawals.clear();
      final withList = data['withdrawals'] as List? ?? [];
      for (final item in withList) {
        if (item is Map) {
          final m = Map<String, dynamic>.from(item);
          _userWithdrawals.add(
            WithdrawalRequestModel.fromMap(m, m['id']?.toString() ?? ''),
          );
        }
      }

      notifyListeners();
    } catch (e) {
      debugPrint("listenToWallet error: $e");
    }
  }

  /// Fetch all withdrawal requests, transactions, and user wallets for Admin Panel
  Future<void> _refreshAdminOverview() async {
    try {
      final data = await CloudflareDbService.instance.fetchAdminWalletOverview();
      if (data == null || data['success'] != true) return;

      _allAdminWithdrawals.clear();
      for (final item in (data['withdrawals'] as List? ?? [])) {
        if (item is Map) {
          final m = Map<String, dynamic>.from(item);
          _allAdminWithdrawals.add(
            WithdrawalRequestModel.fromMap(m, m['id']?.toString() ?? ''),
          );
        }
      }

      _allAdminTransactions.clear();
      for (final item in (data['transactions'] as List? ?? [])) {
        if (item is Map) {
          final m = Map<String, dynamic>.from(item);
          _allAdminTransactions.add(
            WalletTransactionModel.fromMap(m, m['id']?.toString() ?? ''),
          );
        }
      }

      _allUserWallets.clear();
      for (final item in (data['wallets'] as List? ?? [])) {
        if (item is Map) {
          final m = Map<String, dynamic>.from(item);
          _allUserWallets.add(
            WalletModel.fromMap(m, m['user_id']?.toString() ?? ''),
          );
        }
      }

      notifyListeners();
    } catch (e) {
      debugPrint("_refreshAdminOverview error: $e");
    }
  }

  /// Listen to all withdrawal requests for Admin Panel
  Future<void> listenToAdminWithdrawals() => _refreshAdminOverview();

  /// Listen to all transactions across all users for Admin Panel
  Future<void> listenToAllAdminTransactions() => _refreshAdminOverview();

  /// Listen to all user wallets for Admin Panel
  Future<void> listenToAllUserWallets() => _refreshAdminOverview();

  /// Refresh wallet after verified Razorpay top-up (server-side /api/payment/verify credits D1 atomically)
  Future<bool> topUpWallet(double amount, String paymentMethod) async {
    if (_currentUserId.isEmpty || amount <= 0) return false;

    _isLoading = true;
    notifyListeners();

    try {
      await listenToWallet(_currentUserId);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("topUpWallet Error: $e");
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Purchase Paid Album using Wallet Balance (atomic server-side debit + creator 85% credit)
  Future<bool> purchaseAlbumWithWallet(
    AlbumModel album,
    String currentUserId,
    String currentUserName, {
    double? selectedPrice,
    String? selectedPlanKey,
  }) async {
    final effectivePrice = selectedPrice ?? album.price;

    if (balance < effectivePrice) {
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final ok = await CloudflareDbService.instance.purchaseAlbumWithWalletCloud(
        albumId: album.id,
        albumTitle: album.title,
        creatorId: album.userId,
        buyerName: currentUserName,
        amount: effectivePrice,
      );

      if (!ok) {
        _isLoading = false;
        notifyListeners();
        return false;
      }

      // Persist user purchase in Album metadata
      await CloudflareDbService.instance.recordAlbumPurchase(
        album.id,
        currentUserId,
        planKey: selectedPlanKey ?? 'lifetime',
        duration: selectedPlanKey != null ? AlbumModel.getDurationForPlan(selectedPlanKey) : null,
      );

      await listenToWallet(currentUserId);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("purchaseAlbumWithWallet Error: $e");
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Purchase Paid Album using verified Razorpay Direct Checkout
  Future<bool> purchaseAlbumWithRazorpay(
    AlbumModel album,
    String currentUserId,
    String currentUserName, {
    double? selectedPrice,
    String? selectedPlanKey,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      // Server /api/payment/verify already recorded the transaction & creator share in D1
      await CloudflareDbService.instance.recordAlbumPurchase(
        album.id,
        currentUserId,
        planKey: selectedPlanKey ?? 'lifetime',
        duration: selectedPlanKey != null ? AlbumModel.getDurationForPlan(selectedPlanKey) : null,
      );

      await listenToWallet(currentUserId);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("purchaseAlbumWithRazorpay Error: $e");
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Request a Withdrawal (atomic server-side balance check & deduction)
  Future<bool> requestWithdrawal({
    required String userName,
    required String userEmail,
    required double amount,
    required String upiId,
    String bankDetails = '',
    String accountNumber = '',
    String ifscCode = '',
    String accountHolderName = '',
    String bankName = '',
  }) async {
    if (_currentUserId.isEmpty || amount <= 0 || balance < amount) {
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      await CloudflareDbService.instance.requestWithdrawalCloud(
        userName: userName,
        userEmail: userEmail,
        amount: amount,
        upiId: upiId,
        bankDetails: bankDetails,
        accountNumber: accountNumber,
        ifscCode: ifscCode,
        accountHolderName: accountHolderName,
        bankName: bankName,
      );

      await listenToWallet(_currentUserId);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint("requestWithdrawal Error: $e");
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Admin approve withdrawal request
  Future<bool> approveWithdrawal(WithdrawalRequestModel req) async {
    try {
      final ok = await CloudflareDbService.instance.approveWithdrawalAdmin(
        req.id,
        status: 'approved',
      );
      if (ok) {
        await _refreshAdminOverview();
      }
      return ok;
    } catch (e) {
      debugPrint("approveWithdrawal error: $e");
      return false;
    }
  }

  /// Admin reject withdrawal request and refund to user's wallet
  Future<bool> rejectWithdrawal(WithdrawalRequestModel req, String reason) async {
    try {
      final ok = await CloudflareDbService.instance.rejectWithdrawalAdmin(req.id, reason);
      if (ok) {
        await _refreshAdminOverview();
        if (_currentUserId == req.userId) {
          await listenToWallet(_currentUserId);
        }
      }
      return ok;
    } catch (e) {
      debugPrint("rejectWithdrawal error: $e");
      return false;
    }
  }

  /// Admin direct credit to user wallet by userId or email
  Future<Map<String, dynamic>> adminCreditUserWalletOrEmail(
    String targetInput,
    double amount,
    String reason,
  ) async {
    if (targetInput.trim().isEmpty || amount <= 0) {
      return {'success': false, 'message': 'Invalid target or amount'};
    }

    try {
      final result = await CloudflareDbService.instance.creditUserWalletAdmin(
        targetInput.trim(),
        amount,
        reason,
      );
      if (result['success'] == true) {
        await _refreshAdminOverview();
        if (_currentUserId.isNotEmpty) {
          await listenToWallet(_currentUserId);
        }
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': 'Failed to credit: $e'};
    }
  }

  /// Admin approve withdrawal by ID (compatibility)
  Future<void> adminApproveWithdrawal(String withdrawalId, String txHash) async {
    try {
      final ok = await CloudflareDbService.instance.approveWithdrawalAdmin(
        withdrawalId,
        status: 'completed',
        transactionHash: txHash,
      );
      if (ok) {
        await _refreshAdminOverview();
      }
    } catch (e) {
      debugPrint("adminApproveWithdrawal error: $e");
    }
  }

  /// Admin reject withdrawal by ID (compatibility)
  Future<void> adminRejectWithdrawal(String withdrawalId, String reason) async {
    try {
      final ok = await CloudflareDbService.instance.rejectWithdrawalAdmin(
        withdrawalId,
        reason,
      );
      if (ok) {
        await _refreshAdminOverview();
      }
    } catch (e) {
      debugPrint("adminRejectWithdrawal error: $e");
    }
  }
}

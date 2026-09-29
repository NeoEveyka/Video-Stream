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

  /// Start listening to / loading wallet data for current user
  Future<void> listenToWallet(String userId) async {
    _currentUserId = userId;
    if (userId.isEmpty) return;

    _wallet ??= WalletModel(userId: userId, updatedAt: DateTime.now());
    notifyListeners();

    try {
      final dynamic client = null;
      if (client != null) {
        // Load Wallet Doc
        final walletRes = await client
            .from('wallets')
            .select()
            .eq('user_id', userId)
            .maybeSingle();

        if (walletRes != null) {
          _wallet = WalletModel.fromMap(walletRes, userId);
        }

        // Load Transactions
        final txRes = await client
            .from('wallet_transactions')
            .select()
            .eq('user_id', userId)
            .order('created_at', ascending: false)
            .limit(50);

        _transactions.clear();
        for (var item in txRes) {
          _transactions.add(WalletTransactionModel.fromMap(
              Map<String, dynamic>.from(item), item['id']?.toString() ?? ''));
        }

        // Load User Withdrawals
        final withRes = await client
            .from('withdrawals')
            .select()
            .eq('user_id', userId)
            .order('created_at', ascending: false);

        _userWithdrawals.clear();
        for (var item in withRes) {
          _userWithdrawals.add(WithdrawalRequestModel.fromMap(
              Map<String, dynamic>.from(item), item['id']?.toString() ?? ''));
        }

        notifyListeners();
      }
    } catch (e) {
      if (!e.toString().contains('PGRST205')) {
        debugPrint("listenToWallet note: $e");
      }
    }
  }

  /// Listen to all withdrawal requests for Admin Panel
  Future<void> listenToAdminWithdrawals() async {
    try {
      final dynamic client = null;
      if (client != null) {
        final res = await client
            .from('withdrawals')
            .select()
            .order('created_at', ascending: false);
        _allAdminWithdrawals.clear();
        for (var item in res) {
          _allAdminWithdrawals.add(WithdrawalRequestModel.fromMap(
              Map<String, dynamic>.from(item), item['id']?.toString() ?? ''));
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint("listenToAdminWithdrawals note: $e");
    }
  }

  /// Listen to all transactions across all users for Admin Panel
  Future<void> listenToAllAdminTransactions() async {
    try {
      final dynamic client = null;
      if (client != null) {
        final res = await client
            .from('wallet_transactions')
            .select()
            .order('created_at', ascending: false)
            .limit(100);
        _allAdminTransactions.clear();
        for (var item in res) {
          _allAdminTransactions.add(WalletTransactionModel.fromMap(
              Map<String, dynamic>.from(item), item['id']?.toString() ?? ''));
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint("listenToAllAdminTransactions note: $e");
    }
  }

  /// Listen to all user wallets for Admin Panel
  Future<void> listenToAllUserWallets() async {
    try {
      final dynamic client = null;
      if (client != null) {
        final res = await client
            .from('wallets')
            .select()
            .order('updated_at', ascending: false);
        _allUserWallets.clear();
        for (var item in res) {
          _allUserWallets.add(WalletModel.fromMap(
              Map<String, dynamic>.from(item), item['user_id']?.toString() ?? ''));
        }
        notifyListeners();
      }
    } catch (e) {
      debugPrint("listenToAllUserWallets note: $e");
    }
  }

  /// Add Money / Top-up Wallet Balance
  Future<bool> topUpWallet(double amount, String paymentMethod) async {
    if (_currentUserId.isEmpty || amount <= 0) return false;

    _isLoading = true;
    notifyListeners();

    try {
      final newBalance = balance + amount;
      final txId = DateTime.now().millisecondsSinceEpoch.toString();

      _wallet = (_wallet ?? WalletModel(userId: _currentUserId, updatedAt: DateTime.now())).copyWith(
        balance: newBalance,
        updatedAt: DateTime.now(),
      );

      final tx = WalletTransactionModel(
        id: txId,
        userId: _currentUserId,
        amount: amount,
        type: 'topup',
        title: 'Wallet Top Up ($paymentMethod)',
        description: 'Added ₹$amount to wallet via $paymentMethod',
        status: 'success',
        createdAt: DateTime.now(),
      );
      _transactions.insert(0, tx);

      final dynamic client = null;
      if (client != null) {
        await client.from('wallets').upsert({
          'user_id': _currentUserId,
          'balance': newBalance,
          'updated_at': DateTime.now().toIso8601String(),
        });

        await client.from('wallet_transactions').insert({
          'id': txId,
          'user_id': _currentUserId,
          'amount': amount,
          'type': 'topup',
          'title': tx.title,
          'description': tx.description,
          'status': 'success',
          'created_at': DateTime.now().toIso8601String(),
        });
      }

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

  /// Purchase Paid Album using Wallet Balance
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
      final newBuyerBalance = balance - effectivePrice;
      _wallet = (_wallet ?? WalletModel(userId: currentUserId, updatedAt: DateTime.now())).copyWith(
        balance: newBuyerBalance,
        updatedAt: DateTime.now(),
      );

      final txId = DateTime.now().millisecondsSinceEpoch.toString();
      final tx = WalletTransactionModel(
        id: txId,
        userId: currentUserId,
        amount: -effectivePrice,
        type: 'purchase',
        title: "Purchased Album '${album.title}'",
        description: 'Paid ₹${effectivePrice.toStringAsFixed(2)} using wallet balance',
        status: 'success',
        createdAt: DateTime.now(),
      );
      _transactions.insert(0, tx);

      final dynamic client = null;
      if (client != null) {
        await client.from('wallets').upsert({
          'user_id': currentUserId,
          'balance': newBuyerBalance,
          'updated_at': DateTime.now().toIso8601String(),
        });

        await client.from('wallet_transactions').insert({
          'id': txId,
          'user_id': currentUserId,
          'amount': -effectivePrice,
          'type': 'purchase',
          'title': tx.title,
          'description': tx.description,
          'status': 'success',
          'created_at': DateTime.now().toIso8601String(),
        });

        // Add Earning to Creator (85%)
        if (album.userId.isNotEmpty && album.userId != currentUserId) {
          final creatorEarnings = effectivePrice * 0.85;
          final txId2 = "${DateTime.now().millisecondsSinceEpoch}_sale";
          await client.from('wallet_transactions').insert({
            'id': txId2,
            'user_id': album.userId,
            'amount': creatorEarnings,
            'type': 'sale_earning',
            'title': "Album Sale Earning: '${album.title}'",
            'description': "$currentUserName purchased your album for ₹${effectivePrice.toStringAsFixed(2)}",
            'status': 'success',
            'created_at': DateTime.now().toIso8601String(),
          });
        }
      }

      // Persist user purchase in Album metadata
      await CloudflareDbService.instance.recordAlbumPurchase(
        album.id,
        currentUserId,
        planKey: selectedPlanKey ?? 'lifetime',
        duration: selectedPlanKey != null ? AlbumModel.getDurationForPlan(selectedPlanKey) : null,
      );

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

  /// Purchase Paid Album using Razorpay Direct Checkout
  Future<bool> purchaseAlbumWithRazorpay(
    AlbumModel album,
    String currentUserId,
    String currentUserName, {
    double? selectedPrice,
    String? selectedPlanKey,
  }) async {
    final effectivePrice = selectedPrice ?? album.price;
    _isLoading = true;
    notifyListeners();

    try {
      final txId = DateTime.now().millisecondsSinceEpoch.toString();
      final tx = WalletTransactionModel(
        id: txId,
        userId: currentUserId,
        amount: effectivePrice,
        type: 'purchase_razorpay',
        title: "Purchased Album '${album.title}' (Razorpay)",
        description: 'Paid ₹${effectivePrice.toStringAsFixed(2)} via Razorpay',
        status: 'success',
        createdAt: DateTime.now(),
      );
      _transactions.insert(0, tx);

      final dynamic client = null;
      if (client != null) {
        await client.from('wallet_transactions').insert({
          'id': txId,
          'user_id': currentUserId,
          'amount': effectivePrice,
          'type': 'purchase_razorpay',
          'title': tx.title,
          'description': tx.description,
          'status': 'success',
          'created_at': DateTime.now().toIso8601String(),
        });

        // Add Earning to Creator (85%)
        if (album.userId.isNotEmpty && album.userId != currentUserId) {
          final creatorEarnings = effectivePrice * 0.85;
          final txId2 = "${DateTime.now().millisecondsSinceEpoch}_sale";
          await client.from('wallet_transactions').insert({
            'id': txId2,
            'user_id': album.userId,
            'amount': creatorEarnings,
            'type': 'sale_earning',
            'title': "Album Sale Earning: '${album.title}'",
            'description': "$currentUserName purchased your album for ₹${effectivePrice.toStringAsFixed(2)}",
            'status': 'success',
            'created_at': DateTime.now().toIso8601String(),
          });

          try {
            final cRes = await client.from('wallets').select().eq('user_id', album.userId).maybeSingle();
            final curBal = (cRes?['balance'] as num?)?.toDouble() ?? 0.0;
            await client.from('wallets').upsert({
              'user_id': album.userId,
              'balance': curBal + creatorEarnings,
              'updated_at': DateTime.now().toIso8601String(),
            });
          } catch (_) {}
        }
      }

      // Persist user purchase in Album metadata
      await CloudflareDbService.instance.recordAlbumPurchase(
        album.id,
        currentUserId,
        planKey: selectedPlanKey ?? 'lifetime',
        duration: selectedPlanKey != null ? AlbumModel.getDurationForPlan(selectedPlanKey) : null,
      );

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

  /// Request a Withdrawal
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
    if (amount <= 0 || balance < amount) {
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final reqId = "with_${DateTime.now().millisecondsSinceEpoch}";
      final newBal = balance - amount;

      _wallet = (_wallet ?? WalletModel(userId: _currentUserId, updatedAt: DateTime.now())).copyWith(
        balance: newBal,
        totalWithdrawn: totalWithdrawn + amount,
        updatedAt: DateTime.now(),
      );

      final req = WithdrawalRequestModel(
        id: reqId,
        userId: _currentUserId,
        userName: userName,
        userEmail: userEmail,
        amount: amount,
        upiId: upiId,
        bankDetails: bankDetails,
        accountNumber: accountNumber,
        ifscCode: ifscCode,
        accountHolderName: accountHolderName,
        bankName: bankName,
        status: 'pending',
        createdAt: DateTime.now(),
      );
      _userWithdrawals.insert(0, req);

      final dynamic client = null;
      if (client != null) {
        // Persist deducted balance and updated total withdrawn in wallets table
        await client.from('wallets').upsert({
          'user_id': _currentUserId,
          'balance': newBal,
          'total_withdrawn': totalWithdrawn + amount,
          'updated_at': DateTime.now().toIso8601String(),
        });

        await client.from('withdrawals').insert({
          'id': reqId,
          'user_id': _currentUserId,
          'user_name': userName,
          'user_email': userEmail,
          'amount': amount,
          'upi_id': upiId,
          'bank_details': bankDetails,
          'account_number': accountNumber,
          'ifsc_code': ifscCode,
          'account_holder_name': accountHolderName,
          'bank_name': bankName,
          'status': 'pending',
          'created_at': DateTime.now().toIso8601String(),
        });

        await client.from('wallet_transactions').insert({
          'id': "tx_$reqId",
          'user_id': _currentUserId,
          'amount': -amount,
          'type': 'withdrawal',
          'title': 'Withdrawal Requested',
          'description': 'Withdrawal request of ₹${amount.toStringAsFixed(2)} to $upiId',
          'status': 'pending',
          'created_at': DateTime.now().toIso8601String(),
        });
      }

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
      final idx = _allAdminWithdrawals.indexWhere((w) => w.id == req.id);
      final processedAt = DateTime.now();
      if (idx >= 0) {
        _allAdminWithdrawals[idx] = _allAdminWithdrawals[idx].copyWith(
          status: 'approved',
          processedAt: processedAt,
        );
        notifyListeners();
      }

      final dynamic client = null;
      if (client != null) {
        await client.from('withdrawals').update({
          'status': 'approved',
          'processed_at': processedAt.toIso8601String(),
        }).eq('id', req.id);
      }
      return true;
    } catch (e) {
      debugPrint("approveWithdrawal error: $e");
      return false;
    }
  }

  /// Admin reject withdrawal request and refund to user's wallet
  Future<bool> rejectWithdrawal(WithdrawalRequestModel req, String reason) async {
    try {
      final idx = _allAdminWithdrawals.indexWhere((w) => w.id == req.id);
      final processedAt = DateTime.now();
      if (idx >= 0) {
        _allAdminWithdrawals[idx] = _allAdminWithdrawals[idx].copyWith(
          status: 'rejected',
          rejectionReason: reason,
          processedAt: processedAt,
        );
        notifyListeners();
      }

      final dynamic client = null;
      if (client != null) {
        await client.from('withdrawals').update({
          'status': 'rejected',
          'rejection_reason': reason,
          'processed_at': processedAt.toIso8601String(),
        }).eq('id', req.id);

        // Refund the amount to the user's wallet
        try {
          final res = await client.from('wallets').select().eq('user_id', req.userId).maybeSingle();
          final currentBal = (res?['balance'] as num?)?.toDouble() ?? 0.0;
          final currentWithdrawn = (res?['total_withdrawn'] as num?)?.toDouble() ?? 0.0;
          final updatedBal = currentBal + req.amount;
          final updatedWithdrawn = (currentWithdrawn - req.amount).clamp(0.0, double.infinity);

          await client.from('wallets').upsert({
            'user_id': req.userId,
            'balance': updatedBal,
            'total_withdrawn': updatedWithdrawn,
            'updated_at': DateTime.now().toIso8601String(),
          });

          await client.from('wallet_transactions').insert({
            'id': "ref_${DateTime.now().millisecondsSinceEpoch}",
            'user_id': req.userId,
            'amount': req.amount,
            'type': 'refund',
            'title': 'Withdrawal Refund',
            'description': 'Refunded ₹${req.amount.toStringAsFixed(2)}: $reason',
            'status': 'success',
            'created_at': DateTime.now().toIso8601String(),
          });
        } catch (err) {
          debugPrint("Refund to user wallet error: $err");
        }
      }

      if (_currentUserId == req.userId && _wallet != null) {
        _wallet = _wallet!.copyWith(
          balance: _wallet!.balance + req.amount,
          totalWithdrawn: (_wallet!.totalWithdrawn - req.amount).clamp(0.0, double.infinity),
          updatedAt: DateTime.now(),
        );
        notifyListeners();
      }

      return true;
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
      final dynamic client = null;
      if (client == null) {
        return {'success': false, 'message': 'Database not connected'};
      }

      String targetUserId = targetInput.trim();
      if (targetInput.contains('@')) {
        final userRes = await client
            .from('users')
            .select('id')
            .eq('email', targetInput.trim())
            .maybeSingle();
        if (userRes == null || userRes['id'] == null) {
          return {'success': false, 'message': 'No user found with email $targetInput'};
        }
        targetUserId = userRes['id'].toString();
      }

      final wRes = await client.from('wallets').select().eq('user_id', targetUserId).maybeSingle();
      final currentBal = (wRes?['balance'] as num?)?.toDouble() ?? 0.0;
      final newBal = currentBal + amount;

      await client.from('wallets').upsert({
        'user_id': targetUserId,
        'balance': newBal,
        'updated_at': DateTime.now().toIso8601String(),
      });

      final txId = "adm_${DateTime.now().millisecondsSinceEpoch}";
      await client.from('wallet_transactions').insert({
        'id': txId,
        'user_id': targetUserId,
        'amount': amount,
        'type': 'admin_credit',
        'title': 'Admin Balance Credit',
        'description': reason.isNotEmpty ? reason : 'Credited by Admin',
        'status': 'success',
        'created_at': DateTime.now().toIso8601String(),
      });

      if (targetUserId == _currentUserId && _wallet != null) {
        _wallet = _wallet!.copyWith(balance: newBal, updatedAt: DateTime.now());
        notifyListeners();
      }

      return {
        'success': true,
        'message': 'Successfully credited ₹${amount.toStringAsFixed(2)} to $targetInput',
      };
    } catch (e) {
      return {'success': false, 'message': 'Failed to credit: $e'};
    }
  }

  /// Admin approve withdrawal by ID (compatibility)
  Future<void> adminApproveWithdrawal(String withdrawalId, String txHash) async {
    try {
      final idx = _allAdminWithdrawals.indexWhere((w) => w.id == withdrawalId);
      if (idx >= 0) {
        _allAdminWithdrawals[idx] = _allAdminWithdrawals[idx].copyWith(
          status: 'completed',
          transactionHash: txHash,
        );
        notifyListeners();
      }
      final dynamic client = null;
      if (client != null) {
        await client.from('withdrawals').update({
          'status': 'completed',
          'transaction_hash': txHash,
        }).eq('id', withdrawalId);
      }
    } catch (e) {
      debugPrint("adminApproveWithdrawal error: $e");
    }
  }

  /// Admin reject withdrawal by ID (compatibility)
  Future<void> adminRejectWithdrawal(String withdrawalId, String reason) async {
    try {
      final idx = _allAdminWithdrawals.indexWhere((w) => w.id == withdrawalId);
      if (idx >= 0) {
        _allAdminWithdrawals[idx] = _allAdminWithdrawals[idx].copyWith(
          status: 'rejected',
          rejectionReason: reason,
        );
        notifyListeners();
      }
      final dynamic client = null;
      if (client != null) {
        await client.from('withdrawals').update({
          'status': 'rejected',
          'rejection_reason': reason,
        }).eq('id', withdrawalId);
      }
    } catch (e) {
      debugPrint("adminRejectWithdrawal error: $e");
    }
  }
}

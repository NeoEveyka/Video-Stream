import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';
import 'cloudflare_auth_service.dart';
import 'cloudflare_db_service.dart';

class RazorpayConfigModel {
  final String keyId;
  final bool isEnabled;

  RazorpayConfigModel({
    this.keyId = '',
    this.isEnabled = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'keyId': keyId,
      'isEnabled': isEnabled,
      'updatedAt': DateTime.now().toIso8601String(),
    };
  }

  factory RazorpayConfigModel.fromMap(Map<String, dynamic>? map) {
    if (map == null) return RazorpayConfigModel();
    return RazorpayConfigModel(
      keyId: map['keyId'] ?? '',
      isEnabled: map['isEnabled'] ?? false,
    );
  }

  bool get isValid => keyId.trim().isNotEmpty;
}

class RazorpayCheckoutResult {
  final bool success;
  final String message;
  final String? paymentId;
  final String? orderId;
  final String? signature;

  RazorpayCheckoutResult({
    required this.success,
    required this.message,
    this.paymentId,
    this.orderId,
    this.signature,
  });
}

class RazorpayService {
  static const String _prefsKey = 'razorpay_config_v1';

  /// Get current Razorpay configuration from SharedPreferences or Cloudflare D1 remote config
  static Future<RazorpayConfigModel> getConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        final localCfg = RazorpayConfigModel.fromMap(jsonDecode(raw) as Map<String, dynamic>);
        if (localCfg.isValid) return localCfg;
      }
    } catch (e) {
      debugPrint('RazorpayService.getConfig local error: $e');
    }

    // Remote sync from Cloudflare app_settings
    try {
      final settings = await CloudflareDbService.instance.getAppSettings();
      final rawVal = settings['razorpay_config'];
      if (rawVal != null) {
        final decoded = jsonDecode(rawVal);
        if (decoded is Map) {
          final remoteCfg = RazorpayConfigModel.fromMap(Map<String, dynamic>.from(decoded));
          if (remoteCfg.isValid) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefsKey, jsonEncode(remoteCfg.toMap()));
            return remoteCfg;
          }
        }
      }
    } catch (e) {
      debugPrint('RazorpayService.getConfig remote sync error: $e');
    }

    return RazorpayConfigModel();
  }

  /// Save / Update Razorpay configuration in SharedPreferences and sync to Cloudflare
  static Future<void> saveConfig(RazorpayConfigModel config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(config.toMap()));
    } catch (e) {
      debugPrint('RazorpayService.saveConfig local error: $e');
    }

    try {
      await CloudflareDbService.instance.saveAppSetting('razorpay_config', jsonEncode(config.toMap()));
    } catch (e) {
      debugPrint('RazorpayService.saveConfig remote sync error: $e');
    }
  }

  /// Launches Official Razorpay Payment SDK Gateway with Server-Side Order Creation & Signature Verification
  static Future<RazorpayCheckoutResult> processPayment({
    required double amount,
    required String userEmail,
    required String userName,
    required String description,
    String purpose = 'wallet_topup',
    String albumId = '',
    String albumTitle = '',
    String creatorId = '',
  }) async {
    final config = await getConfig();

    if (!config.isEnabled) {
      return RazorpayCheckoutResult(
        success: false,
        message: "Razorpay Gateway is turned OFF by Admin.",
      );
    }

    if (!config.isValid) {
      return RazorpayCheckoutResult(
        success: false,
        message: "Razorpay Key ID is not configured in Admin Panel.",
      );
    }

    final token = CloudflareAuthService.instance.jwtToken;
    if (token == null || token.isEmpty) {
      return RazorpayCheckoutResult(
        success: false,
        message: "Please sign in again before making a payment.",
      );
    }

    final baseUrl = AppConstants.cfWorkerHost.replaceAll(RegExp(r'/+$'), '');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };

    // 1. Create authenticated Razorpay Order on server
    String serverOrderId;
    int orderAmountPaise;
    String checkoutKeyId = config.keyId.trim();
    try {
      final orderRes = await http
          .post(
            Uri.parse('$baseUrl/api/payment/create-order'),
            headers: headers,
            body: jsonEncode({
              'amount': amount,
              'purpose': purpose,
              'albumId': albumId,
            }),
          )
          .timeout(const Duration(seconds: 15));

      final orderData = jsonDecode(orderRes.body) as Map<String, dynamic>;
      if (orderRes.statusCode < 200 ||
          orderRes.statusCode >= 300 ||
          orderData['success'] != true ||
          (orderData['orderId']?.toString().isEmpty ?? true)) {
        return RazorpayCheckoutResult(
          success: false,
          message: orderData['error']?.toString() ??
              'Failed to create payment order on server.',
        );
      }

      serverOrderId = orderData['orderId'].toString();
      orderAmountPaise =
          (orderData['amount'] as num?)?.round() ?? (amount * 100).round();
      final serverKeyId = orderData['keyId']?.toString().trim() ?? '';
      if (serverKeyId.isNotEmpty) {
        checkoutKeyId = serverKeyId;
      }
    } catch (e) {
      return RazorpayCheckoutResult(
        success: false,
        message: "Failed to initialize payment order: $e",
      );
    }

    final Completer<RazorpayCheckoutResult> completer = Completer<RazorpayCheckoutResult>();
    late Razorpay razorpay;

    try {
      razorpay = Razorpay();

      razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse response) async {
        debugPrint("Razorpay Payment SUCCESS: ${response.paymentId}");
        try {
          razorpay.clear();
        } catch (_) {}

        final paymentId = response.paymentId ?? '';
        final orderId = response.orderId ?? serverOrderId;
        final signature = response.signature ?? '';

        if (paymentId.isEmpty || orderId.isEmpty || signature.isEmpty) {
          if (!completer.isCompleted) {
            completer.complete(
              RazorpayCheckoutResult(
                success: false,
                message: "Payment response missing verification signature.",
              ),
            );
          }
          return;
        }

        // 2. Verify HMAC-SHA256 signature on server before reporting success
        try {
          final verifyRes = await http
              .post(
                Uri.parse('$baseUrl/api/payment/verify'),
                headers: headers,
                body: jsonEncode({
                  'orderId': orderId,
                  'paymentId': paymentId,
                  'signature': signature,
                  'purpose': purpose,
                  'albumId': albumId,
                  'albumTitle': albumTitle,
                  'creatorId': creatorId,
                  'buyerName': userName,
                }),
              )
              .timeout(const Duration(seconds: 15));

          final verifyData = jsonDecode(verifyRes.body) as Map<String, dynamic>;
          final ok = verifyRes.statusCode >= 200 &&
              verifyRes.statusCode < 300 &&
              verifyData['success'] == true &&
              verifyData['verified'] == true;

          if (!completer.isCompleted) {
            completer.complete(
              RazorpayCheckoutResult(
                success: ok,
                message: ok
                    ? "Payment verified successfully by server!"
                    : (verifyData['error']?.toString() ??
                        "Server payment signature verification failed."),
                paymentId: paymentId,
                orderId: orderId,
                signature: signature,
              ),
            );
          }
        } catch (e) {
          if (!completer.isCompleted) {
            completer.complete(
              RazorpayCheckoutResult(
                success: false,
                message: "Payment verification request failed: $e",
              ),
            );
          }
        }
      });

      razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse response) {
        debugPrint("Razorpay Payment ERROR: ${response.code} - ${response.message}");
        if (!completer.isCompleted) {
          final errorMsg = response.message != null && response.message!.isNotEmpty
              ? response.message!
              : "Payment cancelled or failed (Code: ${response.code})";
          completer.complete(
            RazorpayCheckoutResult(
              success: false,
              message: errorMsg,
            ),
          );
        }
        try {
          razorpay.clear();
        } catch (_) {}
      });

      razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse response) {
        debugPrint("Razorpay External Wallet: ${response.walletName}");
        if (!completer.isCompleted) {
          completer.complete(
            RazorpayCheckoutResult(
              success: false,
              message: "External Wallet selected: ${response.walletName}",
            ),
          );
        }
        try {
          razorpay.clear();
        } catch (_) {}
      });

      final amountInPaise = orderAmountPaise > 0 ? orderAmountPaise : (amount * 100).round();

      final options = {
        'key': checkoutKeyId,
        'amount': amountInPaise,
        'order_id': serverOrderId,
        'name': 'CNEVOZ',
        'description': description,
        'prefill': {
          'contact': '',
          'email': userEmail.isNotEmpty ? userEmail : 'customer@cnevoz.app',
        },
        'external': {
          'wallets': ['paytm']
        }
      };

      razorpay.open(options);
    } catch (e) {
      debugPrint("Razorpay open error: $e");
      if (!completer.isCompleted) {
        completer.complete(
          RazorpayCheckoutResult(
            success: false,
            message: "Failed to launch Razorpay gateway: ${e.toString()}",
          ),
        );
      }
    }

    return completer.future.timeout(
      const Duration(minutes: 5),
      onTimeout: () {
        try {
          razorpay.clear();
        } catch (_) {}
        return RazorpayCheckoutResult(
          success: false,
          message: "Payment session timed out.",
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../services/razorpay_service.dart';
import '../../utils/constants.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/in_app_notification.dart';
import 'user_coupons_screen.dart';
import 'withdrawal_tracking_screen.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<AuthProvider>().userModel;
      if (user.uid.isNotEmpty) {
        context.read<WalletProvider>().listenToWallet(user.uid);
      }
    });
  }

  void _showAddMoneyDialog() {
    final amountController = TextEditingController(text: "100");
    bool isProcessing = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                top: 20,
                left: 20,
                right: 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.glassBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(Icons.add_card_rounded,
                          color: AppColors.primaryLight, size: 22),
                      SizedBox(width: 10),
                      Text(
                        "Add Money to Wallet",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: amountController,
                    label: "Amount (₹)",
                    hint: "Enter amount to top up",
                    prefixIcon: Icons.currency_rupee_rounded,
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 12),

                  // Quick Amount Chips
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [50, 100, 200, 500, 1000].map((amt) {
                      return GestureDetector(
                        onTap: () {
                          setModalState(() {
                            amountController.text = amt.toString();
                          });
                        },
                        child: Container(
                          width: 58,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Text(
                            "+₹$amt",
                            style: TextStyle(
                              color: AppColors.primaryLight,
                              fontWeight: FontWeight.bold,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  PrimaryGradientButton(
                    text: "Proceed to Pay via Razorpay",
                    icon: Icons.payment_rounded,
                    isLoading: isProcessing,
                    onPressed: () async {
                      final amt = double.tryParse(amountController.text.trim());
                      if (amt == null || amt <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Enter a valid amount")),
                        );
                        return;
                      }

                      final walletProvider = context.read<WalletProvider>();
                      final user = context.read<AuthProvider>().userModel;

                      final checkoutResult = await RazorpayService.processPayment(
                        amount: amt,
                        userEmail: user.email,
                        userName: user.displayName,
                        description: "Wallet Balance Top Up",
                      );

                      if (!mounted) return;

                      if (checkoutResult.success) {
                        setModalState(() => isProcessing = true);
                        await walletProvider.topUpWallet(amt, "Razorpay Gateway");
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop();
                        }
                        if (mounted && context.mounted) {
                          InAppNotification.show(
                            context,
                            title: "Wallet Top-up Success! 💰",
                            message: "₹${amt.toStringAsFixed(2)} added to your wallet balance!",
                            type: NotificationType.success,
                          );
                        }
                      } else if (!checkoutResult.success &&
                          checkoutResult.message != "Payment cancelled by user.") {
                        if (mounted && context.mounted) {
                          InAppNotification.show(
                            context,
                            title: "Top-up Failed",
                            message: checkoutResult.message,
                            type: NotificationType.error,
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showWithdrawDialog() {
    final amountController = TextEditingController();
    final upiController = TextEditingController();
    final bankController = TextEditingController();
    bool isSubmitting = false;

    final walletProvider = context.read<WalletProvider>();
    final maxAmount = walletProvider.balance;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                top: 20,
                left: 20,
                right: 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.glassBorder,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.send_rounded,
                                color: Colors.amber, size: 22),
                            SizedBox(width: 10),
                            Text(
                              "Request Withdrawal",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          "Avail: ₹${maxAmount.toStringAsFixed(0)}",
                          style: TextStyle(
                              color: AppColors.successGreen,
                              fontWeight: FontWeight.bold,
                              fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    CustomTextField(
                      controller: amountController,
                      label: "Withdrawal Amount (₹)",
                      hint: "Max ₹${maxAmount.toStringAsFixed(2)}",
                      prefixIcon: Icons.currency_rupee_rounded,
                      keyboardType: TextInputType.number,
                      onChanged: (val) => setModalState(() {}),
                    ),
                    const SizedBox(height: 10),

                    // Live 15% Platform Fee & Net Payout Calculation Card
                    Builder(
                      builder: (_) {
                        final reqAmt = double.tryParse(amountController.text.trim()) ?? 0.0;
                        final fee = reqAmt * 0.15;
                        final netReceived = reqAmt * 0.85;

                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.glassBorder),
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text("Withdrawal Requested:",
                                      style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                  Text("₹${reqAmt.toStringAsFixed(2)}",
                                      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 12.5)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text("Platform Fee (15%):",
                                      style: TextStyle(color: AppColors.danger, fontSize: 12)),
                                  Text("-₹${fee.toStringAsFixed(2)}",
                                      style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold, fontSize: 12.5)),
                                ],
                              ),
                              Divider(color: AppColors.glassBorder, height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text("Net Amount You Will Receive:",
                                      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 12.5)),
                                  Text("₹${netReceived.toStringAsFixed(2)}",
                                      style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 15)),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),

                    CustomTextField(
                      controller: upiController,
                      label: "UPI ID (Google Pay / PhonePe / Paytm)",
                      hint: "e.g. username@upi",
                      prefixIcon: Icons.qr_code_rounded,
                    ),
                    const SizedBox(height: 12),

                    CustomTextField(
                      controller: bankController,
                      label: "Bank Account Details (Optional)",
                      hint: "e.g. A/C: 123456789, IFSC: SBIN0001234",
                      prefixIcon: Icons.account_balance_rounded,
                      maxLines: 2,
                    ),
                    const SizedBox(height: 12),

                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: AppColors.primaryLight, size: 16),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Amount will be deducted from your wallet immediately. If declined by admin, it will be 100% refunded to your wallet.",
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    PrimaryGradientButton(
                      text: "Submit Withdrawal Request",
                      icon: Icons.check_circle_rounded,
                      isLoading: isSubmitting,
                      onPressed: () async {
                        final amt = double.tryParse(amountController.text.trim());
                        final upi = upiController.text.trim();

                        if (amt == null || amt <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("Enter a valid amount")),
                          );
                          return;
                        }

                        if (amt > maxAmount) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text("Withdrawal amount exceeds balance"),
                              backgroundColor: AppColors.danger,
                            ),
                          );
                          return;
                        }

                        if (upi.isEmpty && bankController.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text("Provide UPI ID or Bank Details")),
                          );
                          return;
                        }

                        final messenger = ScaffoldMessenger.of(context);
                        final navigator = Navigator.of(ctx);
                        final walletProv = context.read<WalletProvider>();
                        final user = context.read<AuthProvider>().userModel;

                        setModalState(() => isSubmitting = true);

                        final ok = await walletProv.requestWithdrawal(
                          userName: user.displayName,
                          userEmail: user.email,
                          amount: amt,
                          upiId: upi,
                          bankDetails: bankController.text.trim(),
                        );

                        if (ok && mounted) {
                          navigator.pop();
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                  "Withdrawal request submitted! Admin will process payment."),
                              backgroundColor: AppColors.primary,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletProvider = context.watch<WalletProvider>();
    final balance = walletProvider.balance;
    final earnings = walletProvider.totalEarnings;
    final withdrawn = walletProvider.totalWithdrawn;
    final transactions = walletProvider.transactions;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Row(
          children: [
            Icon(Icons.account_balance_wallet_rounded,
                color: AppColors.primaryLight, size: 20),
            SizedBox(width: 8),
            Text("My Wallet & Earnings"),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.local_offer_rounded, color: Colors.amber),
            tooltip: "My Album Coupons",
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const UserCouponsScreen(),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 1. Structured Balance & Earnings Card (Fixed Dimensions) ──
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6D28D9), Color(0xFF4F46E5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6D28D9).withValues(alpha: 0.4),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "WALLET BALANCE",
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_rounded,
                                color: Colors.white, size: 12),
                            SizedBox(width: 4),
                            Text(
                              "Active Wallet",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Large Balance Display
                  Text(
                    "₹${balance.toStringAsFixed(2)}",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: Colors.white24, height: 1),
                  const SizedBox(height: 14),

                  // Fixed-size Metrics Grid (Earnings & Withdrawn)
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Album Sales Earnings",
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 11.5),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              "₹${earnings.toStringAsFixed(2)}",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        height: 30,
                        width: 1,
                        color: Colors.white24,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Total Withdrawn",
                                style: TextStyle(
                                    color: Colors.white70, fontSize: 11.5),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                "₹${withdrawn.toStringAsFixed(2)}",
                                style: const TextStyle(
                                  color: Colors.amber,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // ── 2. Structured Quick Action Cards (Fixed 2x2 Grid, Height 76) ──
            Text(
              "Quick Actions",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                // Quick Action 1: Add Money
                Expanded(
                  child: _QuickActionCard(
                    title: "Add Money",
                    subtitle: "Top up balance",
                    icon: Icons.add_card_rounded,
                    accentColor: const Color(0xFF8B5CF6),
                    onTap: _showAddMoneyDialog,
                  ),
                ),
                const SizedBox(width: 12),
                // Quick Action 2: Withdraw
                Expanded(
                  child: _QuickActionCard(
                    title: "Withdraw",
                    subtitle: "Request payout",
                    icon: Icons.send_rounded,
                    accentColor: Colors.amber,
                    onTap: _showWithdrawDialog,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                // Quick Action 3: My Coupons
                Expanded(
                  child: _QuickActionCard(
                    title: "My Coupons",
                    subtitle: "US... discount codes",
                    icon: Icons.local_offer_rounded,
                    accentColor: const Color(0xFFEC4899),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const UserCouponsScreen(),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                // Quick Action 4: Track Payouts
                Expanded(
                  child: _QuickActionCard(
                    title: "Track Payouts",
                    subtitle: "Status & Refunds",
                    icon: Icons.track_changes_rounded,
                    accentColor: const Color(0xFF14B8A6),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const WithdrawalTrackingScreen(),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // ── 3. Structured Recent Transactions List (Fixed Tiles) ──
            Row(
              children: [
                Icon(Icons.history_rounded,
                    color: AppColors.primaryLight, size: 18),
                SizedBox(width: 8),
                Text(
                  "Recent Transactions & Activity",
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            transactions.isEmpty
                ? Container(
                    width: double.infinity,
                    height: 110,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.glassBorder),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.receipt_long_rounded,
                            size: 34, color: AppColors.textMuted),
                        SizedBox(height: 6),
                        Text(
                          "No transactions recorded yet.",
                          style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: transactions.length,
                    itemBuilder: (context, index) {
                      final tx = transactions[index];
                      final isPositive = tx.amount >= 0;

                      return Container(
                        height: 72,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.glassBorder),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: (isPositive
                                        ? AppColors.successGreen
                                        : AppColors.danger)
                                    .withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isPositive
                                    ? Icons.south_west_rounded
                                    : Icons.north_east_rounded,
                                color: isPositive
                                    ? AppColors.successGreen
                                    : AppColors.danger,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),

                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tx.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    tx.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: AppColors.textMuted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),

                            Text(
                              "${isPositive ? '+' : ''}₹${tx.amount.abs().toStringAsFixed(2)}",
                              style: TextStyle(
                                color: isPositive
                                    ? AppColors.successGreen
                                    : AppColors.danger,
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    ),
  ),
);
  }
}

// ── Fixed Size Quick Action Card Widget ──────────────────────────────────────
class _QuickActionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: accentColor, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppColors.textMuted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
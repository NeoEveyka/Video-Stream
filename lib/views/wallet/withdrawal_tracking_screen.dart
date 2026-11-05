import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/wallet_model.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/constants.dart';

class WithdrawalTrackingScreen extends StatefulWidget {
  const WithdrawalTrackingScreen({super.key});

  @override
  State<WithdrawalTrackingScreen> createState() =>
      _WithdrawalTrackingScreenState();
}

class _WithdrawalTrackingScreenState extends State<WithdrawalTrackingScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final walletProvider = context.watch<WalletProvider>();
    final allWithdrawals = walletProvider.userWithdrawals;

    final pending = allWithdrawals.where((w) => w.status == 'pending').toList();
    final approved =
        allWithdrawals.where((w) => w.status == 'approved').toList();
    final rejected =
        allWithdrawals.where((w) => w.status == 'rejected').toList();

    double totalPendingAmt = pending.fold(0.0, (sum, w) => sum + w.amount);
    double totalApprovedAmt = approved.fold(0.0, (sum, w) => sum + w.amount);
    double totalRefundedAmt = rejected.fold(0.0, (sum, w) => sum + w.amount);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon:
              Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Row(
          children: [
            Icon(Icons.track_changes_rounded,
                color: AppColors.primaryLight, size: 22),
            SizedBox(width: 8),
            Text(
              "Track Withdrawals",
              style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 18),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primaryLight,
          labelColor: AppColors.primaryLight,
          unselectedLabelColor: AppColors.textMuted,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
          tabs: [
            Tab(text: "All (${allWithdrawals.length})"),
            Tab(text: "Pending (${pending.length})"),
            Tab(text: "Approved (${approved.length})"),
            Tab(text: "Rejected (${rejected.length})"),
          ],
        ),
      ),
      body: Column(
        children: [
          // Header Metrics Summary Bar
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                _buildSummaryTile("Pending", totalPendingAmt, Colors.orange,
                    Icons.hourglass_top_rounded),
                Container(
                    width: 1,
                    height: 35,
                    color: AppColors.glassBorder.withValues(alpha: 0.5)),
                _buildSummaryTile("Approved", totalApprovedAmt,
                    AppColors.successGreen, Icons.check_circle_rounded),
                Container(
                    width: 1,
                    height: 35,
                    color: AppColors.glassBorder.withValues(alpha: 0.5)),
                _buildSummaryTile("Refunded", totalRefundedAmt, AppColors.danger,
                    Icons.replay_rounded),
              ],
            ),
          ),

          // Tab Views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildWithdrawalList(allWithdrawals),
                _buildWithdrawalList(pending),
                _buildWithdrawalList(approved),
                _buildWithdrawalList(rejected),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryTile(
      String label, double amount, Color color, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 14),
              const SizedBox(width: 4),
              Text(label,
                  style: TextStyle(
                      color: AppColors.textMuted, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            "₹${amount.toStringAsFixed(0)}",
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWithdrawalList(List<WithdrawalRequestModel> requests) {
    if (requests.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history_toggle_off_rounded,
                size: 54, color: AppColors.textMuted.withValues(alpha: 0.4)),
            const SizedBox(height: 12),
            Text(
              "No withdrawal requests found",
              style: TextStyle(color: AppColors.textMuted, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      itemCount: requests.length,
      itemBuilder: (context, index) {
        final req = requests[index];
        return _buildWithdrawalCard(req);
      },
    );
  }

  Widget _buildWithdrawalCard(WithdrawalRequestModel req) {
    final isPending = req.status == 'pending';
    final isApproved = req.status == 'approved';
    final isRejected = req.status == 'rejected';

    final Color statusColor = isPending
        ? Colors.orange
        : (isApproved ? AppColors.successGreen : AppColors.danger);

    final IconData statusIcon = isPending
        ? Icons.hourglass_top_rounded
        : (isApproved ? Icons.task_alt_rounded : Icons.cancel_rounded);

    final dateStr = DateFormat('MMM dd, yyyy • hh:mm a').format(req.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: statusColor.withValues(alpha: 0.3), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Top Header Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.08),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              children: [
                Icon(statusIcon, color: statusColor, size: 18),
                const SizedBox(width: 8),
                Text(
                  isPending
                      ? "UNDER REVIEW"
                      : (isApproved ? "PROCESSED & SENT" : "REJECTED & REFUNDED"),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 0.4,
                  ),
                ),
                const Spacer(),
                Text(
                  dateStr,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Amount Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("Requested Amount",
                            style: TextStyle(
                                color: AppColors.textMuted, fontSize: 11)),
                        const SizedBox(height: 2),
                        Text(
                          "₹${req.amount.toStringAsFixed(2)}",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text("Net Payable (-15% Fee)",
                            style: TextStyle(
                                color: AppColors.textMuted, fontSize: 11)),
                        const SizedBox(height: 2),
                        Text(
                          "₹${req.netReceived.toStringAsFixed(2)}",
                          style: const TextStyle(
                            color: Colors.amber,
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                Divider(color: AppColors.glassBorder, height: 1),
                const SizedBox(height: 12),

                // Payout Details Target
                Row(
                  children: [
                    Icon(
                      req.upiId.isNotEmpty
                          ? Icons.qr_code_rounded
                          : Icons.account_balance_rounded,
                      color: AppColors.primaryLight,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        req.formattedPayoutTarget,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),

                // REJECTION REASON ALERT BOX
                if (isRejected) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.info_outline_rounded,
                                color: AppColors.danger, size: 18),
                            const SizedBox(width: 8),
                            const Text(
                              "Rejection Reason",
                              style: TextStyle(
                                color: AppColors.danger,
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.successGreen.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                "100% REFUNDED",
                                style: TextStyle(
                                  color: AppColors.successGreen,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 9.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          req.rejectionReason.isNotEmpty
                              ? req.rejectionReason
                              : "The withdrawal request was declined by admin.",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          "✓ ₹${req.amount.toStringAsFixed(2)} has been refunded back into your wallet balance.",
                          style: TextStyle(
                            color: AppColors.successGreen,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                // Tracking Timeline Progress Bar
                _buildTimelineProgress(req),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineProgress(WithdrawalRequestModel req) {
    final isApproved = req.status == 'approved';
    final isRejected = req.status == 'rejected';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          // Step 1: Requested
          _buildStepDot(
            title: "Requested",
            subtitle: "Deducted",
            isDone: true,
            color: AppColors.primaryLight,
          ),
          _buildStepLine(isDone: true, color: AppColors.primaryLight),

          // Step 2: Under Review
          _buildStepDot(
            title: "In Review",
            subtitle: "Admin",
            isDone: true,
            color: Colors.orange,
          ),
          _buildStepLine(
            isDone: !req.status.contains('pending'),
            color: isApproved
                ? AppColors.successGreen
                : (isRejected ? AppColors.danger : AppColors.glassBorder),
          ),

          // Step 3: Final Outcome
          _buildStepDot(
            title: isRejected ? "Refunded" : (isApproved ? "Sent" : "Payout"),
            subtitle: isRejected ? "Failed" : (isApproved ? "Success" : "Pending"),
            isDone: !req.status.contains('pending'),
            color: isApproved
                ? AppColors.successGreen
                : (isRejected ? AppColors.danger : AppColors.glassBorder),
          ),
        ],
      ),
    );
  }

  Widget _buildStepDot(
      {required String title,
      required String subtitle,
      required bool isDone,
      required Color color}) {
    return Column(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDone ? color : AppColors.surface,
            border: Border.all(color: color, width: 2),
          ),
        ),
        const SizedBox(height: 4),
        Text(title,
            style: TextStyle(
                color: isDone ? AppColors.textPrimary : AppColors.textMuted,
                fontWeight: FontWeight.bold,
                fontSize: 10)),
        Text(subtitle,
            style: TextStyle(color: AppColors.textMuted, fontSize: 9)),
      ],
    );
  }

  Widget _buildStepLine({required bool isDone, required Color color}) {
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 18, left: 4, right: 4),
        color: isDone ? color : AppColors.glassBorder,
      ),
    );
  }
}
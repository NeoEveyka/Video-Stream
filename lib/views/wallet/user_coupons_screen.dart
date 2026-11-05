import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/coupon_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/coupon_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';

class UserCouponsScreen extends StatefulWidget {
  const UserCouponsScreen({super.key});

  @override
  State<UserCouponsScreen> createState() => _UserCouponsScreenState();
}

class _UserCouponsScreenState extends State<UserCouponsScreen> {
  void _showCreateCouponDialog() {
    final codeController = TextEditingController(text: "US");
    final valueController = TextEditingController(text: "20");
    String discountType = 'percentage';
    bool isSaving = false;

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
                      Icon(Icons.local_offer_rounded,
                          color: AppColors.primaryLight, size: 22),
                      SizedBox(width: 10),
                      Text(
                        "Create Album Discount Coupon",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "User coupons MUST start with 'US' (e.g. US50OFF). Applicable only to your own albums.",
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                  ),
                  const SizedBox(height: 16),

                  CustomTextField(
                    controller: codeController,
                    label: "Coupon Code (Must start with US)",
                    hint: "e.g. US50OFF or USFESTIVE",
                    prefixIcon: Icons.code_rounded,
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: CustomTextField(
                          controller: valueController,
                          label: "Discount Value",
                          hint: "e.g. 20 for 20% or ₹20",
                          prefixIcon: Icons.discount_rounded,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Discount Type",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: AppColors.background,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.glassBorder),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: discountType,
                                  isExpanded: true,
                                  dropdownColor: AppColors.surface,
                                  items: [
                                    DropdownMenuItem(
                                      value: 'percentage',
                                      child: Text("Percentage (% OFF)",
                                          style: TextStyle(
                                              color: AppColors.textPrimary,
                                              fontSize: 13)),
                                    ),
                                    DropdownMenuItem(
                                      value: 'flat',
                                      child: Text("Flat Amount (₹ OFF)",
                                          style: TextStyle(
                                              color: AppColors.textPrimary,
                                              fontSize: 13)),
                                    ),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) {
                                      setModalState(() => discountType = val);
                                    }
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  PrimaryGradientButton(
                    text: "Generate Coupon",
                    icon: Icons.check_circle_rounded,
                    isLoading: isSaving,
                    onPressed: () async {
                      final code = codeController.text.trim().toUpperCase();
                      final val = double.tryParse(valueController.text.trim());

                      if (!code.startsWith('US')) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                "User coupon code MUST start with 'US' (e.g. US50OFF)"),
                            backgroundColor: AppColors.danger,
                          ),
                        );
                        return;
                      }

                      if (val == null || val <= 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text("Enter a valid discount value")),
                        );
                        return;
                      }

                      setModalState(() => isSaving = true);

                      final messenger = ScaffoldMessenger.of(context);
                      final navigator = Navigator.of(ctx);
                      final user = context.read<AuthProvider>().userModel;

                      final coupon = CouponModel(
                        id: code,
                        code: code,
                        createdByUserId: user.uid,
                        createdByUserName: user.displayName,
                        isAdminGlobal: false,
                        discountType: discountType,
                        discountValue: val,
                      );

                      final error = await context
                          .read<CouponProvider>()
                          .createCoupon(coupon, false);

                      setModalState(() => isSaving = false);

                      if (error != null) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(error),
                            backgroundColor: AppColors.danger,
                          ),
                        );
                      } else {
                        navigator.pop();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text("Coupon '$code' created successfully!"),
                            backgroundColor: AppColors.primary,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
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

  @override
  Widget build(BuildContext context) {
    final couponProvider = context.watch<CouponProvider>();
    final coupons = couponProvider.userCoupons;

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
            Icon(Icons.local_offer_rounded, color: AppColors.primaryLight, size: 20),
            SizedBox(width: 8),
            Text("My Album Coupons & Offers"),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateCouponDialog,
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text("Create Coupon (US...)"),
      ),
      body: coupons.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.local_offer_outlined,
                        size: 56, color: AppColors.textMuted),
                    const SizedBox(height: 14),
                    Text(
                      "No Coupons Created Yet",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "Create discount coupons (starting with 'US') to offer discounts on your paid albums!",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: coupons.length,
              itemBuilder: (context, index) {
                final c = coupons[index];
                return Card(
                  color: AppColors.surface,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: AppColors.glassBorder),
                  ),
                  child: ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.local_offer_rounded,
                          color: AppColors.primaryLight, size: 20),
                    ),
                    title: Text(
                      c.code,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        letterSpacing: 1,
                      ),
                    ),
                    subtitle: Text(
                      "${c.discountType == 'percentage' ? '${c.discountValue.toStringAsFixed(0)}% OFF' : '₹${c.discountValue} OFF'} | Used: ${c.usedCount}/${c.maxUses}",
                      style:
                          TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                    trailing: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.successGreen.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        "Active",
                        style: TextStyle(
                          color: AppColors.successGreen,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../utils/constants.dart';
import '../../../providers/app_lock_provider.dart';
import '../../auth/app_lock_screen.dart';

class AppLockSettingsScreen extends StatelessWidget {
  const AppLockSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lockProvider = context.watch<AppLockProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          "App Lock & Passcode",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.maybePop(context),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Status Banner Card ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 0.8),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: lockProvider.isLockEnabled
                            ? const Color(0xFF10B981)
                            : AppColors.textSecondary.withValues(alpha: 0.3),
                      ),
                      child: Icon(
                        lockProvider.isLockEnabled
                            ? Icons.security_rounded
                            : Icons.lock_open_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lockProvider.isLockEnabled
                                ? "Passcode Lock Active"
                                : "Passcode Lock Disabled",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            lockProvider.isLockEnabled
                                ? "CNEVOZ is secured with 4-digit PIN lock."
                                : "Enable App Lock to secure your private media library.",
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Section 1: Passcode & Biometrics ──────────────────────────────
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "PASSCODE & BIOMETRICS",
                style: TextStyle(
                  color: AppColors.accent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 0.8),
                ),
                child: Column(
                  children: [
                    // Switch: Enable Passcode
                    SwitchListTile(
                      activeTrackColor: AppColors.accent,
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.pin_rounded, color: Colors.white, size: 17),
                      ),
                      value: lockProvider.isLockEnabled,
                      title: Text(
                        "Enable 4-Digit Passcode",
                        style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                      ),
                      subtitle: Text(
                        "Require PIN when opening CNEVOZ",
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                      onChanged: (bool value) async {
                        if (value) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AppLockScreen(mode: AppLockMode.setup),
                            ),
                          );
                        } else {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AppLockScreen(mode: AppLockMode.disable),
                            ),
                          );
                        }
                      },
                    ),

                    if (lockProvider.isLockEnabled) ...[
                      Divider(color: AppColors.border, height: 1, indent: 60),
                      // Switch: Fingerprint
                      SwitchListTile(
                        activeTrackColor: const Color(0xFF10B981),
                        secondary: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xFF10B981),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.fingerprint_rounded, color: Colors.white, size: 17),
                        ),
                        value: lockProvider.isBiometricEnabled,
                        title: Text(
                          "Unlock with Fingerprint",
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          lockProvider.canCheckBiometrics
                              ? "Use biometric sensor to unlock instantly"
                              : "Biometric sensor unavailable on this device",
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        onChanged: lockProvider.canCheckBiometrics
                            ? (bool value) async {
                                if (value) {
                                  final verified = await lockProvider.authenticateWithBiometrics();
                                  if (verified) {
                                    await lockProvider.setBiometricEnabled(true);
                                  } else if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text("Biometric verification failed or canceled."),
                                        backgroundColor: Color(0xFFEF4444),
                                      ),
                                    );
                                  }
                                } else {
                                  await lockProvider.setBiometricEnabled(false);
                                }
                              }
                            : null,
                      ),
                      Divider(color: AppColors.border, height: 1, indent: 60),
                      // Tile: Change PIN
                      ListTile(
                        leading: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF59E0B),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.password_rounded, color: Colors.white, size: 17),
                        ),
                        title: Text(
                          "Change Passcode PIN",
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          "Set a new 4-digit security PIN",
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 20),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AppLockScreen(mode: AppLockMode.change),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),

            if (lockProvider.isLockEnabled) ...[
              // ── Section 2: Security Behavior ───────────────────────────────
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
                child: Text(
                  "SECURITY & APP SWITCHER",
                  style: TextStyle(
                    color: AppColors.accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border, width: 0.8),
                  ),
                  child: Column(
                    children: [
                      // Switch: Black Screen on Minimize
                      SwitchListTile(
                        activeTrackColor: AppColors.accent,
                        secondary: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xFF8B5CF6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.visibility_off_rounded, color: Colors.white, size: 17),
                        ),
                        value: lockProvider.isBlackScreenOnMinimize,
                        title: Text(
                          "Black Screen on Minimize",
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          lockProvider.isBlackScreenOnMinimize
                              ? "Solid black privacy overlay in Recent Apps"
                              : "Normal app preview visible in Recent Apps",
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        onChanged: (bool value) async {
                          await lockProvider.setBlackScreenOnMinimize(value);
                        },
                      ),
                      Divider(color: AppColors.border, height: 1, indent: 60),
                      // Tile: Auto-Lock Delay
                      ListTile(
                        leading: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xFF06B6D4),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.timer_rounded, color: Colors.white, size: 17),
                        ),
                        title: Text(
                          "Auto-Lock Delay Timer",
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          lockProvider.lockDelayText,
                          style: TextStyle(color: AppColors.accent, fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                        trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 20),
                        onTap: () => _showLockDelayPicker(context, lockProvider),
                      ),
                      Divider(color: AppColors.border, height: 1, indent: 60),
                      // Tile: Lock App Now
                      ListTile(
                        leading: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xFFEC4899),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.lock_rounded, color: Colors.white, size: 17),
                        ),
                        title: Text(
                          "Lock App Now",
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          "Immediately lock screen to test unlock",
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 20),
                        onTap: () {
                          Navigator.pop(context);
                          lockProvider.lockApp();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  void _showLockDelayPicker(BuildContext context, AppLockProvider lockProvider) {
    final options = [
      {'label': '⚡ Instant (Immediately on minimize)', 'seconds': 0, 'desc': 'Locks instantly as soon as app goes to background'},
      {'label': '⏱️ 1 Second after minimize', 'seconds': 1, 'desc': 'Locks 1 second after minimizing'},
      {'label': '⏱️ 2 Seconds after minimize', 'seconds': 2, 'desc': 'Locks 2 seconds after minimizing'},
      {'label': '⏱️ 3 Seconds after minimize', 'seconds': 3, 'desc': 'Locks 3 seconds after minimizing'},
      {'label': '⏱️ 5 Seconds after minimize', 'seconds': 5, 'desc': 'Locks 5 seconds after minimizing'},
      {'label': '⏱️ 10 Seconds after minimize', 'seconds': 10, 'desc': 'Locks 10 seconds after minimizing'},
      {'label': '⏱️ 30 Seconds after minimize', 'seconds': 30, 'desc': 'Locks 30 seconds after minimizing'},
      {'label': '⏱️ 1 Minute after minimize', 'seconds': 60, 'desc': 'Locks 1 minute after minimizing'},
      {'label': '🚪 On App Complete Exit Only', 'seconds': -1, 'desc': 'Minimizing does NOT lock. Only locks when app is completely closed'},
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 12.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textSecondary.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12.0),
                  child: Text(
                    "Auto-Lock Delay",
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
                  child: Text(
                    "Choose how quickly CNEVOZ locks after being minimized",
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: options.length,
                    itemBuilder: (context, index) {
                      final item = options[index];
                      final seconds = item['seconds'] as int;
                      final isSelected = lockProvider.lockDelaySeconds == seconds;

                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 2.0),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.accent.withValues(alpha: 0.15)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.accent.withValues(alpha: 0.4)
                                : Colors.transparent,
                            width: 0.8,
                          ),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            title: Text(
                              item['label'] as String,
                              style: TextStyle(
                                color: isSelected ? AppColors.accent : AppColors.textPrimary,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                fontSize: 13.5,
                              ),
                            ),
                            subtitle: Text(
                              item['desc'] as String,
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                            ),
                            trailing: isSelected
                                ? Icon(Icons.check_circle_rounded, color: AppColors.accent, size: 20)
                                : null,
                            onTap: () {
                              lockProvider.setLockDelaySeconds(seconds);
                              Navigator.pop(ctx);
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
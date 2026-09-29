import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/app_lock_provider.dart';
import '../../auth/app_lock_screen.dart';

class AppLockSettingsScreen extends StatelessWidget {
  const AppLockSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lockProvider = context.watch<AppLockProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        title: const Text(
          "App Lock & Passcode",
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: const Color(0xFF17212B),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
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
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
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
                            : const Color(0xFF6C7883),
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
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            lockProvider.isLockEnabled
                                ? "LinkStream is secured with 4-digit PIN lock."
                                : "Enable App Lock to secure your private media library.",
                            style: const TextStyle(
                              color: Color(0xFF8E9BA7),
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
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "PASSCODE & BIOMETRICS",
                style: TextStyle(
                  color: Color(0xFF2AABEE),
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
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: Column(
                  children: [
                    // Switch: Enable Passcode
                    SwitchListTile(
                      activeTrackColor: const Color(0xFF2AABEE),
                      secondary: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Color(0xFF2AABEE),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.pin_rounded, color: Colors.white, size: 17),
                      ),
                      value: lockProvider.isLockEnabled,
                      title: const Text(
                        "Enable 4-Digit Passcode",
                        style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
                      ),
                      subtitle: const Text(
                        "Require PIN when opening LinkStream",
                        style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12),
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
                      const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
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
                        title: const Text(
                          "Unlock with Fingerprint",
                          style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          lockProvider.canCheckBiometrics
                              ? "Use biometric sensor to unlock instantly"
                              : "Biometric sensor unavailable on this device",
                          style: const TextStyle(color: Color(0xFF8E9BA7), fontSize: 12),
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
                      const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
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
                        title: const Text(
                          "Change Passcode PIN",
                          style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: const Text(
                          "Set a new 4-digit security PIN",
                          style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF6C7883), size: 20),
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
              const Padding(
                padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
                child: Text(
                  "SECURITY & APP SWITCHER",
                  style: TextStyle(
                    color: Color(0xFF2AABEE),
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
                    color: const Color(0xFF17212B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                  ),
                  child: Column(
                    children: [
                      // Switch: Black Screen on Minimize
                      SwitchListTile(
                        activeTrackColor: const Color(0xFF2AABEE),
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
                        title: const Text(
                          "Black Screen on Minimize",
                          style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          lockProvider.isBlackScreenOnMinimize
                              ? "Solid black privacy overlay in Recent Apps"
                              : "Normal app preview visible in Recent Apps",
                          style: const TextStyle(color: Color(0xFF8E9BA7), fontSize: 12),
                        ),
                        onChanged: (bool value) async {
                          await lockProvider.setBlackScreenOnMinimize(value);
                        },
                      ),
                      const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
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
                        title: const Text(
                          "Auto-Lock Delay Timer",
                          style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          lockProvider.lockDelayText,
                          style: const TextStyle(color: Color(0xFF2AABEE), fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF6C7883), size: 20),
                        onTap: () => _showLockDelayPicker(context, lockProvider),
                      ),
                      const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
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
                        title: const Text(
                          "Lock App Now",
                          style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
                        ),
                        subtitle: const Text(
                          "Immediately lock screen to test unlock",
                          style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF6C7883), size: 20),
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
      backgroundColor: const Color(0xFF17212B),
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
                      color: const Color(0xFF6C7883),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.0),
                  child: Text(
                    "Auto-Lock Delay",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
                  child: Text(
                    "Choose how quickly LinkStream locks after being minimized",
                    style: TextStyle(color: Color(0xFF8E9BA7), fontSize: 12),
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
                              ? const Color(0xFF2AABEE).withValues(alpha: 0.15)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF2AABEE).withValues(alpha: 0.4)
                                : Colors.transparent,
                            width: 0.8,
                          ),
                        ),
                        child: ListTile(
                          title: Text(
                            item['label'] as String,
                            style: TextStyle(
                              color: isSelected ? const Color(0xFF2AABEE) : Colors.white,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: Text(
                            item['desc'] as String,
                            style: const TextStyle(color: Color(0xFF8E9BA7), fontSize: 11),
                          ),
                          trailing: isSelected
                              ? const Icon(Icons.check_circle_rounded, color: Color(0xFF2AABEE), size: 20)
                              : null,
                          onTap: () {
                            lockProvider.setLockDelaySeconds(seconds);
                            Navigator.pop(ctx);
                          },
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
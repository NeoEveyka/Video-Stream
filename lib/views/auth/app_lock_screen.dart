import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_lock_provider.dart';
import '../../utils/constants.dart';

enum AppLockMode { unlock, setup, confirm, disable, change }

class AppLockScreen extends StatefulWidget {
  final AppLockMode mode;
  final String? initialPin;
  final VoidCallback? onSuccess;

  const AppLockScreen({
    super.key,
    this.mode = AppLockMode.unlock,
    this.initialPin,
    this.onSuccess,
  });

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> with SingleTickerProviderStateMixin {
  String _enteredPin = '';
  String _errorText = '';
  late AppLockMode _currentMode;
  String? _firstPin;

  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    _currentMode = widget.mode;
    _firstPin = widget.initialPin;

    _shakeController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _shakeAnimation = Tween<double>(begin: 0, end: 12)
        .chain(CurveTween(curve: Curves.elasticIn))
        .animate(_shakeController);

    if (_currentMode == AppLockMode.unlock) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tryBiometricAuth();
      });
    }
  }

  Future<void> _tryBiometricAuth() async {
    final lockProvider = context.read<AppLockProvider>();
    if (lockProvider.isBiometricEnabled && lockProvider.canCheckBiometrics) {
      final success = await lockProvider.authenticateWithBiometrics();
      if (success && mounted && widget.onSuccess != null) {
        widget.onSuccess!();
      }
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  void _onKeyPress(String val) {
    if (_enteredPin.length < 4) {
      setState(() {
        _enteredPin += val;
        _errorText = '';
      });

      if (_enteredPin.length == 4) {
        _handlePinSubmit(_enteredPin);
      }
    }
  }

  void _onBackspace() {
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _errorText = '';
      });
    }
  }

  void _triggerError(String msg) {
    _shakeController.forward(from: 0.0);
    setState(() {
      _errorText = msg;
      _enteredPin = '';
    });
  }

  void _handlePinSubmit(String pin) async {
    final lockProvider = context.read<AppLockProvider>();

    if (_currentMode == AppLockMode.unlock) {
      if (lockProvider.verifyPin(pin)) {
        if (widget.onSuccess != null) widget.onSuccess!();
      } else {
        _triggerError("Incorrect PIN. Try again.");
      }
    } else if (_currentMode == AppLockMode.disable) {
      if (lockProvider.verifyPin(pin)) {
        await lockProvider.disableLock();
        if (mounted) Navigator.pop(context, true);
      } else {
        _triggerError("Incorrect PIN. Cannot disable App Lock.");
      }
    } else if (_currentMode == AppLockMode.setup) {
      setState(() {
        _firstPin = pin;
        _enteredPin = '';
        _currentMode = AppLockMode.confirm;
      });
    } else if (_currentMode == AppLockMode.confirm) {
      if (pin == _firstPin) {
        await lockProvider.enableLock(pin);
        if (mounted) Navigator.pop(context, true);
      } else {
        _triggerError("PINs do not match! Try setting PIN again.");
        setState(() {
          _firstPin = null;
          _currentMode = AppLockMode.setup;
        });
      }
    } else if (_currentMode == AppLockMode.change) {
      if (_firstPin == null) {
        // Verify current PIN first
        if (lockProvider.verifyPin(pin)) {
          setState(() {
            _firstPin = pin;
            _enteredPin = '';
            _currentMode = AppLockMode.setup;
          });
        } else {
          _triggerError("Incorrect current PIN.");
        }
      }
    }
  }

  String _getTitleText() {
    switch (_currentMode) {
      case AppLockMode.unlock:
        return "App Locked";
      case AppLockMode.setup:
        return "Enter New 4-Digit PIN";
      case AppLockMode.confirm:
        return "Re-Enter PIN to Confirm";
      case AppLockMode.disable:
        return "Enter PIN to Disable App Lock";
      case AppLockMode.change:
        return "Enter Current PIN";
    }
  }

  String _getSubtitleText(AppLockProvider lockProvider) {
    switch (_currentMode) {
      case AppLockMode.unlock:
        return lockProvider.isBiometricEnabled
            ? "Enter 4-digit PIN or scan fingerprint to unlock"
            : "Enter your 4-digit PIN to access LinkStream";
      case AppLockMode.setup:
        return "Set a secure PIN to protect your links";
      case AppLockMode.confirm:
        return "Confirm your new Security PIN";
      case AppLockMode.disable:
        return "Verify current PIN to remove lock protection";
      case AppLockMode.change:
        return "Verify your current PIN before changing";
    }
  }

  @override
  Widget build(BuildContext context) {
    final lockProvider = context.watch<AppLockProvider>();
    final isFullscreenUnlock = _currentMode == AppLockMode.unlock;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: !isFullscreenUnlock
          ? AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context, false),
              ),
            )
          : null,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28.0),
          child: Column(
            children: [
              const Spacer(flex: 1),

              // Lock Icon Header
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primaryLight.withValues(alpha: 0.3),
                      const Color(0xFFEC4899).withValues(alpha: 0.2),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(color: AppColors.primaryLight.withValues(alpha: 0.5), width: 2),
                ),
                child: Icon(
                  _currentMode == AppLockMode.unlock && lockProvider.isBiometricEnabled
                      ? Icons.fingerprint_rounded
                      : Icons.lock_rounded,
                  color: Colors.white,
                  size: 36,
                ),
              ),

              const SizedBox(height: 24),

              Text(
                _getTitleText(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                _getSubtitleText(lockProvider),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 14,
                ),
              ),

              const SizedBox(height: 32),

              // PIN Indicator Dots with Shake Animation
              AnimatedBuilder(
                animation: _shakeAnimation,
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(_shakeAnimation.value * (1 - _shakeController.value), 0),
                    child: child,
                  );
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(4, (index) {
                    final isFilled = index < _enteredPin.length;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isFilled ? AppColors.primaryLight : Colors.transparent,
                        border: Border.all(
                          color: isFilled ? AppColors.primaryLight : Colors.white54,
                          width: 2,
                        ),
                        boxShadow: isFilled
                            ? [
                                BoxShadow(
                                  color: AppColors.primaryLight.withValues(alpha: 0.6),
                                  blurRadius: 10,
                                  spreadRadius: 2,
                                )
                              ]
                            : null,
                      ),
                    );
                  }),
                ),
              ),

              const SizedBox(height: 16),

              // Error Text
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _errorText.isNotEmpty ? 1.0 : 0.0,
                child: Text(
                  _errorText,
                  style: const TextStyle(
                    color: Color(0xFFF43F5E),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),

              const Spacer(flex: 1),

              // Numeric Keypad Grid
              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: ['1', '2', '3'].map((digit) => _buildKeypadButton(digit)).toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: ['4', '5', '6'].map((digit) => _buildKeypadButton(digit)).toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: ['7', '8', '9'].map((digit) => _buildKeypadButton(digit)).toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      if (_currentMode == AppLockMode.unlock &&
                          lockProvider.isBiometricEnabled)
                        SizedBox(
                          width: 72,
                          height: 72,
                          child: IconButton(
                            onPressed: _tryBiometricAuth,
                            icon: Icon(Icons.fingerprint_rounded, color: AppColors.primaryLight, size: 36),
                          ),
                        )
                      else
                        const SizedBox(width: 72),
                      _buildKeypadButton('0'),
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: IconButton(
                          onPressed: _onBackspace,
                          icon: const Icon(Icons.backspace_outlined, color: Colors.white70, size: 26),
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const Spacer(flex: 1),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadButton(String digit) {
    return InkWell(
      onTap: () => _onKeyPress(digit),
      borderRadius: BorderRadius.circular(36),
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.08),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Center(
          child: Text(
            digit,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

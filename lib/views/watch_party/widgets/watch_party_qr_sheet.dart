import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shows QR Code Scan / Share sheet
void showWatchPartyQrSheet(BuildContext context, {Function(String code)? onCodeScanned}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => _WatchPartyQrSheet(onCodeScanned: onCodeScanned),
  );
}

class _WatchPartyQrSheet extends StatefulWidget {
  final Function(String code)? onCodeScanned;

  const _WatchPartyQrSheet({this.onCodeScanned});

  @override
  State<_WatchPartyQrSheet> createState() => _WatchPartyQrSheetState();
}

class _WatchPartyQrSheetState extends State<_WatchPartyQrSheet> {
  final TextEditingController _manualPinController = TextEditingController();

  @override
  void dispose() {
    _manualPinController.dispose();
    super.dispose();
  }

  void _submitCode(String code) {
    if (code.trim().isNotEmpty) {
      Navigator.of(context).pop();
      widget.onCodeScanned?.call(code.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Drag handle
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 20),

          Text(
            "Scan QR Code",
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E1611),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "Point your camera at a friend's party QR code",
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF756F68)),
          ),
          const SizedBox(height: 24),

          // Scanner Frame Simulation
          Container(
            width: 210,
            height: 210,
            decoration: BoxDecoration(
              color: const Color(0xFFF7F5F0),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF0084FF), width: 2),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.qr_code_scanner_rounded,
                  size: 90,
                  color: const Color(0xFF0084FF).withValues(alpha: 0.8),
                ),
                Positioned(
                  bottom: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "Align QR code inside box",
                      style: GoogleFonts.inter(fontSize: 11, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Or enter manually
          Text(
            "Or enter 6-digit PIN manually",
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: const Color(0xFFA8A29E),
            ),
          ),
          const SizedBox(height: 10),

          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF7F5F0),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFEFECE6)),
            ),
            child: TextField(
              controller: _manualPinController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1E1611),
                letterSpacing: 4,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                hintText: "• • • • • •",
                hintStyle: GoogleFonts.inter(fontSize: 18, color: const Color(0xFFA8A29E)),
                counterText: "",
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded, color: Color(0xFF0084FF)),
                  onPressed: () => _submitCode(_manualPinController.text),
                ),
              ),
              onSubmitted: _submitCode,
            ),
          ),
        ],
      ),
    );
  }
}

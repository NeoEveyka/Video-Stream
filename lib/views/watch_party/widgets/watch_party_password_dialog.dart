import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Shows an elegant password verification dialog for Private Watch Parties
Future<String?> showWatchPartyPasswordDialog(BuildContext context, {String partyTitle = ''}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _WatchPartyPasswordDialog(partyTitle: partyTitle),
  );
}

class _WatchPartyPasswordDialog extends StatefulWidget {
  final String partyTitle;

  const _WatchPartyPasswordDialog({required this.partyTitle});

  @override
  State<_WatchPartyPasswordDialog> createState() => _WatchPartyPasswordDialogState();
}

class _WatchPartyPasswordDialogState extends State<_WatchPartyPasswordDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _obscureText = true;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _errorText = 'Please enter the room password');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: Colors.white,
      elevation: 12,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Lock icon avatar
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFF0084FF).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_rounded,
                color: Color(0xFF0084FF),
                size: 28,
              ),
            ),
            const SizedBox(height: 16),

            // Title
            Text(
              "Private Party",
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1E1611),
              ),
            ),
            const SizedBox(height: 6),

            // Subtitle
            Text(
              widget.partyTitle.isNotEmpty
                  ? 'Enter password to join "${widget.partyTitle}"'
                  : "This party is password-protected by the host. Enter the party password to join.",
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: const Color(0xFF756F68),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),

            // Password Field
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF7F5F0),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _errorText != null ? const Color(0xFFEF4444) : const Color(0xFFEFECE6),
                  width: 1.2,
                ),
              ),
              child: TextField(
                controller: _controller,
                obscureText: _obscureText,
                autofocus: true,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1E1611),
                ),
                decoration: InputDecoration(
                  hintText: "Enter Party Password",
                  hintStyle: GoogleFonts.inter(
                    fontSize: 14,
                    color: const Color(0xFFA8A29E),
                  ),
                  prefixIcon: const Icon(Icons.key_rounded, color: Color(0xFF756F68), size: 20),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureText ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: const Color(0xFF756F68),
                      size: 20,
                    ),
                    onPressed: () => setState(() => _obscureText = !_obscureText),
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                onSubmitted: (_) => _submit(),
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _errorText!,
                  style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFFEF4444)),
                ),
              ),
            ],
            const SizedBox(height: 22),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      side: const BorderSide(color: Color(0xFFEFECE6)),
                    ),
                    child: Text(
                      "Cancel",
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF756F68),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0084FF),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    child: Text(
                      "Join Party",
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

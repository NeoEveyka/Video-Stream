import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Systematic "How it works" Guide Bottom Sheet
void showWatchPartyHowItWorksSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => const _WatchPartyHowItWorksSheet(),
  );
}

class _WatchPartyHowItWorksSheet extends StatelessWidget {
  const _WatchPartyHowItWorksSheet();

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Header
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFF0084FF).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.live_tv_rounded, color: Color(0xFF0084FF), size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "How Watch Party Works",
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1E1611),
                      ),
                    ),
                    Text(
                      "Stream synchronized video with friends",
                      style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF756F68)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          _buildStep(
            number: "1",
            title: "Join with Code or Browse",
            desc: "Enter a 6-digit party code to instantly jump in, or browse public parties and join with a single tap.",
            icon: Icons.pin_rounded,
          ),
          const SizedBox(height: 16),

          _buildStep(
            number: "2",
            title: "Public vs Private Parties",
            desc: "Public parties can be joined by anyone directly. Private parties can be password-protected for your squad.",
            icon: Icons.lock_outline_rounded,
          ),
          const SizedBox(height: 16),

          _buildStep(
            number: "3",
            title: "Ultra-Fast Playback Sync",
            desc: "Whenever the host plays, pauses, or seeks, everyone's video player synchronizes down to the millisecond.",
            icon: Icons.sync_rounded,
          ),
          const SizedBox(height: 16),

          _buildStep(
            number: "4",
            title: "Voice Chat, Danmaku & Reactions",
            desc: "Talk in real time via high-definition WebRTC voice, burst floating emoji reactions, or chat in the room.",
            icon: Icons.forum_rounded,
          ),
          const SizedBox(height: 26),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0084FF),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: Text(
                "Got it!",
                style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep({
    required String number,
    required String title,
    required String desc,
    required IconData icon,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: const Color(0xFFF7F5F0),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFEFECE6)),
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: GoogleFonts.outfit(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E1611),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1E1611),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: const Color(0xFF756F68),
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

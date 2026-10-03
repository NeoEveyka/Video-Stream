import 'package:flutter/material.dart';

class StudyProgressBadge extends StatelessWidget {
  final double percentage;
  final bool isCompleted;
  final bool showLabel;

  const StudyProgressBadge({
    super.key,
    required this.percentage,
    this.isCompleted = false,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    if (isCompleted || percentage >= 1.0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.6), width: 1),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 14),
            SizedBox(width: 4),
            Text(
              'Completed',
              style: TextStyle(
                color: Color(0xFF10B981),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    if (percentage > 0) {
      final percentInt = (percentage * 100).toInt();
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.6), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(
                value: percentage,
                strokeWidth: 2,
                color: const Color(0xFFF59E0B),
                backgroundColor: const Color(0xFFF59E0B).withValues(alpha: 0.2),
              ),
            ),
            if (showLabel) ...[
              const SizedBox(width: 6),
              Text(
                '$percentInt% done',
                style: const TextStyle(
                  color: Color(0xFFF59E0B),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

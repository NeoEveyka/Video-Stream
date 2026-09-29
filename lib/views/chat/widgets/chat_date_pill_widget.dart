import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class ChatDatePillWidget extends StatelessWidget {
  final DateTime date;

  const ChatDatePillWidget({
    super.key,
    required this.date,
  });

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    if (dt.year == now.year) {
      return DateFormat('MMMM d').format(dt); // e.g. "September 27"
    } else {
      return DateFormat('MMMM d, yyyy').format(dt);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF111822).withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          _formatDate(date),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}

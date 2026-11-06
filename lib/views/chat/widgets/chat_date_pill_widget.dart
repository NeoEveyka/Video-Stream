import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../services/chat_theme_service.dart';

class ChatDatePillWidget extends StatelessWidget {
  final DateTime date;

  static final Map<int, String> _dateCache = {};
  static final DateFormat _monthDayFormatter = DateFormat('MMMM d');
  static final DateFormat _fullDateFormatter = DateFormat('MMMM d, yyyy');

  final ChatThemeModel? currentTheme;
  final String? chatId;

  const ChatDatePillWidget({
    super.key,
    required this.date,
    this.currentTheme,
    this.chatId,
  });

  static String _formatDate(DateTime dt) {
    final key = dt.year * 10000 + dt.month * 100 + dt.day;
    final cached = _dateCache[key];
    if (cached != null) return cached;
    final now = DateTime.now();
    final str = dt.year == now.year
        ? _monthDayFormatter.format(dt)
        : _fullDateFormatter.format(dt);
    _dateCache[key] = str;
    return str;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ChatThemeService.instance,
      builder: (context, _) {
        final currentTheme = this.currentTheme ??
            ChatThemeService.instance.getEffectiveTheme(chatId);
        final isLight = currentTheme.isLight;

        return Center(
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: isLight
                  ? Colors.black.withValues(alpha: 0.10)
                  : currentTheme.podBackground.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isLight
                    ? Colors.black.withValues(alpha: 0.06)
                    : currentTheme.podBorder.withValues(alpha: 0.6),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: isLight
                      ? const Color(0x08000000)
                      : Colors.black.withValues(alpha: 0.25),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              _formatDate(date),
              style: TextStyle(
                color: isLight ? const Color(0xFF1E293B) : currentTheme.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
        );
      },
    );
  }
}

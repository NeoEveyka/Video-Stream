import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/channel_model.dart';
import '../services/epg_service.dart';
import '../utils/constants.dart';

class EpgGuideCard extends StatelessWidget {
  final ChannelModel channel;
  final VoidCallback? onViewFullSchedule;

  const EpgGuideCard({
    super.key,
    required this.channel,
    this.onViewFullSchedule,
  });

  @override
  Widget build(BuildContext context) {
    final currentProg = EpgService.getCurrentProgram(channel);
    final nextProg = EpgService.getNextProgram(channel);
    final timeFormat = DateFormat('hh:mm a');

    final progressVal = currentProg.progress;
    final minsLeft = currentProg.minutesRemaining;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.glassBorder),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: LIVE NOW badge & Category Tag ─────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.6)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.fiber_manual_record_rounded, color: Colors.redAccent, size: 8),
                    SizedBox(width: 4),
                    Text(
                      "LIVE NOW",
                      style: TextStyle(
                        color: Colors.redAccent,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primaryAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.primaryAccent.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    currentProg.category.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.primaryLight,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
              if (onViewFullSchedule != null) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: onViewFullSchedule,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "Full Schedule",
                          style: TextStyle(
                            color: AppColors.primaryLight,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(width: 3),
                        Icon(Icons.calendar_month_rounded, color: AppColors.primaryLight, size: 13),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 12),

          // ── Current Program Title & Description ───────────────────────────
          Text(
            currentProg.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            currentProg.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              height: 1.3,
            ),
          ),

          const SizedBox(height: 12),

          // ── Time & Animated Progress Bar ─────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  "${timeFormat.format(currentProg.startTime)} - ${timeFormat.format(currentProg.endTime)}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                minsLeft > 0 ? "$minsLeft mins left" : "Ending soon",
                style: TextStyle(color: AppColors.secondary, fontSize: 11.5, fontWeight: FontWeight.bold),
              ),
            ],
          ),

          const SizedBox(height: 6),

          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressVal,
              backgroundColor: AppColors.glassBorder,
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryLight),
              minHeight: 5,
            ),
          ),

          // ── Up Next Preview ──────────────────────────────────────────────
          if (nextProg != null) ...[
            const SizedBox(height: 14),
            Divider(color: AppColors.glassBorder, height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.skip_next_rounded, color: AppColors.textMuted, size: 16),
                const SizedBox(width: 6),
                Text(
                  "UP NEXT:",
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "${nextProg.title} (${timeFormat.format(nextProg.startTime)})",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class EpgScheduleSheet extends StatelessWidget {
  final ChannelModel channel;

  const EpgScheduleSheet({super.key, required this.channel});

  static void show(BuildContext context, ChannelModel channel) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EpgScheduleSheet(channel: channel),
    );
  }

  @override
  Widget build(BuildContext context) {
    final schedule = EpgService.getFullDaySchedule(channel);
    final timeFormat = DateFormat('hh:mm a');

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Handle pill
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.glassBorder,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // Sheet Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    channel.logoUrl,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      width: 44,
                      height: 44,
                      color: AppColors.glassBorder,
                      child: Icon(Icons.live_tv_rounded, color: AppColors.primaryLight, size: 24),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Today's 24-Hour EPG Schedule • ${channel.genre}",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          Divider(color: AppColors.glassBorder, height: 1),

          // Schedule Timeline List
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              itemCount: schedule.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final program = schedule[index];
                final isLive = program.isLive;
                final isPast = program.isPast;

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isLive
                        ? AppColors.primaryAccent.withValues(alpha: 0.12)
                        : (isPast ? Colors.white.withValues(alpha: 0.02) : AppColors.surface),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isLive ? AppColors.primaryLight : AppColors.glassBorder,
                      width: isLive ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Time indicator column
                      SizedBox(
                        width: 75,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              timeFormat.format(program.startTime),
                              style: TextStyle(
                                color: isLive
                                    ? AppColors.primaryLight
                                    : (isPast ? AppColors.textMuted : AppColors.textPrimary),
                                fontSize: 13,
                                fontWeight: isLive ? FontWeight.bold : FontWeight.w600,
                              ),
                            ),
                            Text(
                              "to ${timeFormat.format(program.endTime)}",
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 12),

                      // Program details
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    program.title,
                                    style: TextStyle(
                                      color: isPast ? AppColors.textMuted : AppColors.textPrimary,
                                      fontSize: 14,
                                      fontWeight: isLive ? FontWeight.bold : FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (isLive)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.redAccent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      "LIVE",
                                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  )
                                else if (isPast)
                                  Icon(Icons.check_circle_rounded, color: AppColors.textMuted, size: 16),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              program.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isPast ? AppColors.textMuted.withValues(alpha: 0.6) : AppColors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                            if (isLive) ...[
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: program.progress,
                                  backgroundColor: AppColors.glassBorder,
                                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryLight),
                                  minHeight: 4,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
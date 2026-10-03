import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/study_models.dart';
import '../../../providers/study_course_provider.dart';
import 'pw_thor_theme.dart';
import 'views/pw_thor_batch_detail_view.dart';

class PWThorBatchCard extends StatelessWidget {
  final StudyBatch batch;
  final bool isEnrolledView;

  const PWThorBatchCard({
    super.key,
    required this.batch,
    this.isEnrolledView = false,
  });

  @override
  Widget build(BuildContext context) {
    final studyProvider = context.watch<StudyCourseProvider>();
    final isEnrolled = isEnrolledView || studyProvider.isBatchEnrolled(batch.id);

    return Container(
      decoration: BoxDecoration(
        color: PWThorColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PWThorColors.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Title & 'New' Badge Header ─────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    batch.title,
                    style: const TextStyle(
                      color: PWThorColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: PWThorColors.amberAccent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    "New",
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Banner Image ───────────────────────────────────────────────────
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Image.network(
              batch.thumbnail,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                color: const Color(0xFF1E293B),
                child: const Center(
                  child: Icon(Icons.school_rounded, color: Colors.white38, size: 40),
                ),
              ),
            ),
          ),

          // ── Meta Details ───────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Language Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    batch.language.isNotEmpty ? batch.language : "Hinglish",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                // Target Exam / Class
                Row(
                  children: [
                    const Icon(Icons.person_outline_rounded,
                        color: PWThorColors.textSecondary, size: 14),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "For ${batch.instructor.isNotEmpty ? batch.instructor : batch.category}",
                        style: const TextStyle(
                          color: PWThorColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 4),

                // Schedule Dates
                Row(
                  children: [
                    const Icon(Icons.calendar_today_outlined,
                        color: PWThorColors.textSecondary, size: 13),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "Starts on ${batch.startDate.isNotEmpty ? batch.startDate : '16/03/2026'} | Ends on ${batch.endDate.isNotEmpty ? batch.endDate : '31/01/2027'}",
                        style: const TextStyle(
                          color: PWThorColors.textMuted,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // Pricing Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Text(
                          "₹ FREE ",
                          style: TextStyle(
                            color: PWThorColors.greenLight,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          "₹0",
                          style: TextStyle(
                            color: PWThorColors.textMuted,
                            fontSize: 12,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF065F46),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        "100% Free For Students",
                        style: TextStyle(
                          color: Color(0xFF34D399),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // ── Action Buttons Row ───────────────────────────────────────
                Row(
                  children: [
                    // Study Button
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F141F),
                          side: const BorderSide(color: PWThorColors.border),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () {
                          studyProvider.selectBatch(batch);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PWThorBatchDetailView(batch: batch),
                            ),
                          );
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.school_outlined, color: Colors.white, size: 16),
                            SizedBox(width: 6),
                            Text(
                              "Study",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    // Enroll / Unenroll Button
                    if (isEnrolled)
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: PWThorColors.redAccent,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () async {
                            await studyProvider.unenrollBatch(batch.id);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text("Unenrolled from ${batch.title}"),
                                  backgroundColor: PWThorColors.redAccent,
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Icon(Icons.cancel_outlined, color: Colors.white, size: 16),
                              SizedBox(width: 4),
                              Text(
                                "Unenroll",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () async {
                            await studyProvider.enrollBatch(batch);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text("Enrolled in ${batch.title} (+25 XP)"),
                                  backgroundColor: const Color(0xFF10B981),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Text(
                                "Enroll Now",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(Icons.bookmark_border_rounded, color: Colors.white, size: 16),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

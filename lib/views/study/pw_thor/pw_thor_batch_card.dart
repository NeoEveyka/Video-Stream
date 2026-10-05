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
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: PWThorColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PWThorColors.border, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            studyProvider.selectBatch(batch);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PWThorBatchDetailView(batch: batch),
              ),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── 1. Header: Title & Badges ───────────────────────────────────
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
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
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

              // ── 2. Thumbnail with AspectRatio ──────────────────────────────
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      batch.thumbnail,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        color: const Color(0xFF1E293B),
                        child: const Center(
                          child: Icon(Icons.school_rounded, color: Colors.white38, size: 44),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 8,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.white24, width: 0.8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.translate_rounded, color: Colors.white70, size: 12),
                            const SizedBox(width: 4),
                            Text(
                              batch.language.isNotEmpty ? batch.language : "Hinglish",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── 3. Meta Details & Action Row ────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Instructor / Target Exam
                    Row(
                      children: [
                        const Icon(Icons.person_outline_rounded, color: PWThorColors.textSecondary, size: 14),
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

                    const SizedBox(height: 6),

                    // Schedule Dates
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, color: PWThorColors.textSecondary, size: 13),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            "Starts: ${batch.startDate.isNotEmpty ? batch.startDate : '16/03/2026'}  •  Ends: ${batch.endDate.isNotEmpty ? batch.endDate : '31/01/2027'}",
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

                    // Price & Discount row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: const [
                            Text(
                              "₹ FREE ",
                              style: TextStyle(
                                color: PWThorColors.greenLight,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              "₹4,999",
                              style: TextStyle(
                                color: PWThorColors.textMuted,
                                fontSize: 11.5,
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
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Actions Row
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
                                borderRadius: BorderRadius.circular(10),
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
                                Icon(Icons.play_lesson_rounded, color: Colors.white, size: 15),
                                SizedBox(width: 6),
                                Text(
                                  "Study Now",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(width: 10),

                        // Enroll / Enrolled Button (Persists to local storage!)
                        if (isEnrolled)
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF064E3B),
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                elevation: 0,
                              ),
                              onPressed: () async {
                                await studyProvider.unenrollBatch(batch.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text("Removed from My Batches"),
                                      backgroundColor: PWThorColors.redAccent,
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 16),
                                  SizedBox(width: 5),
                                  Text(
                                    "Enrolled",
                                    style: TextStyle(
                                      color: Color(0xFF34D399),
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
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                elevation: 2,
                              ),
                              onPressed: () async {
                                await studyProvider.enrollBatch(batch);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text("Enrolled & Saved to phone storage! (+25 XP)"),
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
                                    "Enroll Free",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(width: 4),
                                  Icon(Icons.bookmark_add_rounded, color: Colors.white, size: 16),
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
        ),
      ),
    );
  }
}

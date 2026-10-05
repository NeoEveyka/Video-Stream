import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../providers/study_course_provider.dart';
import '../pw_thor_batch_card.dart';
import '../pw_thor_theme.dart';

class PWThorMyBatchesView extends StatelessWidget {
  final VoidCallback onExploreBatches;

  const PWThorMyBatchesView({
    super.key,
    required this.onExploreBatches,
  });

  @override
  Widget build(BuildContext context) {
    final studyProvider = context.watch<StudyCourseProvider>();
    final enrolledBatches = studyProvider.enrolledBatches;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
      children: [
        // ── Header Row ───────────────────────────────────────────────────────
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "My Batches",
                  style: TextStyle(
                    color: PWThorColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: const [
                    Icon(Icons.offline_pin_rounded, color: Color(0xFF10B981), size: 13),
                    SizedBox(width: 4),
                    Text(
                      "Saved on Phone Storage",
                      style: TextStyle(
                        color: Color(0xFF34D399),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF064E3B),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF059669)),
              ),
              child: Text(
                "${enrolledBatches.length} Enrolled",
                style: const TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        if (enrolledBatches.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: PWThorColors.surfaceCard,
                      shape: BoxShape.circle,
                      border: Border.all(color: PWThorColors.border),
                    ),
                    child: const Icon(Icons.school_outlined, color: PWThorColors.textSecondary, size: 48),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    "No enrolled batches yet",
                    style: TextStyle(
                      color: PWThorColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      "Enroll in any batch to save it directly to your phone storage and resume lectures anytime.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: PWThorColors.textMuted,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 3,
                    ),
                    icon: const Icon(Icons.explore_rounded, size: 18),
                    onPressed: onExploreBatches,
                    label: const Text(
                      "Explore All Batches",
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final isTablet = constraints.maxWidth >= 650;
              if (isTablet) {
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: 0.82,
                  ),
                  itemCount: enrolledBatches.length,
                  itemBuilder: (context, index) {
                    return PWThorBatchCard(
                      batch: enrolledBatches[index],
                      isEnrolledView: true,
                    );
                  },
                );
              }

              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: enrolledBatches.length,
                itemBuilder: (context, index) {
                  return PWThorBatchCard(
                    batch: enrolledBatches[index],
                    isEnrolledView: true,
                  );
                },
              );
            },
          ),
      ],
    );
  }
}

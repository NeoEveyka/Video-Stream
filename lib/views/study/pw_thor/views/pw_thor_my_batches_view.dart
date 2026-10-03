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

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title
          const Text(
            "My Batches",
            style: TextStyle(
              color: PWThorColors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 20),

          if (enrolledBatches.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 80),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: const BoxDecoration(
                        color: PWThorColors.surfaceCard,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.school_outlined,
                          color: PWThorColors.textSecondary, size: 48),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      "You haven't enrolled in any batch yet.",
                      style: TextStyle(
                        color: PWThorColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      "Explore our full syllabus batches and start learning today.",
                      style: TextStyle(
                        color: PWThorColors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: PWThorColors.greenLight,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: onExploreBatches,
                      child: const Text(
                        "Browse All Batches",
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                int crossAxisCount = 3;
                if (constraints.maxWidth < 650) {
                  crossAxisCount = 1;
                } else if (constraints.maxWidth < 1000) {
                  crossAxisCount = 2;
                }

                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childAspectRatio: crossAxisCount == 1 ? 0.95 : 0.85,
                  ),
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
      ),
    );
  }
}

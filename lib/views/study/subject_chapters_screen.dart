import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/study_models.dart';
import '../../../providers/study_course_provider.dart';
import '../../../utils/constants.dart';
import 'chapter_content_screen.dart';
import 'widgets/study_progress_badge.dart';

class SubjectChaptersScreen extends StatelessWidget {
  final StudyBatch batch;
  final StudySubject subject;

  const SubjectChaptersScreen({
    super.key,
    required this.batch,
    required this.subject,
  });

  @override
  Widget build(BuildContext context) {
    final chapters = subject.chapters;
    final studyProvider = context.watch<StudyCourseProvider>();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Row(
          children: [
            if (subject.icon.isNotEmpty) ...[
              Text(subject.icon, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subject.name,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    "${chapters.length} Chapters • ${subject.teacher}",
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: chapters.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.folder_open_rounded,
                      size: 60, color: AppColors.textMuted),
                  const SizedBox(height: 16),
                  Text(
                    "No chapters available in this subject yet.",
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              itemCount: chapters.length,
              itemBuilder: (context, index) {
                final chapter = chapters[index];

                // Calculate completed lectures for this chapter
                int completedInChapter = 0;
                for (final lec in chapter.lectures) {
                  if (studyProvider.isLectureCompleted(lec.id)) {
                    completedInChapter++;
                  }
                }
                final progress = chapter.lectures.isNotEmpty
                    ? completedInChapter / chapter.lectures.length
                    : 0.0;
                final isChapterDone = chapter.lectures.isNotEmpty &&
                    completedInChapter == chapter.lectures.length;

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isChapterDone
                          ? const Color(0xFF10B981).withValues(alpha: 0.4)
                          : AppColors.cardBorder.withValues(alpha: 0.6),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChapterContentScreen(
                              batch: batch,
                              subject: subject,
                              chapter: chapter,
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Chapter Number Badge
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: isChapterDone
                                        ? const Color(0xFF10B981)
                                            .withValues(alpha: 0.2)
                                        : AppColors.primary
                                            .withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isChapterDone
                                          ? const Color(0xFF10B981)
                                          : AppColors.primary
                                              .withValues(alpha: 0.4),
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    "CH ${chapter.chapterNumber.toString().padLeft(2, '0')}",
                                    style: TextStyle(
                                      color: isChapterDone
                                          ? const Color(0xFF10B981)
                                          : AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),

                                // Chapter Title
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        chapter.title,
                                        style: TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          height: 1.3,
                                        ),
                                      ),
                                      if (chapter.description.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          chapter.description,
                                          style: TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 12,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                const SizedBox(width: 8),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textMuted,
                                  size: 24,
                                ),
                              ],
                            ),

                            const SizedBox(height: 14),

                            // Footer row with stats & progress
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.play_circle_outline_rounded,
                                        size: 15, color: AppColors.textMuted),
                                    const SizedBox(width: 5),
                                    Text(
                                      "${chapter.totalLectures > 0 ? chapter.totalLectures : chapter.lectures.length} Lectures",
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (chapter.resources.isNotEmpty) ...[
                                      const SizedBox(width: 12),
                                      Icon(Icons.description_outlined,
                                          size: 15,
                                          color: AppColors.textMuted),
                                      const SizedBox(width: 5),
                                      Text(
                                        "${chapter.resources.length} PDFs",
                                        style: TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                StudyProgressBadge(
                                  percentage: progress,
                                  isCompleted: isChapterDone,
                                ),
                              ],
                            ),

                            if (progress > 0 && !isChapterDone) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  backgroundColor:
                                      AppColors.surfaceLight,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      AppColors.primary),
                                  minHeight: 3,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

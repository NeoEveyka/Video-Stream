import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/study_models.dart';
import '../../../models/link_model.dart';
import '../../../providers/study_course_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../utils/constants.dart';
import '../../player/video_player_screen.dart';

import '../../../services/study_key_service.dart';
import '../pw_thor/views/pw_thor_key_screen.dart';

class LectureTile extends StatelessWidget {
  final StudyLecture lecture;
  final StudyBatch batch;
  final StudySubject subject;
  final StudyChapter chapter;

  const LectureTile({
    super.key,
    required this.lecture,
    required this.batch,
    required this.subject,
    required this.chapter,
  });

  Future<void> _playLecture(BuildContext context) async {
    final studyProvider = context.read<StudyCourseProvider>();
    final user = context.read<AuthProvider>().userModel;

    final isPwStream = lecture.videoUrl.contains('pwthor') ||
        lecture.videoUrl.contains('penpencil') ||
        lecture.videoUrl.contains('pw.live') ||
        lecture.videoUrl.contains('isLocked=true');

    if (isPwStream) {
      final keyInfo = await StudyKeyService.instance.getActiveKeyInfo();
      if (!keyInfo.isValid && context.mounted) {
        showModalBottomSheet(
          context: context,
          backgroundColor: const Color(0xFF1E2433),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (ctx) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    Icon(Icons.vpn_key_rounded, color: Color(0xFFF59E0B), size: 24),
                    SizedBox(width: 10),
                    Text(
                      "24h Study Key Required",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  "Is lecture ko play karne ke liye active 24-Hour Study Key zaroori hai. In-app key generate karne par key automatically save ho jayegi aur sabhi users access kar sakenge.",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const PWThorKeyScreen()),
                      );
                    },
                    icon: const Icon(Icons.bolt_rounded, size: 20),
                    label: const Text(
                      "Generate In-App Key (24h Pass)",
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        return;
      }
    }

    // Update progress on play
    studyProvider.updateProgress(
      lectureId: lecture.id,
      batchId: batch.id,
      subjectId: subject.id,
      chapterId: chapter.id,
      lectureTitle: lecture.title,
      batchTitle: batch.title,
      watchedSeconds: lecture.watchedSeconds > 0 ? lecture.watchedSeconds : 10,
      totalSeconds: lecture.durationSeconds > 0 ? lecture.durationSeconds : 3600,
    );

    final linkModel = LinkModel(
      id: 'study_${lecture.id}',
      title: lecture.title,
      originalUrl: lecture.videoUrl,
      extractedMp4Url: lecture.videoUrl,
      duration: lecture.duration,
      category: 'Educational',
      thumbnailUrl: lecture.thumbnail.isNotEmpty ? lecture.thumbnail : batch.thumbnail,
      userName: lecture.teacher.isNotEmpty ? lecture.teacher : batch.instructor,
      userId: user.uid.isNotEmpty ? user.uid : 'guest',
      createdAt: DateTime.now(),
      isPublic: false,
    );

    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(
            link: linkModel,
            isTempPlayback: true,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final studyProvider = context.watch<StudyCourseProvider>();
    final isCompleted = studyProvider.isLectureCompleted(lecture.id);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCompleted
              ? const Color(0xFF10B981).withValues(alpha: 0.4)
              : AppColors.cardBorder.withValues(alpha: 0.6),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _playLecture(context),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Lecture Number / Icon
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: isCompleted
                            ? const LinearGradient(
                                colors: [Color(0xFF10B981), Color(0xFF059669)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : LinearGradient(
                                colors: [
                                  AppColors.primary.withValues(alpha: 0.8),
                                  AppColors.primary,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          lecture.lectureNumber.toString().padLeft(2, '0'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    if (isCompleted)
                      Positioned(
                        bottom: -2,
                        right: -2,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_circle_rounded,
                            size: 14,
                            color: Color(0xFF10B981),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 14),

                // Lecture Information
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lecture.title,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (lecture.teacher.isNotEmpty) ...[
                            Icon(Icons.person_outline_rounded,
                                size: 13, color: AppColors.textMuted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                lecture.teacher,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          if (lecture.duration.isNotEmpty) ...[
                            Icon(Icons.access_time_rounded,
                                size: 13, color: AppColors.textMuted),
                            const SizedBox(width: 4),
                            Text(
                              lecture.duration,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // Checkmark Toggle & Play Action
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        isCompleted
                            ? Icons.check_circle_rounded
                            : Icons.check_circle_outline_rounded,
                        color: isCompleted
                            ? const Color(0xFF10B981)
                            : AppColors.textMuted,
                        size: 24,
                      ),
                      tooltip: isCompleted ? "Mark as Unwatched" : "Mark as Watched",
                      onPressed: () {
                        studyProvider.toggleLectureCompleted(
                          lectureId: lecture.id,
                          batchId: batch.id,
                          subjectId: subject.id,
                          chapterId: chapter.id,
                          lectureTitle: lecture.title,
                          batchTitle: batch.title,
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

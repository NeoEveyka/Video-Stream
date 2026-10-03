import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../models/study_models.dart';
import '../../../providers/study_course_provider.dart';
import '../../../utils/constants.dart';
import 'widgets/lecture_tile.dart';

class ChapterContentScreen extends StatefulWidget {
  final StudyBatch batch;
  final StudySubject subject;
  final StudyChapter chapter;

  const ChapterContentScreen({
    super.key,
    required this.batch,
    required this.subject,
    required this.chapter,
  });

  @override
  State<ChapterContentScreen> createState() => _ChapterContentScreenState();
}

class _ChapterContentScreenState extends State<ChapterContentScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late List<StudyLecture> _lectures;
  late List<StudyResource> _resources;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _lectures = List.from(widget.chapter.lectures);
    _resources = List.from(widget.chapter.resources);

    if (_lectures.isEmpty && _resources.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadLiveContents();
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadLiveContents() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final provider = context.read<StudyCourseProvider>();
      final subjectSlug = widget.subject.subjectUrl.isNotEmpty
          ? widget.subject.subjectUrl
          : widget.subject.id;
      final topicSlug = widget.chapter.chapterUrl.isNotEmpty
          ? widget.chapter.chapterUrl
          : widget.chapter.id;

      final res = await provider.loadChapterContents(
        batchId: widget.batch.id,
        subjectSlug: subjectSlug,
        topicSlug: topicSlug,
        batchImage: widget.batch.thumbnail,
        fallbackTeacher: widget.subject.teacher,
      );

      if (mounted) {
        setState(() {
          _lectures = res.lectures;
          _resources = res.resources;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading live chapter contents: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _openPdf(BuildContext context, StudyResource resource) async {
    final uri = Uri.tryParse(resource.pdfUrl);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Unable to open resource: ${resource.title}"),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.chapter.title,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              "${widget.subject.name} • ${widget.batch.title}",
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
                  )
                : const Icon(Icons.refresh_rounded, color: Colors.white70),
            tooltip: "Refresh Chapter Content",
            onPressed: _isLoading ? null : _loadLiveContents,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelColor: AppColors.primaryLight,
          unselectedLabelColor: AppColors.textMuted,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          tabs: [
            Tab(
              icon: const Icon(Icons.play_circle_fill_rounded, size: 18),
              text: "Lectures (${_lectures.length})",
            ),
            Tab(
              icon: const Icon(Icons.menu_book_rounded, size: 18),
              text: "Notes & DPPs (${_resources.length})",
            ),
          ],
        ),
      ),
      body: _isLoading && _lectures.isEmpty && _resources.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: AppColors.primary),
                  const SizedBox(height: 16),
                  Text(
                    "Extracting real lectures & PDFs...",
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Video Lectures List
                _lectures.isEmpty
                    ? _buildEmptyState(
                        icon: Icons.video_library_outlined,
                        message: "No lectures uploaded yet for this chapter.",
                      )
                    : RefreshIndicator(
                        onRefresh: _loadLiveContents,
                        color: AppColors.primary,
                        backgroundColor: AppColors.surface,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          itemCount: _lectures.length,
                          itemBuilder: (context, index) {
                            final lecture = _lectures[index];
                            return LectureTile(
                              lecture: lecture,
                              batch: widget.batch,
                              subject: widget.subject,
                              chapter: widget.chapter,
                            );
                          },
                        ),
                      ),

                // Tab 2: Notes & Study Material List
                _resources.isEmpty
                    ? _buildEmptyState(
                        icon: Icons.description_outlined,
                        message: "No notes or DPPs attached for this chapter.",
                      )
                    : RefreshIndicator(
                        onRefresh: _loadLiveContents,
                        color: AppColors.primary,
                        backgroundColor: AppColors.surface,
                        child: ListView.builder(
                          padding:
                              const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                          itemCount: _resources.length,
                          itemBuilder: (context, index) {
                            final res = _resources[index];
                            final isDpp = res.type.toUpperCase().contains('DPP');
                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.cardBorder.withValues(alpha: 0.6),
                                  width: 1,
                                ),
                              ),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 6),
                                leading: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: isDpp
                                        ? const Color(0xFF8B5CF6).withValues(alpha: 0.2)
                                        : const Color(0xFFEF4444).withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    isDpp
                                        ? Icons.assignment_rounded
                                        : Icons.picture_as_pdf_rounded,
                                    color: isDpp
                                        ? const Color(0xFF8B5CF6)
                                        : const Color(0xFFEF4444),
                                    size: 22,
                                  ),
                                ),
                                title: Text(
                                  res.title,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  "${res.type} ${res.size.isNotEmpty ? '• ${res.size}' : ''} ${res.date.isNotEmpty ? '• ${res.date}' : ''}",
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: IconButton(
                                  icon: Icon(Icons.file_download_outlined,
                                      color: AppColors.textSecondary),
                                  onPressed: () => _openPdf(context, res),
                                ),
                                onTap: () => _openPdf(context, res),
                              ),
                            );
                          },
                        ),
                      ),
              ],
            ),
    );
  }

  Widget _buildEmptyState({required IconData icon, required String message}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: AppColors.textMuted),
            const SizedBox(height: 16),
            Text(
              message,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _loadLiveContents,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text("Reload Content"),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../models/study_models.dart';
import '../../../models/link_model.dart';
import '../../../providers/study_course_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../utils/constants.dart';
import '../player/video_player_screen.dart';
import 'subject_chapters_screen.dart';
import 'widgets/lecture_tile.dart';

class BatchDetailScreen extends StatefulWidget {
  final StudyBatch batch;

  const BatchDetailScreen({
    super.key,
    required this.batch,
  });

  @override
  State<BatchDetailScreen> createState() => _BatchDetailScreenState();
}

class _BatchDetailScreenState extends State<BatchDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late StudyBatch _currentBatch;
  bool _isLoadingDetails = false;
  String _selectedSubjectFilter = 'All';

  @override
  void initState() {
    super.initState();
    _currentBatch = widget.batch;
    _tabController = TabController(length: 2, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadLiveBatchDetails();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadLiveBatchDetails() async {
    setState(() => _isLoadingDetails = true);
    final provider = context.read<StudyCourseProvider>();
    final detailed = await provider.loadBatchDetail(widget.batch.id);
    if (mounted) {
      setState(() {
        if (detailed != null) {
          _currentBatch = detailed;
        }
        _isLoadingDetails = false;
      });
    }
  }

  void _playFirstClass() {
    // Find first available lecture
    for (final subject in _currentBatch.subjects) {
      for (final chapter in subject.chapters) {
        if (chapter.lectures.isNotEmpty) {
          final lecture = chapter.lectures.first;
          final user = context.read<AuthProvider>().userModel;
          final studyProvider = context.read<StudyCourseProvider>();

          studyProvider.updateProgress(
            lectureId: lecture.id,
            batchId: _currentBatch.id,
            subjectId: subject.id,
            chapterId: chapter.id,
            lectureTitle: lecture.title,
            batchTitle: _currentBatch.title,
            watchedSeconds: 10,
            totalSeconds: lecture.durationSeconds > 0 ? lecture.durationSeconds : 3600,
          );

          final linkModel = LinkModel(
            id: 'study_${lecture.id}',
            title: lecture.title,
            originalUrl: lecture.videoUrl,
            extractedMp4Url: lecture.videoUrl,
            duration: lecture.duration,
            category: 'Educational',
            thumbnailUrl: lecture.thumbnail.isNotEmpty ? lecture.thumbnail : _currentBatch.thumbnail,
            userName: lecture.teacher.isNotEmpty ? lecture.teacher : _currentBatch.instructor,
            userId: user.uid.isNotEmpty ? user.uid : 'guest',
            createdAt: DateTime.now(),
            isPublic: false,
          );

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => VideoPlayerScreen(
                link: linkModel,
                isTempPlayback: true,
              ),
            ),
          );
          return;
        }
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("No lectures found in this batch yet."),
        backgroundColor: Colors.orange,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final batch = _currentBatch;
    final subjects = batch.subjects;

    // Collect all lectures for the Classes tab
    final List<Map<String, dynamic>> allLectureItems = [];
    for (final subject in subjects) {
      if (_selectedSubjectFilter != 'All' && subject.name != _selectedSubjectFilter) {
        continue;
      }
      for (final chapter in subject.chapters) {
        for (final lecture in chapter.lectures) {
          allLectureItems.add({
            'subject': subject,
            'chapter': chapter,
            'lecture': lecture,
          });
        }
      }
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          // Banner & Header
          SliverAppBar(
            expandedHeight: 240,
            pinned: true,
            backgroundColor: AppColors.surface,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    batch.thumbnail,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: const Color(0xFF1E293B),
                      child: const Center(
                        child: Icon(Icons.school_rounded, color: Colors.white54, size: 64),
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.black.withValues(alpha: 0.85),
                          Colors.black.withValues(alpha: 0.3),
                          AppColors.background,
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 16,
                    left: 16,
                    right: 16,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            batch.category,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 14),
                              const SizedBox(width: 4),
                              Text(
                                batch.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Course Details Section
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    batch.title,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 8),

                  if (batch.instructor.isNotEmpty) ...[
                    Row(
                      children: [
                        Icon(Icons.person_rounded, size: 16, color: AppColors.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            batch.instructor,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],

                  if (batch.description.isNotEmpty) ...[
                    Text(
                      batch.description,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Badges Row
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildChip(Icons.language_rounded, batch.language),
                      if (batch.startDate.isNotEmpty)
                        _buildChip(Icons.calendar_today_rounded, "${batch.startDate} - ${batch.endDate}"),
                      _buildChip(Icons.play_lesson_rounded, "${batch.totalLectures} Classes"),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Start Watching Class Action Button
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: _playFirstClass,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 4,
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 22),
                      label: const Text(
                        "Start Watching Classes",
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_isLoadingDetails)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primaryLight,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            "Loading live classes and syllabus from PWThor...",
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
          ),

          // Tab Bar Header
          SliverPersistentHeader(
            pinned: true,
            delegate: _SliverTabBarDelegate(
              TabBar(
                controller: _tabController,
                indicatorColor: AppColors.primary,
                indicatorWeight: 3,
                labelColor: AppColors.primaryLight,
                unselectedLabelColor: AppColors.textMuted,
                labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                tabs: [
                  Tab(
                    icon: const Icon(Icons.video_library_rounded, size: 18),
                    text: "Classes (${allLectureItems.length})",
                  ),
                  Tab(
                    icon: const Icon(Icons.menu_book_rounded, size: 18),
                    text: "Subjects (${subjects.length})",
                  ),
                ],
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            // TAB 1: CLASSES & LECTURES LIST
            _buildClassesTab(subjects, allLectureItems),

            // TAB 2: SUBJECTS LIST
            _buildSubjectsTab(subjects),
          ],
        ),
      ),
    );
  }

  Widget _buildClassesTab(
    List<StudySubject> subjects,
    List<Map<String, dynamic>> allLectureItems,
  ) {
    if (allLectureItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.video_collection_outlined, size: 54, color: AppColors.textMuted),
            const SizedBox(height: 12),
            Text(
              "No classes available in this section yet.",
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // Subject Filter Bar
        if (subjects.length > 1)
          Container(
            height: 44,
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                _buildFilterChip('All'),
                ...subjects.map((s) => _buildFilterChip(s.name)),
              ],
            ),
          ),

        // Lectures List
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 4, bottom: 24),
            itemCount: allLectureItems.length,
            itemBuilder: (context, index) {
              final item = allLectureItems[index];
              final StudyLecture lecture = item['lecture'];
              final StudyChapter chapter = item['chapter'];
              final StudySubject subject = item['subject'];

              return LectureTile(
                lecture: lecture,
                batch: _currentBatch,
                subject: subject,
                chapter: chapter,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label) {
    final isSelected = _selectedSubjectFilter == label;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedSubjectFilter = label;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? AppColors.primaryLight
                : AppColors.cardBorder.withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : AppColors.textSecondary,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildSubjectsTab(List<StudySubject> subjects) {
    if (subjects.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            "No subjects listed in this batch.",
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      itemCount: subjects.length,
      itemBuilder: (context, index) {
        final subject = subjects[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.cardBorder.withValues(alpha: 0.6),
              width: 1,
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Center(
                child: Text(
                  subject.icon.isNotEmpty ? subject.icon : '📚',
                  style: const TextStyle(fontSize: 22),
                ),
              ),
            ),
            title: Text(
              subject.name,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  "${subject.chapters.length} Chapters • ${subject.totalLectures} Classes",
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),
                if (subject.teacher.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    "Faculty: ${subject.teacher}",
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
            trailing: const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: Colors.white54,
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SubjectChaptersScreen(
                    batch: _currentBatch,
                    subject: subject,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.cardBorder.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _SliverTabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: AppColors.surface,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) {
    return false;
  }
}

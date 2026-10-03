import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../models/link_model.dart';
import '../../../../models/study_models.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/study_course_provider.dart';
import '../../../player/video_player_screen.dart';
import '../pw_thor_sidebar.dart';
import '../pw_thor_theme.dart';
import '../pw_thor_top_bar.dart';

enum PWThorContentTab {
  lectures,
  notes,
  dppQuiz,
  dppPdf,
  dppVideo,
}

class PWThorChapterContentView extends StatefulWidget {
  final StudyBatch batch;
  final StudySubject subject;
  final StudyChapter chapter;

  const PWThorChapterContentView({
    super.key,
    required this.batch,
    required this.subject,
    required this.chapter,
  });

  @override
  State<PWThorChapterContentView> createState() => _PWThorChapterContentViewState();
}

class _PWThorChapterContentViewState extends State<PWThorChapterContentView> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  PWThorContentTab _selectedTab = PWThorContentTab.lectures;
  late List<StudyLecture> _lectures;
  late List<StudyResource> _resources;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _lectures = List.from(widget.chapter.lectures);
    _resources = List.from(widget.chapter.resources);

    if (_lectures.isEmpty) {
      _loadLiveContents();
    }
  }

  Future<void> _loadLiveContents() async {
    setState(() => _isLoading = true);
    final provider = context.read<StudyCourseProvider>();
    final res = await provider.loadChapterContents(
      batchId: widget.batch.id,
      subjectSlug: widget.subject.subjectUrl.isNotEmpty ? widget.subject.subjectUrl : widget.subject.id,
      topicSlug: widget.chapter.chapterUrl.isNotEmpty ? widget.chapter.chapterUrl : widget.chapter.id,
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
  }

  List<StudyLecture> _getDisplayLectures() {
    if (_lectures.isNotEmpty) return _lectures;

    // Fallback template lectures matching Screenshot 2
    return List.generate(9, (index) {
      final int num = 9 - index;
      final String numStr = num < 10 ? '0$num' : '$num';
      final String partStr = num < 10 ? '0$num' : '$num';
      final String prevPartStr = (num - 1) < 10 ? '0${num - 1}' : '${num - 1}';

      return StudyLecture(
        id: 'lec_$num',
        lectureNumber: num,
        title: "${widget.chapter.title} $numStr : Basic Concepts (Part $partStr) and Questions (Part $prevPartStr)",
        duration: "02:${14 + (index % 5)}:${20 + (index * 4) % 60}",
        durationSeconds: 7200 + index * 60,
        date: "${21 - (index ~/ 2)} Mar 2026",
        teacher: widget.subject.teacher.isNotEmpty ? widget.subject.teacher : "By Nitin Sir",
        videoUrl: "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8",
        thumbnail: "https://images.unsplash.com/photo-1577896851231-70ef18881754?auto=format&fit=crop&w=600&q=80",
      );
    });
  }

  void _playLecture(StudyLecture lecture) {
    final user = context.read<AuthProvider>().userModel;
    final studyProvider = context.read<StudyCourseProvider>();

    studyProvider.updateProgress(
      lectureId: lecture.id,
      batchId: widget.batch.id,
      subjectId: widget.subject.id,
      chapterId: widget.chapter.id,
      lectureTitle: lecture.title,
      batchTitle: widget.batch.title,
      watchedSeconds: 15,
      totalSeconds: lecture.durationSeconds > 0 ? lecture.durationSeconds : 7200,
    );

    final linkModel = LinkModel(
      id: 'pw_${lecture.id}',
      title: lecture.title,
      originalUrl: lecture.videoUrl,
      extractedMp4Url: lecture.videoUrl,
      duration: lecture.duration,
      category: 'Educational',
      thumbnailUrl: widget.batch.thumbnail,
      userName: lecture.teacher.isNotEmpty ? lecture.teacher : widget.subject.teacher,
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
  }

  Future<void> _openPdf(StudyResource resource) async {
    final uri = Uri.tryParse(resource.pdfUrl);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Resource: ${resource.title}"),
          backgroundColor: PWThorColors.surfaceCard,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width >= 800;
    final lectures = _getDisplayLectures();

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: PWThorColors.background,
      drawer: isWideScreen
          ? null
          : Drawer(
              backgroundColor: PWThorColors.sidebarBackground,
              child: SafeArea(
                child: PWThorSidebar(
                  selectedTab: PWThorTab.batches,
                  onTabSelected: (tab) {
                    Navigator.pop(context);
                    Navigator.pop(context);
                  },
                ),
              ),
            ),
      body: Row(
        children: [
          // Sidebar on wide screen
          if (isWideScreen)
            PWThorSidebar(
              selectedTab: PWThorTab.batches,
              onTabSelected: (tab) {
                Navigator.pop(context);
              },
            ),

          // Main View
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PWThorTopBar(
                  showMenuButton: !isWideScreen,
                  onMenuToggle: () => _scaffoldKey.currentState?.openDrawer(),
                  onBack: () => Navigator.pop(context),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Chapter Title Header
                        Text(
                          widget.chapter.title,
                          style: const TextStyle(
                            color: PWThorColors.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        const SizedBox(height: 16),

                        // Pill Filter Tabs Container
                        _buildFilterTabs(),

                        const SizedBox(height: 24),

                        // Tab Content
                        if (_selectedTab == PWThorContentTab.lectures)
                          _buildLecturesGrid(lectures)
                        else
                          _buildResourcesSection(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF161B26),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PWThorColors.border),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildFilterPill(PWThorContentTab.lectures, "Lectures"),
            _buildFilterPill(PWThorContentTab.notes, "Notes"),
            _buildFilterPill(PWThorContentTab.dppQuiz, "DPP Quiz"),
            _buildFilterPill(PWThorContentTab.dppPdf, "DPP PDF"),
            _buildFilterPill(PWThorContentTab.dppVideo, "DPP Video"),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPill(PWThorContentTab tab, String label) {
    final isSelected = _selectedTab == tab;

    return GestureDetector(
      onTap: () => setState(() => _selectedTab = tab),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF4F46E5) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : PWThorColors.textSecondary,
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildLecturesGrid(List<StudyLecture> lectures) {
    if (_isLoading && lectures.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 60),
          child: CircularProgressIndicator(color: PWThorColors.greenLight),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount = 4;
        if (constraints.maxWidth < 600) {
          crossAxisCount = 1;
        } else if (constraints.maxWidth < 900) {
          crossAxisCount = 2;
        } else if (constraints.maxWidth < 1200) {
          crossAxisCount = 3;
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: crossAxisCount == 1 ? 1.05 : 0.88,
          ),
          itemCount: lectures.length,
          itemBuilder: (context, index) {
            final lecture = lectures[index];
            return _buildLectureCard(lecture);
          },
        );
      },
    );
  }

  Widget _buildLectureCard(StudyLecture lecture) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0F141F),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PWThorColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _playLecture(lecture),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top White/Light Thumbnail Area with Cutout & Play Button ───
              Expanded(
                flex: 6,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
                  ),
                  child: Stack(
                    children: [
                      // Left Title & Subtext
                      Positioned(
                        left: 0,
                        top: 0,
                        right: 80,
                        bottom: 0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.chapter.title,
                                  style: const TextStyle(
                                    color: Color(0xFF7C3AED),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "Lec ${lecture.lectureNumber < 10 ? '0${lecture.lectureNumber}' : lecture.lectureNumber} : Basic Concepts & Questions",
                                  style: const TextStyle(
                                    color: Color(0xFF1E293B),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                            Text(
                              lecture.teacher.isNotEmpty ? lecture.teacher : "By Nitin Sir",
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Teacher Halo & Avatar Graphic (Right)
                      Positioned(
                        right: 0,
                        top: 10,
                        bottom: 10,
                        child: Container(
                          width: 70,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFEDE9FE),
                            border: Border.all(color: const Color(0xFFC4B5FD), width: 2),
                          ),
                          child: const Center(
                            child: Icon(Icons.person, color: Color(0xFF6366F1), size: 40),
                          ),
                        ),
                      ),

                      // Top Right Status Checkmark badge
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: const BoxDecoration(
                            color: Color(0xFF1E293B),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Icon(Icons.check, color: Colors.white, size: 13),
                          ),
                        ),
                      ),

                      // Floating Purple Play Button
                      Positioned(
                        bottom: 0,
                        right: 14,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            color: Color(0xFF6366F1),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x666366F1),
                                blurRadius: 8,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Bottom Dark Meta Details Area ──────────────────────────────
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Date & Duration Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            lecture.date.isNotEmpty ? lecture.date : "21 Mar 2026",
                            style: const TextStyle(
                              color: PWThorColors.textMuted,
                              fontSize: 10,
                            ),
                          ),
                          Row(
                            children: [
                              const Icon(Icons.access_time_rounded,
                                  color: PWThorColors.textMuted, size: 11),
                              const SizedBox(width: 3),
                              Text(
                                lecture.duration.isNotEmpty ? lecture.duration : "02:04:20",
                                style: const TextStyle(
                                  color: PWThorColors.textMuted,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      // Full Lecture Title
                      Text(
                        lecture.title,
                        style: const TextStyle(
                          color: PWThorColors.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResourcesSection() {
    final filtered = _resources.where((r) {
      if (_selectedTab == PWThorContentTab.notes) return r.type.toLowerCase().contains('note');
      if (_selectedTab == PWThorContentTab.dppPdf) return r.type.toLowerCase().contains('dpp');
      if (_selectedTab == PWThorContentTab.dppQuiz) return r.type.toLowerCase().contains('quiz') || r.type.toLowerCase().contains('test');
      return true;
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Column(
            children: [
              const Icon(Icons.folder_open_rounded, color: PWThorColors.textMuted, size: 48),
              const SizedBox(height: 12),
              Text(
                "No ${_selectedTab.name.toUpperCase()} materials found in this chapter yet.",
                style: const TextStyle(color: PWThorColors.textSecondary, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final resource = filtered[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF0F141F),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PWThorColors.border),
          ),
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFEF4444), size: 22),
            ),
            title: Text(
              resource.title,
              style: const TextStyle(color: PWThorColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              "${resource.type} • ${resource.size.isNotEmpty ? resource.size : 'PDF Document'}",
              style: const TextStyle(color: PWThorColors.textMuted, fontSize: 11),
            ),
            trailing: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              onPressed: () => _openPdf(resource),
              icon: const Icon(Icons.download_rounded, size: 14, color: Colors.white),
              label: const Text("Open", style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        );
      },
    );
  }
}

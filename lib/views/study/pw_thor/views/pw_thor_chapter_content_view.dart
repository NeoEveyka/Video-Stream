import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../models/link_model.dart';
import '../../../../models/study_models.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/study_course_provider.dart';
import '../../../../services/study_key_service.dart';
import '../../../player/video_player_screen.dart';
import '../pw_thor_sidebar.dart';
import '../pw_thor_theme.dart';
import '../pw_thor_top_bar.dart';
import 'pw_thor_key_screen.dart';

enum PWThorContentTab {
  lectures,
  notes,
  dppQuiz,
  dppPdf,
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

    final fallbackThumb = widget.batch.thumbnail.isNotEmpty
        ? widget.batch.thumbnail
        : "https://images.unsplash.com/photo-1532094349884-543bc11b234d?auto=format&fit=crop&w=800&q=80";

    return List.generate(8, (index) {
      final int num = index + 1;
      final String numStr = num < 10 ? '0$num' : '$num';

      return StudyLecture(
        id: 'lec_$num',
        lectureNumber: num,
        title: "${widget.chapter.title} : Lecture $numStr (Concepts & Questions)",
        duration: "01:${30 + (index * 7) % 30}:${20 + (index * 4) % 40}",
        durationSeconds: 5400 + index * 120,
        date: "2026-04-${10 + num}",
        teacher: widget.subject.teacher.isNotEmpty ? widget.subject.teacher : "Sunil Keswani Sir",
        videoUrl: "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8",
        thumbnail: fallbackThumb,
      );
    });
  }

  Future<void> _playLecture(StudyLecture lecture) async {
    final keyInfo = await StudyKeyService.instance.getActiveKeyInfo();
    if (!keyInfo.isValid && mounted) {
      // Key expired prompt
      showModalBottomSheet(
        context: context,
        backgroundColor: PWThorColors.surfaceCard,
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
                  Icon(Icons.key_off_rounded, color: Color(0xFFEF4444), size: 24),
                  SizedBox(width: 10),
                  Text(
                    "24h Study Pass Expired",
                    style: TextStyle(
                      color: PWThorColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                "Aapka 24-Hour Study Pass expire ho gaya hai. Ek baar key generate karne par sabhi users bina rukavat agle 24 ghante tak stream kar payenge.",
                style: TextStyle(
                  color: PWThorColors.textSecondary,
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
                    "Generate / Activate 24h Key Now",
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

    if (!mounted) return;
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
      totalSeconds: lecture.durationSeconds > 0 ? lecture.durationSeconds : 5400,
    );

    String effectivePlayUrl = lecture.videoUrl;
    if (effectivePlayUrl.contains('pwthor.live/watch') && effectivePlayUrl.contains('VideoUrl=')) {
      try {
        final parsed = Uri.parse(effectivePlayUrl);
        final vParam = parsed.queryParameters['VideoUrl'] ?? parsed.queryParameters['videoUrl'];
        if (vParam != null && vParam.isNotEmpty && (vParam.startsWith('http') || vParam.contains('.m3u8') || vParam.contains('.mp4'))) {
          effectivePlayUrl = vParam;
        }
      } catch (_) {}
    }

    final linkModel = LinkModel(
      id: 'pw_${lecture.id}',
      title: lecture.title,
      originalUrl: effectivePlayUrl,
      extractedMp4Url: effectivePlayUrl,
      duration: lecture.duration,
      category: 'Educational',
      thumbnailUrl: lecture.thumbnail.isNotEmpty ? lecture.thumbnail : widget.batch.thumbnail,
      userName: lecture.teacher.isNotEmpty ? lecture.teacher : widget.subject.teacher,
      userId: user.uid.isNotEmpty ? user.uid : 'student',
      createdAt: DateTime.now(),
      isPublic: false,
    );

    Navigator.push(
      context,
      VideoPlayerScreen.route(
        link: linkModel,
        isTempPlayback: true,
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
          if (isWideScreen)
            PWThorSidebar(
              selectedTab: PWThorTab.batches,
              onTabSelected: (tab) {
                Navigator.pop(context);
              },
            ),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PWThorTopBar(
                  title: widget.subject.name.isNotEmpty ? widget.subject.name : "Chapter Lectures",
                  showMenuButton: !isWideScreen,
                  onMenuToggle: () => _scaffoldKey.currentState?.openDrawer(),
                  onBack: () => Navigator.pop(context),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: PWThorColors.greenLight,
                    backgroundColor: PWThorColors.surfaceCard,
                    onRefresh: _loadLiveContents,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                      children: [
                        // ── Chapter Hero Banner ──────────────────────────────
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: PWThorColors.surfaceCard,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: PWThorColors.border),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.4)),
                                    ),
                                    child: Text(
                                      widget.subject.name.isNotEmpty ? widget.subject.name : "Subject",
                                      style: const TextStyle(
                                        color: Color(0xFF818CF8),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                                    ),
                                    child: Text(
                                      "${lectures.length} Lectures",
                                      style: const TextStyle(
                                        color: Color(0xFF34D399),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                widget.chapter.title,
                                style: const TextStyle(
                                  color: PWThorColors.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(Icons.school_rounded, color: PWThorColors.textSecondary, size: 14),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      widget.batch.title,
                                      style: const TextStyle(
                                        color: PWThorColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        // ── Pill Filter Tabs ─────────────────────────────────
                        _buildFilterTabs(),

                        const SizedBox(height: 20),

                        // ── Tab Content ──────────────────────────────────────
                        if (_selectedTab == PWThorContentTab.lectures)
                          _buildLecturesList(lectures)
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
        color: const Color(0xFF0F141F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PWThorColors.border),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildFilterPill(PWThorContentTab.lectures, "Lectures", Icons.play_circle_filled_rounded),
            _buildFilterPill(PWThorContentTab.notes, "Class Notes", Icons.menu_book_rounded),
            _buildFilterPill(PWThorContentTab.dppQuiz, "DPP Quiz", Icons.quiz_rounded),
            _buildFilterPill(PWThorContentTab.dppPdf, "DPP PDF", Icons.picture_as_pdf_rounded),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPill(PWThorContentTab tab, String label, IconData icon) {
    final isSelected = _selectedTab == tab;

    return GestureDetector(
      onTap: () => setState(() => _selectedTab = tab),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF6366F1) : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? Colors.white : PWThorColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : PWThorColors.textSecondary,
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLecturesList(List<StudyLecture> lectures) {
    if (_isLoading && lectures.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 60),
          child: CircularProgressIndicator(color: PWThorColors.greenLight),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: lectures.length,
      separatorBuilder: (context, index) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final lecture = lectures[index];
        return _buildLectureCard(lecture);
      },
    );
  }

  Widget _buildLectureCard(StudyLecture lecture) {
    final studyProvider = context.watch<StudyCourseProvider>();
    final isCompleted = studyProvider.isLectureCompleted(lecture.id);

    final effectiveThumbnail = lecture.thumbnail.isNotEmpty
        ? lecture.thumbnail
        : (widget.batch.thumbnail.isNotEmpty
            ? widget.batch.thumbnail
            : "https://images.unsplash.com/photo-1532094349884-543bc11b234d?auto=format&fit=crop&w=800&q=80");

    final teacherName = lecture.teacher.isNotEmpty
        ? lecture.teacher
        : (widget.subject.teacher.isNotEmpty ? widget.subject.teacher : "PW Star Faculty");

    return Container(
      decoration: BoxDecoration(
        color: PWThorColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PWThorColors.border, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _playLecture(lecture),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── 1. Video Thumbnail with Play Overlay & Badges ──────────────
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Real Thumbnail Image
                    Image.network(
                      effectiveThumbnail,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF1E1B4B), Color(0xFF0F172A)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: const Center(
                          child: Icon(Icons.play_circle_outline_rounded, color: Colors.white38, size: 48),
                        ),
                      ),
                    ),

                    // Gradient Overlay
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.black.withValues(alpha: 0.15),
                            Colors.black.withValues(alpha: 0.75),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),

                    // Top Left: Lecture Tag
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6366F1),
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: Text(
                          "Lec ${lecture.lectureNumber < 10 ? '0${lecture.lectureNumber}' : lecture.lectureNumber}",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),

                    // Top Right: Completed Status Badge
                    if (isCompleted)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF065F46),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF10B981)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 12),
                              SizedBox(width: 4),
                              Text(
                                "Watched",
                                style: TextStyle(
                                  color: Color(0xFF34D399),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // Center: Glowing Play Button
                    Center(
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF6366F1).withValues(alpha: 0.9),
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.6),
                              blurRadius: 16,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
                        ),
                      ),
                    ),

                    // Bottom Right: Duration Badge
                    Positioned(
                      bottom: 8,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Colors.white24, width: 0.8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.access_time_rounded, color: Colors.white70, size: 12),
                            const SizedBox(width: 4),
                            Text(
                              lecture.duration.isNotEmpty ? lecture.duration : "01:30:00",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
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

              // ── 2. Lecture Details & Launch Row ────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lecture.title,
                      style: const TextStyle(
                        color: PWThorColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),

                    // Meta: Faculty & Date Row
                    Row(
                      children: [
                        const Icon(Icons.person_outline_rounded, color: PWThorColors.textSecondary, size: 14),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            teacherName,
                            style: const TextStyle(
                              color: PWThorColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (lecture.date.isNotEmpty) ...[
                          const Icon(Icons.calendar_today_outlined, color: PWThorColors.textMuted, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            lecture.date,
                            style: const TextStyle(
                              color: PWThorColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Watch Lecture Action Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 2,
                        ),
                        onPressed: () => _playLecture(lecture),
                        icon: const Icon(Icons.play_circle_fill_rounded, size: 18, color: Colors.white),
                        label: const Text(
                          "Watch Lecture Now",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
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

  Widget _buildResourcesSection() {
    final filtered = _resources.where((r) {
      if (_selectedTab == PWThorContentTab.notes) return r.type.toLowerCase().contains('note');
      if (_selectedTab == PWThorContentTab.dppPdf) return r.type.toLowerCase().contains('dpp');
      if (_selectedTab == PWThorContentTab.dppQuiz) {
        return r.type.toLowerCase().contains('quiz') || r.type.toLowerCase().contains('test');
      }
      return true;
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: PWThorColors.surfaceCard,
                  shape: BoxShape.circle,
                  border: Border.all(color: PWThorColors.border),
                ),
                child: const Icon(Icons.folder_open_rounded, color: PWThorColors.textMuted, size: 40),
              ),
              const SizedBox(height: 14),
              Text(
                "No ${_selectedTab.name.toUpperCase()} materials found in this chapter yet.",
                style: const TextStyle(color: PWThorColors.textSecondary, fontSize: 13.5),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final resource = filtered[index];
        return Container(
          decoration: BoxDecoration(
            color: PWThorColors.surfaceCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PWThorColors.border),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFEF4444), size: 22),
            ),
            title: Text(
              resource.title,
              style: const TextStyle(color: PWThorColors.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              "${resource.type} • ${resource.size.isNotEmpty ? resource.size : 'PDF Document'}",
              style: const TextStyle(color: PWThorColors.textMuted, fontSize: 11.5),
            ),
            trailing: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => _openPdf(resource),
              icon: const Icon(Icons.download_rounded, size: 14, color: Colors.white),
              label: const Text("Open", style: TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ),
        );
      },
    );
  }
}

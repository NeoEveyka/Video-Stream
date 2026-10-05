import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../models/study_models.dart';
import '../../../../providers/study_course_provider.dart';
import '../pw_thor_sidebar.dart';
import '../pw_thor_theme.dart';
import '../pw_thor_top_bar.dart';
import 'pw_thor_chapter_content_view.dart';

class PWThorSubjectChaptersView extends StatefulWidget {
  final StudyBatch batch;
  final StudySubject subject;

  const PWThorSubjectChaptersView({
    super.key,
    required this.batch,
    required this.subject,
  });

  @override
  State<PWThorSubjectChaptersView> createState() => _PWThorSubjectChaptersViewState();
}

class _PWThorSubjectChaptersViewState extends State<PWThorSubjectChaptersView> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  
  late List<StudyChapter> _chapters;
  bool _isLoading = false;
  bool _isGridView = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _chapters = List.from(widget.subject.chapters);
    if (_chapters.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadLiveChapters();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadLiveChapters() async {
    setState(() => _isLoading = true);
    final provider = context.read<StudyCourseProvider>();
    final subjectSlug = widget.subject.subjectUrl.isNotEmpty
        ? widget.subject.subjectUrl
        : widget.subject.id;

    final loaded = await provider.loadSubjectChapters(
      batchId: widget.batch.id,
      subjectSlug: subjectSlug,
    );

    if (mounted) {
      setState(() {
        if (loaded.isNotEmpty) {
          _chapters = loaded;
        }
        _isLoading = false;
      });
    }
  }

  List<StudyChapter> _getDisplayChapters() {
    List<StudyChapter> baseChapters;
    if (_chapters.isNotEmpty) {
      final hasAllContents = _chapters.any((c) => c.title.toLowerCase().contains('all content'));
      if (!hasAllContents) {
        final totalVideos = _chapters.fold<int>(0, (sum, c) => sum + (c.totalLectures > 0 ? c.totalLectures : 0));
        baseChapters = [
          StudyChapter(
            id: 'all_contents',
            chapterNumber: 0,
            title: 'All Contents',
            chapterUrl: _chapters.first.chapterUrl,
            totalLectures: totalVideos > 0 ? totalVideos : 161,
          ),
          ..._chapters,
        ];
      } else {
        baseChapters = _chapters;
      }
    } else {
      baseChapters = [
        const StudyChapter(id: 'all_contents', chapterNumber: 0, title: 'All Contents', totalLectures: 161),
        const StudyChapter(id: 'intro', chapterNumber: 1, title: 'Introduction to Cost & Management Accounting (NEW)', totalLectures: 2),
        const StudyChapter(id: 'ch_1', chapterNumber: 2, title: 'Material Cost', totalLectures: 5),
        const StudyChapter(id: 'ch_2', chapterNumber: 3, title: 'Employee Cost & Direct Expenses', totalLectures: 3),
        const StudyChapter(id: 'ch_3', chapterNumber: 4, title: 'Overheads & Absorptions', totalLectures: 5),
        const StudyChapter(id: 'ch_4', chapterNumber: 5, title: 'Activity Based Costing', totalLectures: 3),
        const StudyChapter(id: 'ch_5', chapterNumber: 6, title: 'Cost Sheet (NEW)', totalLectures: 5),
        const StudyChapter(id: 'ch_6', chapterNumber: 7, title: 'Cost Accounting System', totalLectures: 5),
        const StudyChapter(id: 'ch_7', chapterNumber: 8, title: 'Job & Batch Costing', totalLectures: 4),
      ];
    }

    if (_searchQuery.trim().isEmpty) {
      return baseChapters;
    }

    return baseChapters.where((c) {
      final q = _searchQuery.toLowerCase();
      final titleMatch = c.title.toLowerCase().contains(q);
      final numMatch = "ch ${c.chapterNumber}".toLowerCase().contains(q) || "${c.chapterNumber}".contains(q);
      return titleMatch || numMatch;
    }).toList();
  }

  // Modern chapter color palette palette for rich visual hierarchy
  Color _getChapterAccent(int index, bool isAllContents) {
    if (isAllContents) return const Color(0xFF10B981); // Emerald
    final palette = [
      const Color(0xFF6366F1), // Indigo
      const Color(0xFF38BDF8), // Sky Blue
      const Color(0xFFA855F7), // Purple
      const Color(0xFFEC4899), // Pink
      const Color(0xFFF59E0B), // Amber
      const Color(0xFF06B6D4), // Cyan
      const Color(0xFF8B5CF6), // Violet
    ];
    return palette[index % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width >= 800;
    final displayChapters = _getDisplayChapters();
    final allDisplayChaptersCount = _chapters.isNotEmpty ? _chapters.length : 20;

    final totalLecturesSum = _chapters.fold<int>(
      0,
      (sum, c) => sum + (c.totalLectures > 0 ? c.totalLectures : 0),
    );
    final displayLecturesCount = totalLecturesSum > 0 ? totalLecturesSum : 161;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFF090D16),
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
                  title: widget.subject.name.isNotEmpty ? widget.subject.name : "Chapters",
                  showMenuButton: !isWideScreen,
                  onMenuToggle: () => _scaffoldKey.currentState?.openDrawer(),
                  onBack: () => Navigator.pop(context),
                ),

                Expanded(
                  child: RefreshIndicator(
                    color: const Color(0xFF6366F1),
                    backgroundColor: const Color(0xFF131B2A),
                    onRefresh: _loadLiveChapters,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        // ── Hero Banner Section ──────────────────────────────
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                            child: _buildHeroBanner(
                              displayChaptersCount: allDisplayChaptersCount,
                              totalLectures: displayLecturesCount,
                            ),
                          ),
                        ),

                        // ── Search & Filter Controls ─────────────────────────
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                            child: _buildSearchAndToggleRow(),
                          ),
                        ),

                        // ── Content Grid or List View ────────────────────────
                        if (displayChapters.isEmpty)
                          SliverToBoxAdapter(
                            child: _buildEmptyState(),
                          )
                        else if (_isGridView)
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 32),
                            sliver: SliverLayoutBuilder(
                              builder: (context, constraints) {
                                int crossAxisCount = 2;
                                double childAspectRatio = 0.94;

                                if (constraints.crossAxisExtent >= 950) {
                                  crossAxisCount = 4;
                                  childAspectRatio = 1.05;
                                } else if (constraints.crossAxisExtent >= 600) {
                                  crossAxisCount = 3;
                                  childAspectRatio = 0.98;
                                }

                                return SliverGrid(
                                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: crossAxisCount,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    childAspectRatio: childAspectRatio,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final chapter = displayChapters[index];
                                      final isAllContents = chapter.id == 'all_contents' || index == 0;
                                      return _buildModernGridCard(
                                        context,
                                        chapter,
                                        isAllContents,
                                        index,
                                      );
                                    },
                                    childCount: displayChapters.length,
                                  ),
                                );
                              },
                            ),
                          )
                        else
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 32),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final chapter = displayChapters[index];
                                  final isAllContents = chapter.id == 'all_contents' || index == 0;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: _buildModernListCard(
                                      context,
                                      chapter,
                                      isAllContents,
                                      index,
                                    ),
                                  );
                                },
                                childCount: displayChapters.length,
                              ),
                            ),
                          ),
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

  // ── Hero Banner with Gradient Glow & Stats ────────────────────────────────
  Widget _buildHeroBanner({
    required int displayChaptersCount,
    required int totalLectures,
  }) {
    final subjectTitle = widget.subject.name.isNotEmpty
        ? widget.subject.name
        : "Cost and Management Accounting";

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF161F36),
            Color(0xFF101626),
            Color(0xFF0E1320),
          ],
        ),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            // Ambient Decorative Circle
            Positioned(
              right: -30,
              top: -30,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF6366F1).withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Subject Icon Badge
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF6366F1), Color(0xFF4F46E5)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.4),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.auto_stories_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      // Title & Subtitle
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              subjectTitle,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                                height: 1.25,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.batch.title.isNotEmpty
                                  ? widget.batch.title
                                  : "Complete Course Syllabus",
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      if (_isLoading)
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E293B),
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF38BDF8),
                            ),
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ── Stats Row ──────────────────────────────────────────────
                  Row(
                    children: [
                      _buildStatPill(
                        icon: Icons.layers_rounded,
                        label: "$displayChaptersCount Units & Ch.",
                        color: const Color(0xFF10B981),
                        bgColor: const Color(0xFF064E3B).withValues(alpha: 0.4),
                      ),
                      const SizedBox(width: 8),
                      _buildStatPill(
                        icon: Icons.play_lesson_rounded,
                        label: "$totalLectures+ Lectures",
                        color: const Color(0xFF38BDF8),
                        bgColor: const Color(0xFF0C4A6E).withValues(alpha: 0.4),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatPill({
    required IconData icon,
    required String label,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ── Search & View Mode Switcher Row ────────────────────────────────────────
  Widget _buildSearchAndToggleRow() {
    return Row(
      children: [
        // Search Input Field
        Expanded(
          child: Container(
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF131926),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _searchQuery.isNotEmpty
                    ? const Color(0xFF6366F1).withValues(alpha: 0.6)
                    : const Color(0xFF232D3F),
              ),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (val) {
                setState(() {
                  _searchQuery = val;
                });
              },
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: "Search chapters...",
                hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: Color(0xFF818CF8),
                  size: 19,
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 17),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                          });
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: InputBorder.none,
              ),
            ),
          ),
        ),

        const SizedBox(width: 10),

        // Grid / List Toggle Button
        Container(
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFF131926),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF232D3F)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildViewModeIcon(
                icon: Icons.grid_view_rounded,
                isSelected: _isGridView,
                onTap: () => setState(() => _isGridView = true),
              ),
              _buildViewModeIcon(
                icon: Icons.view_agenda_rounded,
                isSelected: !_isGridView,
                onTap: () => setState(() => _isGridView = false),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildViewModeIcon({
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF6366F1) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          icon,
          size: 17,
          color: isSelected ? Colors.white : const Color(0xFF64748B),
        ),
      ),
    );
  }

  // ── Modern Grid Chapter Card ──────────────────────────────────────────────
  Widget _buildModernGridCard(
    BuildContext context,
    StudyChapter chapter,
    bool isAllContents,
    int index,
  ) {
    final int videoCount = isAllContents
        ? 161
        : (chapter.totalLectures > 0 ? chapter.totalLectures : 5);
    final int notesCount = isAllContents ? 127 : (videoCount > 0 ? videoCount : 3);

    final String chapterTag = isAllContents
        ? "✨ ALL"
        : (chapter.chapterNumber > 0
            ? "CH ${chapter.chapterNumber < 10 ? '0${chapter.chapterNumber}' : chapter.chapterNumber}"
            : "CH ${index < 10 ? '0$index' : index}");

    final Color accentColor = _getChapterAccent(index, isAllContents);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            isAllContents ? const Color(0xFF132A22) : const Color(0xFF141C2B),
            const Color(0xFF0F1522),
          ],
        ),
        border: Border.all(
          color: accentColor.withValues(alpha: isAllContents ? 0.45 : 0.28),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: isAllContents ? 0.12 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          splashColor: accentColor.withValues(alpha: 0.15),
          highlightColor: accentColor.withValues(alpha: 0.08),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PWThorChapterContentView(
                  batch: widget.batch,
                  subject: widget.subject,
                  chapter: chapter,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Top Row: Glowing Badge + Arrow Action ────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            accentColor.withValues(alpha: 0.25),
                            accentColor.withValues(alpha: 0.12),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: accentColor.withValues(alpha: 0.5),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        chapterTag,
                        style: TextStyle(
                          color: isAllContents ? const Color(0xFF34D399) : accentColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accentColor.withValues(alpha: 0.15),
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 13,
                        color: isAllContents ? const Color(0xFF34D399) : accentColor,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // ── Chapter Title ────────────────────────────────────────────
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      chapter.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                        height: 1.3,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // ── Bottom: High-Contrast Info Chips ────────────────────────
                Row(
                  children: [
                    // Video chip
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E2638),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFF818CF8).withValues(alpha: 0.2),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.play_circle_fill_rounded,
                              color: Color(0xFF818CF8),
                              size: 12,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "$videoCount Lec",
                              style: const TextStyle(
                                color: Color(0xFFC7D2FE),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(width: 6),

                    // Notes chip
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E2638),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white10,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.description_rounded,
                              color: Color(0xFF94A3B8),
                              size: 11,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              "$notesCount Notes",
                              style: const TextStyle(
                                color: Color(0xFFCBD5E1),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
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

  // ── Modern Detailed List Chapter Card ─────────────────────────────────────
  Widget _buildModernListCard(
    BuildContext context,
    StudyChapter chapter,
    bool isAllContents,
    int index,
  ) {
    final int videoCount = isAllContents
        ? 161
        : (chapter.totalLectures > 0 ? chapter.totalLectures : 5);
    final int notesCount = isAllContents ? 127 : (videoCount > 0 ? videoCount : 3);

    final String chapterTag = isAllContents
        ? "ALL"
        : (chapter.chapterNumber > 0
            ? "${chapter.chapterNumber < 10 ? '0${chapter.chapterNumber}' : chapter.chapterNumber}"
            : "${index < 10 ? '0$index' : index}");

    final Color accentColor = _getChapterAccent(index, isAllContents);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            isAllContents ? const Color(0xFF132A22) : const Color(0xFF141C2B),
            const Color(0xFF0F1522),
          ],
        ),
        border: Border.all(
          color: accentColor.withValues(alpha: isAllContents ? 0.45 : 0.28),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          splashColor: accentColor.withValues(alpha: 0.15),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PWThorChapterContentView(
                  batch: widget.batch,
                  subject: widget.subject,
                  chapter: chapter,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // Chapter Number Circle / Box
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        accentColor.withValues(alpha: 0.3),
                        accentColor.withValues(alpha: 0.1),
                      ],
                    ),
                    border: Border.all(color: accentColor.withValues(alpha: 0.5)),
                  ),
                  child: Center(
                    child: Text(
                      chapterTag,
                      style: TextStyle(
                        color: isAllContents ? const Color(0xFF34D399) : accentColor,
                        fontSize: isAllContents ? 11 : 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 14),

                // Chapter Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        chapter.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.1,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.play_circle_fill_rounded,
                            size: 13,
                            color: const Color(0xFF818CF8),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "$videoCount Lectures",
                            style: const TextStyle(
                              color: Color(0xFFC7D2FE),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            width: 3,
                            height: 3,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white38,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Icon(
                            Icons.description_rounded,
                            size: 12,
                            color: Color(0xFF94A3B8),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "$notesCount Notes",
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 10),

                // Arrow Circle
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E2638),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white70,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Empty Search Results State ─────────────────────────────────────────────
  Widget _buildEmptyState() {
    return Container(
      margin: const EdgeInsets.all(20),
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFF131926),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF232D3F)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1E2638),
            ),
            child: const Icon(
              Icons.search_off_rounded,
              size: 36,
              color: Color(0xFF818CF8),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            "No Chapters Found",
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "No chapters match '$_searchQuery'. Try checking for typos or searching a different term.",
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              _searchController.clear();
              setState(() {
                _searchQuery = '';
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: const Text(
              "Clear Search",
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

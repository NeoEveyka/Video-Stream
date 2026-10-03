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
  late List<StudyChapter> _chapters;
  bool _isLoading = false;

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
    if (_chapters.isNotEmpty) {
      // If "All Contents" isn't already the first item, prepend All Contents summary
      final hasAllContents = _chapters.any((c) => c.title.toLowerCase().contains('all content'));
      if (!hasAllContents) {
        final totalVideos = _chapters.fold<int>(0, (sum, c) => sum + (c.totalLectures > 0 ? c.totalLectures : 0));
        return [
          StudyChapter(
            id: 'all_contents',
            chapterNumber: 0,
            title: 'All Contents',
            chapterUrl: _chapters.first.chapterUrl,
            totalLectures: totalVideos > 0 ? totalVideos : 161,
          ),
          ..._chapters,
        ];
      }
      return _chapters;
    }

    // Fallback template when offline or loading
    return [
      StudyChapter(id: 'all_contents', chapterNumber: 0, title: 'All Contents', totalLectures: 161),
      StudyChapter(id: 'intro', chapterNumber: 1, title: 'Introduction to Course', totalLectures: 1),
      StudyChapter(id: 'as_13', chapterNumber: 2, title: 'AS 13 Accounting for Investments', totalLectures: 9),
      StudyChapter(id: 'financial_stmt', chapterNumber: 3, title: 'Financial Statements of Companies', totalLectures: 9),
      StudyChapter(id: 'cash_flow', chapterNumber: 4, title: 'Cash Flow Statement (AS 3)', totalLectures: 8),
      StudyChapter(id: 'buyback', chapterNumber: 5, title: 'BuyBack of Securities', totalLectures: 4),
      StudyChapter(id: 'internal_reconstruction', chapterNumber: 6, title: 'Internal Reconstruction', totalLectures: 7),
      StudyChapter(id: 'amalgamation', chapterNumber: 7, title: 'Amalgamation including AS 14', totalLectures: 12),
      StudyChapter(id: 'branch_accounting', chapterNumber: 8, title: 'Branch Accounting', totalLectures: 11),
      StudyChapter(id: 'as_21', chapterNumber: 9, title: 'AS 21 Consolidated Financial Statements', totalLectures: 9),
      StudyChapter(id: 'framework', chapterNumber: 10, title: 'Framework for Preparation & Presentation of Financial Statements', totalLectures: 6),
      StudyChapter(id: 'accounting_standards', chapterNumber: 11, title: 'Accounting Standards', totalLectures: 14),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width >= 800;
    final displayChapters = _getDisplayChapters();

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
                  showMenuButton: !isWideScreen,
                  onMenuToggle: () => _scaffoldKey.currentState?.openDrawer(),
                  onBack: () => Navigator.pop(context),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: PWThorColors.greenLight,
                    backgroundColor: PWThorColors.surfaceCard,
                    onRefresh: _loadLiveChapters,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                widget.subject.name.isNotEmpty
                                    ? widget.subject.name
                                    : "Advanced Accounting",
                                style: const TextStyle(
                                  color: PWThorColors.textPrimary,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (_isLoading)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: PWThorColors.greenLight,
                                  ),
                                ),
                            ],
                          ),

                          const SizedBox(height: 20),

                          LayoutBuilder(
                            builder: (context, constraints) {
                              final int crossAxisCount = constraints.maxWidth < 650 ? 1 : 2;

                              return GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                  childAspectRatio: crossAxisCount == 1 ? 4.2 : 3.8,
                                ),
                                itemCount: displayChapters.length,
                                itemBuilder: (context, index) {
                                  final chapter = displayChapters[index];
                                  return _buildChapterCard(context, chapter, index == 0);
                                },
                              );
                            },
                          ),
                        ],
                      ),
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

  Widget _buildChapterCard(BuildContext context, StudyChapter chapter, bool isAllContents) {
    final int videoCount = isAllContents
        ? 161
        : (chapter.totalLectures > 0 ? chapter.totalLectures : 9);
    final int exercisesCount = isAllContents ? 10 : (videoCount > 0 ? 1 : 0);
    final int notesCount = isAllContents ? 127 : videoCount;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0F141F),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PWThorColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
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
          child: Row(
            children: [
              Container(
                width: 4,
                color: const Color(0xFF3B82F6),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        chapter.title,
                        style: const TextStyle(
                          color: PWThorColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "$videoCount Videos  |  $exercisesCount Exercises  |  $notesCount Notes",
                        style: const TextStyle(
                          color: PWThorColors.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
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
}

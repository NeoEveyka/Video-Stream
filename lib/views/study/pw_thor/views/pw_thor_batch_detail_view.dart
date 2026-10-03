import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../models/study_models.dart';
import '../../../../providers/study_course_provider.dart';
import 'pw_thor_subject_chapters_view.dart';
import '../pw_thor_theme.dart';
import '../pw_thor_top_bar.dart';

class PWThorBatchDetailView extends StatefulWidget {
  final StudyBatch batch;

  const PWThorBatchDetailView({
    super.key,
    required this.batch,
  });

  @override
  State<PWThorBatchDetailView> createState() => _PWThorBatchDetailViewState();
}

class _PWThorBatchDetailViewState extends State<PWThorBatchDetailView> {
  int _selectedTabIndex = 1; // 0: Description, 1: All Classes, 2: Tests, 3: Infinity Learning
  late StudyBatch _currentBatch;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _currentBatch = widget.batch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadBatchLive();
    });
  }

  Future<void> _loadBatchLive() async {
    setState(() => _isLoading = true);
    final provider = context.read<StudyCourseProvider>();
    final detailed = await provider.loadBatchDetail(widget.batch.id);
    if (mounted) {
      setState(() {
        if (detailed != null) {
          _currentBatch = detailed;
        }
        _isLoading = false;
      });
    }
  }

  void _shareBatch() {
    Share.share(
      "Check out ${_currentBatch.title} on PW THOR Study Hub!\n${_currentBatch.batchUrl}",
      subject: _currentBatch.title,
    );
  }

  void _showAnnouncements() {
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
                Icon(Icons.campaign_rounded, color: PWThorColors.greenLight, size: 24),
                SizedBox(width: 10),
                Text(
                  "Batch Announcements",
                  style: TextStyle(
                    color: PWThorColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF0F141F),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PWThorColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Welcome to ${_currentBatch.title}",
                    style: const TextStyle(
                      color: PWThorColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    "All live chapters, syllabus lectures and DPP materials are extracted and updated on schedule.",
                    style: TextStyle(
                      color: PWThorColors.textSecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  IconData _getSubjectIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('notice')) return Icons.campaign_rounded;
    if (lower.contains('account') || lower.contains('math') || lower.contains('calc')) {
      return Icons.calculate_rounded;
    }
    if (lower.contains('law') || lower.contains('corporate') || lower.contains('legal')) {
      return Icons.gavel_rounded;
    }
    if (lower.contains('tax') || lower.contains('gst') || lower.contains('economy')) {
      return Icons.request_quote_rounded;
    }
    if (lower.contains('physic')) return Icons.bolt_rounded;
    if (lower.contains('chem')) return Icons.science_rounded;
    if (lower.contains('bio')) return Icons.biotech_rounded;
    return Icons.menu_book_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final subjects = _currentBatch.subjects;

    return Scaffold(
      backgroundColor: PWThorColors.background,
      appBar: const PWThorTopBar(),
      body: _isLoading && subjects.isEmpty
          ? const Center(
              child: CircularProgressIndicator(color: PWThorColors.greenLight),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Hero Banner (Purple/Violet Gradient) ─────────────────────
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF6366F1),
                          Color(0xFF7C3AED),
                          Color(0xFF4F46E5),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Text(
                      _currentBatch.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // ── Sub-Navigation Tabs Row & Right Actions ──────────────────
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isNarrow = constraints.maxWidth < 700;
                      if (isNarrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildTabsRow(),
                            const SizedBox(height: 12),
                            _buildActionsRow(),
                          ],
                        );
                      }
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildTabsRow(),
                          _buildActionsRow(),
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 24),

                  // ── TAB CONTENT ─────────────────────────────────────────────
                  if (_selectedTabIndex == 1) ...[
                    // TAB: All Classes
                    _buildAllClassesSection(subjects),
                  ] else if (_selectedTabIndex == 0) ...[
                    // TAB: Description
                    _buildDescriptionSection(),
                  ] else if (_selectedTabIndex == 2) ...[
                    // TAB: Tests
                    _buildTestsSection(),
                  ] else ...[
                    // TAB: Infinity Learning
                    _buildInfinityLearningSection(),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildTabsRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildTabItem(0, Icons.description_outlined, "Description"),
          const SizedBox(width: 16),
          _buildTabItem(1, Icons.card_giftcard_rounded, "All Classes"),
          const SizedBox(width: 16),
          _buildTabItem(2, Icons.fact_check_outlined, "Tests"),
          const SizedBox(width: 16),
          _buildTabItem(3, Icons.all_inclusive_rounded, "Infinity Learning"),
        ],
      ),
    );
  }

  Widget _buildTabItem(int index, IconData icon, String label) {
    final isSelected = _selectedTabIndex == index;

    return InkWell(
      onTap: () => setState(() => _selectedTabIndex = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          border: isSelected
              ? const Border(
                  bottom: BorderSide(color: Color(0xFF10B981), width: 2.5),
                )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? const Color(0xFF10B981) : PWThorColors.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : PWThorColors.textSecondary,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsRow() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            backgroundColor: PWThorColors.surfaceCard,
            side: const BorderSide(color: PWThorColors.border),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: _shareBatch,
          icon: const Icon(Icons.share_outlined, color: PWThorColors.textSecondary, size: 15),
          label: const Text(
            "Share Batch",
            style: TextStyle(color: PWThorColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            backgroundColor: PWThorColors.surfaceCard,
            side: const BorderSide(color: PWThorColors.border),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: _showAnnouncements,
          icon: const Icon(Icons.campaign_outlined, color: PWThorColors.textSecondary, size: 15),
          label: const Text(
            "Announcement",
            style: TextStyle(color: PWThorColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildAllClassesSection(List<StudySubject> subjects) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Today's Class Header ─────────────────────────────────────────────
        const Text(
          "Today's Class",
          style: TextStyle(
            color: PWThorColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 12),

        // ── Today's Class Schedule Box ───────────────────────────────────────
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFF0F141F),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PWThorColors.border),
          ),
          child: const Center(
            child: Text(
              "Classes not Scheduled yet",
              style: TextStyle(
                color: PWThorColors.textSecondary,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),

        const SizedBox(height: 28),

        // ── Subjects Header ──────────────────────────────────────────────────
        const Text(
          "Subjects",
          style: TextStyle(
            color: PWThorColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),

        const SizedBox(height: 16),

        // ── Subjects Grid ────────────────────────────────────────────────────
        if (subjects.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: PWThorColors.surfaceCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PWThorColors.border),
            ),
            child: const Center(
              child: Text(
                "No subjects found for this batch.",
                style: TextStyle(color: PWThorColors.textSecondary),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              int crossAxisCount = 5;
              if (constraints.maxWidth < 500) {
                crossAxisCount = 1;
              } else if (constraints.maxWidth < 750) {
                crossAxisCount = 2;
              } else if (constraints.maxWidth < 1100) {
                crossAxisCount = 3;
              }

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: crossAxisCount == 1 ? 3.5 : 2.2,
                ),
                itemCount: subjects.length,
                itemBuilder: (context, index) {
                  final subject = subjects[index];
                  final icon = _getSubjectIcon(subject.name);

                  return Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F141F),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: PWThorColors.border),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PWThorSubjectChaptersView(
                                batch: _currentBatch,
                                subject: subject,
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              // Subject Icon Box
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF161B26),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: PWThorColors.border),
                                ),
                                child: Icon(icon, color: Colors.white, size: 22),
                              ),
                              const SizedBox(width: 12),
                              // Subject Name & Chapter Count
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      subject.name,
                                      style: const TextStyle(
                                        color: PWThorColors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "${subject.chapters.isNotEmpty ? subject.chapters.length : 10} Chapters",
                                      style: const TextStyle(
                                        color: PWThorColors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
      ],
    );
  }

  Widget _buildDescriptionSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: PWThorColors.surfaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PWThorColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Course Overview",
            style: TextStyle(
              color: PWThorColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _currentBatch.description.isNotEmpty
                ? _currentBatch.description
                : "Full syllabus course extracted live from PWThor. Includes chapter-wise video lectures, high quality notes, DPPs, and comprehensive study materials.",
            style: const TextStyle(
              color: PWThorColors.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildMetaTag(Icons.language_rounded, _currentBatch.language),
              const SizedBox(width: 10),
              _buildMetaTag(Icons.school_rounded, _currentBatch.category),
              const SizedBox(width: 10),
              _buildMetaTag(Icons.star_rounded, "${_currentBatch.rating} Star"),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTestsSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F141F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PWThorColors.border),
      ),
      child: Column(
        children: const [
          Icon(Icons.fact_check_outlined, color: PWThorColors.textMuted, size: 48),
          SizedBox(height: 12),
          Text(
            "Test Series & DPP Mock Papers",
            style: TextStyle(color: PWThorColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 6),
          Text(
            "All chapter tests and DPP solution PDFs are located inside each chapter's resources.",
            style: TextStyle(color: PWThorColors.textMuted, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildInfinityLearningSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F141F),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PWThorColors.border),
      ),
      child: Column(
        children: const [
          Icon(Icons.all_inclusive_rounded, color: PWThorColors.greenLight, size: 48),
          SizedBox(height: 12),
          Text(
            "PWThor Infinity Learning",
            style: TextStyle(color: PWThorColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 6),
          Text(
            "Access unlimited 24/7 video streaming, offline caching, and instant revision lectures.",
            style: TextStyle(color: PWThorColors.textMuted, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildMetaTag(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0F141F),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PWThorColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: PWThorColors.greenLight),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(color: PWThorColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

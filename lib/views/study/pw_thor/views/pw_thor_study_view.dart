import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../models/study_models.dart';
import '../../../../providers/study_course_provider.dart';
import '../pw_thor_theme.dart';
import 'pw_thor_batch_detail_view.dart';

class PWThorStudyView extends StatefulWidget {
  final VoidCallback onNavigateToBatches;

  const PWThorStudyView({
    super.key,
    required this.onNavigateToBatches,
  });

  @override
  State<PWThorStudyView> createState() => _PWThorStudyViewState();
}

class _PWThorStudyViewState extends State<PWThorStudyView> {
  DateTime _selectedDate = DateTime.now();
  StudyBatch? _selectedBatch;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final studyProvider = context.read<StudyCourseProvider>();
      if (studyProvider.enrolledBatches.isNotEmpty) {
        setState(() {
          _selectedBatch = studyProvider.enrolledBatches.first;
        });
      } else if (studyProvider.batches.isNotEmpty) {
        setState(() {
          _selectedBatch = studyProvider.batches.first;
        });
      }
    });
  }

  Future<void> _pickScheduleDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: PWThorColors.greenLight,
              onPrimary: Colors.white,
              surface: PWThorColors.surfaceCard,
              onSurface: PWThorColors.textPrimary,
            ),
            dialogTheme: const DialogThemeData(backgroundColor: PWThorColors.surfaceCard),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _openTelegram() async {
    final uri = Uri.parse("https://t.me/pw_thor");
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final studyProvider = context.watch<StudyCourseProvider>();
    final availableBatches = studyProvider.enrolledBatches.isNotEmpty
        ? studyProvider.enrolledBatches
        : studyProvider.batches;

    final currentBatch = _selectedBatch ??
        (availableBatches.isNotEmpty ? availableBatches.first : null);

    final dateFormatted = DateFormat('dd MMM yyyy').format(_selectedDate);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Main Top Card ──────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: PWThorColors.surfaceCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PWThorColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Batch Selector & Date Picker
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isMobile = constraints.maxWidth < 600;
                    if (isMobile) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildBatchDropdown(availableBatches, currentBatch),
                          const SizedBox(height: 12),
                          _buildScheduleDatePicker(dateFormatted),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _buildBatchDropdown(availableBatches, currentBatch),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 2,
                          child: _buildScheduleDatePicker(dateFormatted),
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 24),

                // Weekly Schedule Header
                const Text(
                  "Weekly Schedule",
                  style: TextStyle(
                    color: PWThorColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 14),

                // Schedule Container (Dark Box: Classes not Scheduled yet)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F141F),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PWThorColors.border.withValues(alpha: 0.5)),
                  ),
                  child: Center(
                    child: Text(
                      currentBatch != null
                          ? "Classes not Scheduled yet"
                          : "Please enroll in a batch to view schedule",
                      style: const TextStyle(
                        color: PWThorColors.textSecondary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // View All Batches/Classes Dropdown Button
                Center(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      if (currentBatch != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PWThorBatchDetailView(batch: currentBatch),
                          ),
                        );
                      } else {
                        widget.onNavigateToBatches();
                      }
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Text(
                          "View All Batches/Classes",
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.keyboard_arrow_down_rounded, color: Colors.black, size: 18),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // ── Join Our Community Card ────────────────────────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: PWThorColors.surfaceCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PWThorColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Join Our Community 🚀",
                  style: TextStyle(
                    color: PWThorColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  "Join our Telegram channel @pw_thor to receive the latest updates 📢 and batch information 🎏",
                  style: TextStyle(
                    color: PWThorColors.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: _openTelegram,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Text(
                          "Join Telegram Channel",
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.chevron_right_rounded, color: Colors.black, size: 18),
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

  Widget _buildBatchDropdown(List<StudyBatch> batches, StudyBatch? current) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF0F141F),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PWThorColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: current?.id,
          isExpanded: true,
          dropdownColor: PWThorColors.surfaceCard,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: PWThorColors.textSecondary),
          hint: const Text(
            "Select Batch",
            style: TextStyle(color: PWThorColors.textMuted, fontSize: 13),
          ),
          items: batches.map((b) {
            return DropdownMenuItem<String>(
              value: b.id,
              child: Text(
                b.title,
                style: const TextStyle(
                  color: PWThorColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (id) {
            if (id != null) {
              final found = batches.firstWhere((b) => b.id == id);
              setState(() => _selectedBatch = found);
            }
          },
        ),
      ),
    );
  }

  Widget _buildScheduleDatePicker(String formattedDate) {
    return InkWell(
      onTap: _pickScheduleDate,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF0F141F),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: PWThorColors.border),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined, color: PWThorColors.textSecondary, size: 16),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "SCHEDULE DATE",
                  style: TextStyle(
                    color: PWThorColors.textMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  formattedDate,
                  style: const TextStyle(
                    color: PWThorColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const Spacer(),
            const Icon(Icons.keyboard_arrow_down_rounded, color: PWThorColors.textSecondary, size: 18),
          ],
        ),
      ),
    );
  }
}

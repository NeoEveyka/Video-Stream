import 'dart:async';
import 'package:flutter/material.dart';
import '../models/study_models.dart';
import '../services/study_course_service.dart';
import '../services/study_progress_service.dart';

class StudyCourseProvider extends ChangeNotifier {
  final StudyCourseService _service = StudyCourseService.instance;
  final StudyProgressService _progressService = StudyProgressService.instance;

  List<StudyBatch> _batches = [];
  List<StudyProgressRecord> _recentSessions = [];
  bool _isLoading = false;
  String _selectedCategory = 'All';
  String _searchQuery = '';
  StudyBatch? _selectedBatch;
  StudySubject? _selectedSubject;
  StudyChapter? _selectedChapter;

  List<StudyBatch> get batches => _batches;
  List<StudyProgressRecord> get recentSessions => _recentSessions;
  bool get isLoading => _isLoading;
  String get selectedCategory => _selectedCategory;
  String get searchQuery => _searchQuery;
  StudyBatch? get selectedBatch => _selectedBatch;
  StudySubject? get selectedSubject => _selectedSubject;
  StudyChapter? get selectedChapter => _selectedChapter;
  int _userXp = 0;
  int get userXp => _userXp;

  List<StudyBatch> get enrolledBatches {
    final Map<String, StudyBatch> map = {};
    for (final b in _progressService.savedEnrolledBatches) {
      map[b.id] = b;
    }
    for (final b in _batches) {
      if (_progressService.isBatchEnrolled(b.id)) {
        map[b.id] = b;
      }
    }
    return map.values.toList();
  }

  bool isBatchEnrolled(String batchId) {
    return _progressService.isBatchEnrolled(batchId);
  }

  Future<void> enrollBatch(StudyBatch batch) async {
    await _progressService.enrollBatch(batch);
    _userXp += 25; // Reward XP for enrolling
    notifyListeners();
  }

  Future<void> unenrollBatch(String batchId) async {
    await _progressService.unenrollBatch(batchId);
    notifyListeners();
  }

  static const List<String> categories = [
    'All',
    'JEE',
    'NEET',
    'Class 12',
    'Class 11',
    'Class 10',
    'Foundation',
    'Upskilling',
  ];

  StudyCourseProvider() {
    _init();
  }

  Future<void> _init() async {
    await _progressService.init();
    await loadBatches();
    loadRecentSessions();
    if (_progressService.enrolledBatchIds.isEmpty && _batches.isNotEmpty) {
      await _progressService.enrollBatch(_batches.first);
    }
  }

  Future<void> loadBatches({bool refresh = false}) async {
    _isLoading = true;
    notifyListeners();

    try {
      _batches = await _service.fetchBatches(
        category: _selectedCategory,
        query: _searchQuery,
        forceRefresh: refresh,
      );
    } catch (e) {
      debugPrint("StudyCourseProvider loadBatches error: $e");
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void loadRecentSessions() {
    _recentSessions = _progressService.getRecentStudySessions();
    notifyListeners();
  }

  Timer? _searchDebounce;

  void setCategory(String category) {
    if (_selectedCategory == category) return;
    _selectedCategory = category;
    loadBatches(refresh: true);
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      loadBatches(refresh: true);
    });
  }

  void selectBatch(StudyBatch batch) {
    _selectedBatch = batch;
    _selectedSubject = batch.subjects.isNotEmpty ? batch.subjects.first : null;
    _selectedChapter = null;
    notifyListeners();
  }

  /// Loads full live details for a batch (including subjects, real faculty, and chapter topics)
  Future<StudyBatch?> loadBatchDetail(String batchId) async {
    try {
      final detailed = await _service.getBatchDetail(batchId);
      if (detailed != null) {
        final index = _batches.indexWhere((b) => b.id == batchId);
        if (index != -1) {
          _batches[index] = detailed;
        }
        if (_selectedBatch?.id == batchId) {
          _selectedBatch = detailed;
          if (_selectedSubject != null) {
            _selectedSubject = detailed.subjects.firstWhere(
              (s) => s.id == _selectedSubject!.id || s.name == _selectedSubject!.name,
              orElse: () => detailed.subjects.isNotEmpty ? detailed.subjects.first : _selectedSubject!,
            );
          }
        }
        notifyListeners();
        return detailed;
      }
    } catch (e) {
      debugPrint("Error loading batch details in provider: $e");
    }
    return null;
  }

  /// Loads real chapters / topics for a specific subject
  Future<List<StudyChapter>> loadSubjectChapters({
    required String batchId,
    required String subjectSlug,
  }) async {
    try {
      final chapters = await _service.fetchSubjectTopics(
        batchId: batchId,
        subjectSlug: subjectSlug,
      );
      if (chapters.isNotEmpty) {
        if (_selectedBatch?.id == batchId) {
          final subIndex = _selectedBatch!.subjects.indexWhere(
            (s) => s.subjectUrl == subjectSlug || s.id == subjectSlug || s.name == subjectSlug,
          );
          if (subIndex != -1) {
            final sub = _selectedBatch!.subjects[subIndex];
            final updatedSub = sub.copyWith(
              chapters: chapters,
              totalLectures: chapters.fold<int>(0, (sum, c) => sum + c.totalLectures),
            );
            final updatedSubjects = List<StudySubject>.from(_selectedBatch!.subjects);
            updatedSubjects[subIndex] = updatedSub;
            _selectedBatch = _selectedBatch!.copyWith(subjects: updatedSubjects);
            notifyListeners();
          }
        }
        return chapters;
      }
    } catch (e) {
      debugPrint("Error in loadSubjectChapters: $e");
    }
    return [];
  }

  /// Loads full contents (lectures & PDFs) for a specific chapter
  Future<ChapterContentsResult> loadChapterContents({
    required String batchId,
    required String subjectSlug,
    required String topicSlug,
    String batchImage = '',
    String fallbackTeacher = '',
  }) async {
    try {
      final result = await _service.fetchChapterContents(
        batchId: batchId,
        subjectSlug: subjectSlug,
        topicSlug: topicSlug,
        batchImage: batchImage,
        fallbackTeacher: fallbackTeacher,
      );

      // Update in cached batches and selectedBatch if applicable
      if (_selectedBatch?.id == batchId) {
        final subIndex = _selectedBatch!.subjects.indexWhere(
          (s) => s.subjectUrl == subjectSlug || s.id == subjectSlug || s.name == subjectSlug,
        );
        if (subIndex != -1) {
          final sub = _selectedBatch!.subjects[subIndex];
          final chIndex = sub.chapters.indexWhere(
            (c) => c.chapterUrl == topicSlug || c.id == topicSlug || c.title == topicSlug,
          );
          if (chIndex != -1) {
            final oldCh = sub.chapters[chIndex];
            final updatedCh = oldCh.copyWith(
              lectures: result.lectures,
              resources: result.resources,
              totalLectures: result.lectures.isNotEmpty ? result.lectures.length : oldCh.totalLectures,
            );
            final updatedChapters = List<StudyChapter>.from(sub.chapters);
            updatedChapters[chIndex] = updatedCh;
            final updatedSub = sub.copyWith(chapters: updatedChapters);
            final updatedSubjects = List<StudySubject>.from(_selectedBatch!.subjects);
            updatedSubjects[subIndex] = updatedSub;
            _selectedBatch = _selectedBatch!.copyWith(subjects: updatedSubjects);
            notifyListeners();
          }
        }
      }

      return result;
    } catch (e) {
      debugPrint("Error loading chapter contents in provider: $e");
      return const ChapterContentsResult(lectures: [], resources: []);
    }
  }

  void selectSubject(StudySubject subject) {
    _selectedSubject = subject;
    _selectedChapter = null;
    notifyListeners();
  }

  void selectChapter(StudyChapter chapter) {
    _selectedChapter = chapter;
    notifyListeners();
  }

  bool isLectureCompleted(String lectureId) {
    return _progressService.isLectureCompleted(lectureId);
  }

  int getLectureWatchedSeconds(String lectureId) {
    return _progressService.getLectureWatchedSeconds(lectureId);
  }

  Future<void> toggleLectureCompleted({
    required String lectureId,
    required String batchId,
    required String subjectId,
    required String chapterId,
    required String lectureTitle,
    required String batchTitle,
  }) async {
    await _progressService.toggleCompleted(
      lectureId: lectureId,
      batchId: batchId,
      subjectId: subjectId,
      chapterId: chapterId,
      lectureTitle: lectureTitle,
      batchTitle: batchTitle,
    );
    loadRecentSessions();
    notifyListeners();
  }

  Future<void> updateProgress({
    required String lectureId,
    required String batchId,
    required String subjectId,
    required String chapterId,
    required String lectureTitle,
    required String batchTitle,
    required int watchedSeconds,
    required int totalSeconds,
    bool? markCompleted,
  }) async {
    await _progressService.updateProgress(
      lectureId: lectureId,
      batchId: batchId,
      subjectId: subjectId,
      chapterId: chapterId,
      lectureTitle: lectureTitle,
      batchTitle: batchTitle,
      watchedSeconds: watchedSeconds,
      totalSeconds: totalSeconds,
      markCompleted: markCompleted,
    );
    loadRecentSessions();
    notifyListeners();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }
}

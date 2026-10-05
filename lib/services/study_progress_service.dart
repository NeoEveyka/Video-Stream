import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/study_models.dart';

class StudyProgressService {
  static final StudyProgressService instance = StudyProgressService._internal();
  StudyProgressService._internal();

  static Directory? _cacheDir;
  final Map<String, StudyProgressRecord> _records = {};
  final Set<String> _enrolledBatchIds = {};
  final Map<String, StudyBatch> _enrolledBatchesMap = {};
  bool _isInitialized = false;

  static Future<Directory> _getCacheDirectory() async {
    if (_cacheDir != null) return _cacheDir!;
    final appDocDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDocDir.path, 'LinkStream_Study_Cache'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _cacheDir = dir;
    return dir;
  }

  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final dir = await _getCacheDirectory();
      final file = File(p.join(dir.path, 'study_progress.json'));
      if (await file.exists()) {
        final content = await file.readAsString();
        final Map<String, dynamic> jsonMap = jsonDecode(content);
        if (jsonMap.containsKey('records') && jsonMap['records'] is Map) {
          final recs = jsonMap['records'] as Map;
          recs.forEach((key, value) {
            if (value is Map) {
              _records[key.toString()] = StudyProgressRecord.fromJson(Map<String, dynamic>.from(value));
            }
          });
        } else {
          jsonMap.forEach((key, value) {
            if (value is Map && !key.toString().startsWith('_')) {
              _records[key.toString()] = StudyProgressRecord.fromJson(Map<String, dynamic>.from(value));
            }
          });
        }

        if (jsonMap.containsKey('enrolledBatchIds') && jsonMap['enrolledBatchIds'] is List) {
          for (final id in jsonMap['enrolledBatchIds']) {
            _enrolledBatchIds.add(id.toString());
          }
        }

        if (jsonMap.containsKey('enrolledBatches') && jsonMap['enrolledBatches'] is Map) {
          final bMap = jsonMap['enrolledBatches'] as Map;
          bMap.forEach((key, value) {
            if (value is Map) {
              _enrolledBatchesMap[key.toString()] = StudyBatch.fromJson(Map<String, dynamic>.from(value));
            }
          });
        }
      }
      _isInitialized = true;
    } catch (e) {
      debugPrint("StudyProgressService init error: $e");
    }
  }

  Future<void> _saveToDisk() async {
    try {
      final dir = await _getCacheDirectory();
      final file = File(p.join(dir.path, 'study_progress.json'));
      final Map<String, dynamic> data = {
        'records': _records.map((k, v) => MapEntry(k, v.toJson())),
        'enrolledBatchIds': _enrolledBatchIds.toList(),
        'enrolledBatches': _enrolledBatchesMap.map((k, v) => MapEntry(k, v.toJson())),
      };
      await file.writeAsString(jsonEncode(data));
    } catch (e) {
      debugPrint("StudyProgressService save error: $e");
    }
  }

  Set<String> get enrolledBatchIds => Set.unmodifiable(_enrolledBatchIds);
  List<StudyBatch> get savedEnrolledBatches => _enrolledBatchesMap.values.toList();

  bool isBatchEnrolled(String batchId) => _enrolledBatchIds.contains(batchId);

  Future<void> enrollBatch(StudyBatch batch) async {
    await init();
    _enrolledBatchIds.add(batch.id);
    _enrolledBatchesMap[batch.id] = batch;
    await _saveToDisk();
  }

  Future<void> unenrollBatch(String batchId) async {
    await init();
    _enrolledBatchIds.remove(batchId);
    _enrolledBatchesMap.remove(batchId);
    await _saveToDisk();
  }

  /// Record or update lecture watch progress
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
    await init();
    final isCompleted = markCompleted ??
        (totalSeconds > 0 && (watchedSeconds / totalSeconds) >= 0.9);

    final record = StudyProgressRecord(
      lectureId: lectureId,
      batchId: batchId,
      subjectId: subjectId,
      chapterId: chapterId,
      lectureTitle: lectureTitle,
      batchTitle: batchTitle,
      watchedSeconds: watchedSeconds,
      totalSeconds: totalSeconds,
      isCompleted: isCompleted,
      lastWatchedAt: DateTime.now(),
    );

    _records[lectureId] = record;
    await _saveToDisk();
  }

  /// Toggle manual lecture completed status
  Future<void> toggleCompleted({
    required String lectureId,
    required String batchId,
    required String subjectId,
    required String chapterId,
    required String lectureTitle,
    required String batchTitle,
  }) async {
    await init();
    final current = _records[lectureId];
    final bool newStatus = !(current?.isCompleted ?? false);

    final record = StudyProgressRecord(
      lectureId: lectureId,
      batchId: batchId,
      subjectId: subjectId,
      chapterId: chapterId,
      lectureTitle: lectureTitle,
      batchTitle: batchTitle,
      watchedSeconds: newStatus ? (current?.totalSeconds ?? 100) : 0,
      totalSeconds: current?.totalSeconds ?? 100,
      isCompleted: newStatus,
      lastWatchedAt: DateTime.now(),
    );

    _records[lectureId] = record;
    await _saveToDisk();
  }

  StudyProgressRecord? getProgress(String lectureId) {
    return _records[lectureId];
  }

  bool isLectureCompleted(String lectureId) {
    return _records[lectureId]?.isCompleted ?? false;
  }

  int getLectureWatchedSeconds(String lectureId) {
    return _records[lectureId]?.watchedSeconds ?? 0;
  }

  /// Get list of recently watched items for "Continue Studying"
  List<StudyProgressRecord> getRecentStudySessions({int limit = 10}) {
    final list = _records.values.toList();
    list.sort((a, b) => b.lastWatchedAt.compareTo(a.lastWatchedAt));
    return list.take(limit).toList();
  }

  /// Calculate completion stats for a batch
  Map<String, int> getBatchStats(StudyBatch batch) {
    int total = 0;
    int completed = 0;

    for (final subject in batch.subjects) {
      for (final chapter in subject.chapters) {
        for (final lecture in chapter.lectures) {
          total++;
          if (isLectureCompleted(lecture.id)) {
            completed++;
          }
        }
      }
    }

    return {
      'total': total > 0 ? total : batch.totalLectures,
      'completed': completed,
    };
  }
}

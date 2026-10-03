import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/study_models.dart';

class StudyCourseService {
  static final StudyCourseService instance = StudyCourseService._internal();
  StudyCourseService._internal();

  static const String _liveBaseUrl = 'https://pwthor.live';
  static const String _proxyPenpencilUrl =
      'https://proxy.streamvideo.co.in/fetch/api.penpencil.co';

  /// Master auth token for pwthor session
  static const String _masterAuthToken =
      "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJtb2JpbGUiOiI1Mjg0NDcyMTUzMzAiLCJuYW1lIjoiUFdUaG9yIFVzZXIgZTQzNDg5MmEiLCJyYW5kb21JZCI6ImU0MzQ4OTJhLWY4ZjYtNDE3YS1hMjU1LTgyYTMyMGMyYzkxNSIsImF1dGhUeXBlIjoiZGlyZWN0X2xvZ2luIiwiZGlyZWN0TG9naW4iOnRydWUsImlhdCI6MTc5MTAwOTE5NywiZXhwIjoxNzk4Nzg1MTk3fQ.W6EyttOadhgfcOtZJYiVb1rehBnIjbTcL9Fi8fM0kHQ";

  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  static Directory? _cacheDir;
  List<StudyBatch> _cachedBatches = [];
  final Map<String, StudyBatch> _detailedBatchCache = {};
  final Map<String, List<StudyLecture>> _chapterLecturesCache = {};
  final Map<String, List<StudyResource>> _chapterResourcesCache = {};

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

  /// Make request to PWThor live API (e.g. AllBatches, Search)
  Future<dynamic> _makePwthorGetRequest(String url) async {
    final client = HttpClient();
    client.userAgent = _userAgent;
    client.connectionTimeout = const Duration(seconds: 12);

    try {
      final uri = Uri.parse(url);
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', _userAgent);
      req.headers.set('Referer', 'https://pwthor.live/study/batches');
      req.headers.set('Accept', 'application/json');
      req.headers.set('Cookie', 'auth_token=$_masterAuthToken');

      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        return jsonDecode(body);
      } else {
        debugPrint("PWThor GET $url status: ${res.statusCode}");
      }
    } catch (e) {
      debugPrint("PWThor GET $url error: $e");
    } finally {
      client.close();
    }
    return null;
  }

  /// Make request to Penpencil Proxy API for real batch details, subjects, chapters, lectures, and PDFs
  Future<dynamic> _makeProxyGetRequest(String path) async {
    final client = HttpClient();
    client.userAgent = _userAgent;
    client.connectionTimeout = const Duration(seconds: 15);

    try {
      final fullUrl = path.startsWith('http') ? path : '$_proxyPenpencilUrl$path';
      final uri = Uri.parse(fullUrl);
      final req = await client.getUrl(uri);
      req.headers.set('accept', 'application/json, text/plain, */*');
      req.headers.set('referer', 'https://pwthor.live/');
      req.headers.set('origin', 'https://pwthor.live');
      req.headers.set('client-id', '5eb393ee95fab7468a79d189');
      req.headers.set('client-type', 'WEB');
      req.headers.set('client-version', '2.2.7');
      req.headers.set('user-agent', _userAgent);

      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        if (body.isNotEmpty) {
          return jsonDecode(body);
        }
      } else {
        debugPrint("Penpencil Proxy GET $path status: ${res.statusCode}");
      }
    } catch (e) {
      debugPrint("Penpencil Proxy GET $path error: $e");
    } finally {
      client.close();
    }
    return null;
  }

  /// Fetch all batches live from pwthor.live
  Future<List<StudyBatch>> fetchBatches({
    String category = 'All',
    String query = '',
    bool forceRefresh = false,
  }) async {
    final effectiveQuery = query.trim().isNotEmpty
        ? query.trim()
        : (category != 'All' ? category : '');

    // 1. Check in-memory cache
    if (effectiveQuery.isEmpty && _cachedBatches.isNotEmpty && !forceRefresh) {
      return _cachedBatches;
    }

    // 2. Query live from pwthor.live
    List<StudyBatch> liveBatches = [];
    final String endpoint = effectiveQuery.isNotEmpty
        ? '$_liveBaseUrl/api/searchBatch?name=${Uri.encodeComponent(effectiveQuery)}&page=1'
        : '$_liveBaseUrl/api/AllBatches?page=1';

    debugPrint("Fetching live batches from PWThor: $endpoint");
    final json = await _makePwthorGetRequest(endpoint);

    if (json != null) {
      List<dynamic>? rawList;
      if (json is Map && json['data'] is List) {
        rawList = json['data'];
      } else if (json is List) {
        rawList = json;
      }

      if (rawList != null && rawList.isNotEmpty) {
        liveBatches = rawList.map((item) {
          final map = Map<String, dynamic>.from(item);
          final batchId = map['batchId']?.toString() ?? map['_id']?.toString() ?? '';
          final name = map['batchName']?.toString() ?? 'Batch';
          final image = map['batchImage']?.toString() ?? '';
          final language = map['language']?.toString() ?? 'Hinglish';
          final startDate = map['startDate']?.toString().split('T').first ?? '';
          final endDate = map['endDate']?.toString().split('T').first ?? '';
          final byName = map['byName']?.toString() ?? '';

          String cat = _detectCategory(name);

          return StudyBatch(
            id: batchId,
            title: name,
            description: byName.isNotEmpty
                ? byName
                : "Official full syllabus batch extracted live from PWThor. Includes lectures, DPPs, and comprehensive materials.",
            thumbnail: image.isNotEmpty
                ? image
                : 'https://images.unsplash.com/photo-1532094349884-543bc11b234d?auto=format&fit=crop&w=800&q=80',
            category: cat,
            instructor: byName.isNotEmpty ? byName : "PW Star Faculties",
            language: language,
            startDate: startDate,
            endDate: endDate,
            rating: 4.9,
            batchUrl: '$_liveBaseUrl/study/batches/$batchId',
            tags: [cat, language, if (byName.isNotEmpty) byName],
            totalLectures: 0,
            completedLectures: 0,
            subjects: const [],
          );
        }).toList();
      }
    }

    if (liveBatches.isNotEmpty) {
      if (effectiveQuery.isEmpty) {
        _cachedBatches = liveBatches;
        await _saveBatchesToDisk(liveBatches);
      }
      return liveBatches;
    }

    // 3. Fallback to local disk cache
    final diskBatches = await _loadBatchesFromDisk();
    if (diskBatches.isNotEmpty) {
      _cachedBatches = diskBatches;
      return diskBatches;
    }

    return [];
  }

  static String _detectCategory(String name) {
    final upperName = name.toUpperCase();
    if (upperName.contains('NEET') || upperName.contains('MEDIC')) {
      return 'NEET';
    } else if (upperName.contains('JEE') || upperName.contains('IIT')) {
      return 'JEE';
    } else if (upperName.contains('12TH') || upperName.contains('CLASS 12')) {
      return 'Class 12';
    } else if (upperName.contains('11TH') || upperName.contains('CLASS 11')) {
      return 'Class 11';
    } else if (upperName.contains('10TH') || upperName.contains('CLASS 10')) {
      return 'Class 10';
    } else if (upperName.contains('DROPPER') || upperName.contains('REPEAT')) {
      return 'Dropper';
    } else if (upperName.contains('FOUNDATION') || upperName.contains('OLYMP')) {
      return 'Foundation';
    } else if (upperName.contains('POLICE') ||
        upperName.contains('SSC') ||
        upperName.contains('GOVT') ||
        upperName.contains('SI')) {
      return 'Government';
    }
    return 'General';
  }

  static String _cleanHtml(String? text) {
    if (text == null || text.trim().isEmpty) return '';
    return text
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _formatDuration(dynamic raw) {
    if (raw == null) return '';
    final s = raw.toString().trim();
    if (s.isEmpty || s == 'null') return '';
    if (s.contains(':')) {
      final parts = s.split(':');
      if (parts.length == 3) {
        final h = int.tryParse(parts[0]) ?? 0;
        final m = int.tryParse(parts[1]) ?? 0;
        return h > 0 ? '${h}h ${m}m' : '${m}m';
      } else if (parts.length == 2) {
        final m = int.tryParse(parts[0]) ?? 0;
        final sec = int.tryParse(parts[1]) ?? 0;
        return '${m}m ${sec}s';
      }
    }
    final sec = int.tryParse(s);
    if (sec != null && sec > 0) {
      final h = sec ~/ 3600;
      final m = (sec % 3600) ~/ 60;
      return h > 0 ? '${h}h ${m}m' : '${m}m';
    }
    return s;
  }

  static int _parseDurationSeconds(dynamic raw) {
    if (raw == null) return 0;
    final s = raw.toString().trim();
    if (s.isEmpty || s == 'null') return 0;
    if (s.contains(':')) {
      final parts = s.split(':');
      if (parts.length == 3) {
        final h = int.tryParse(parts[0]) ?? 0;
        final m = int.tryParse(parts[1]) ?? 0;
        final sec = int.tryParse(parts[2]) ?? 0;
        return (h * 3600) + (m * 60) + sec;
      } else if (parts.length == 2) {
        final m = int.tryParse(parts[0]) ?? 0;
        final sec = int.tryParse(parts[1]) ?? 0;
        return (m * 60) + sec;
      }
    }
    return int.tryParse(s) ?? 0;
  }

  static String _pickSubjectIcon(String subjectName) {
    final u = subjectName.toUpperCase();
    if (u.contains('PHYSIC')) return '⚡';
    if (u.contains('CHEM')) return '🧪';
    if (u.contains('BOTAN') || u.contains('BIOLO')) return '🧬';
    if (u.contains('ZOOLO')) return '🦁';
    if (u.contains('MATH')) return '📐';
    if (u.contains('REASON') || u.contains('LOGIC')) return '🧩';
    if (u.contains('ENGLISH') || u.contains('HINDI')) return '📖';
    if (u.contains('TEST')) return '📝';
    if (u.contains('NOTICE') || u.contains('STARTER')) return '📢';
    if (u.contains('GK') || u.contains('CURRENT') || u.contains('GS')) return '🌍';
    if (u.contains('HISTORY') || u.contains('POLITY') || u.contains('GEOG')) return '🏛️';
    return '📚';
  }

  /// Get detailed batch with all real subjects & chapters live from penpencil proxy
  Future<StudyBatch?> getBatchDetail(String batchId) async {
    if (_detailedBatchCache.containsKey(batchId)) {
      return _detailedBatchCache[batchId];
    }

    try {
      debugPrint("Extracting real batch details for batchId: $batchId");
      final detailsJson = await _makeProxyGetRequest('/v3/batches/$batchId/details');

      if (detailsJson != null && detailsJson['data'] != null) {
        final data = Map<String, dynamic>.from(detailsJson['data']);
        final name = data['name']?.toString() ?? 'Batch';
        final rawDesc = data['description']?.toString() ?? '';
        final cleanDesc = _cleanHtml(rawDesc);
        final image = data['previewImage']?.toString() ??
            data['fee']?['bannerUrl']?.toString() ??
            '';
        final language = data['language']?.toString() ?? 'Hinglish';
        final startDate = data['startDate']?.toString().split('T').first ?? '';
        final endDate = data['endDate']?.toString().split('T').first ?? '';

        // Extract teachers
        String instructorName = '';
        if (data['teachers'] is List && (data['teachers'] as List).isNotEmpty) {
          final tList = (data['teachers'] as List)
              .map((t) => "${t['firstName'] ?? ''} ${t['lastName'] ?? ''}".trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (tList.isNotEmpty) instructorName = tList.join(', ');
        }

        final cat = _detectCategory(name);

        // Extract real subjects
        List<StudySubject> loadedSubjects = [];
        if (data['subjects'] is List && (data['subjects'] as List).isNotEmpty) {
          final rawSubjects = data['subjects'] as List;

          for (final rawSub in rawSubjects) {
            final sMap = Map<String, dynamic>.from(rawSub);
            final subName = sMap['subject']?.toString() ?? 'Subject';
            final subSlug = sMap['slug']?.toString() ?? sMap['_id']?.toString() ?? '';
            final subId = sMap['_id']?.toString() ?? '${batchId}_sub_$subSlug';
            final totalLecs = (sMap['lectureCount'] as num?)?.toInt() ?? 0;

            // Extract faculty for this subject
            String subTeacher = '';
            if (sMap['teacherIds'] is List && (sMap['teacherIds'] as List).isNotEmpty) {
              final teachers = (sMap['teacherIds'] as List)
                  .map((t) => "${t['firstName'] ?? ''} ${t['lastName'] ?? ''}".trim())
                  .where((s) => s.isNotEmpty)
                  .toList();
              if (teachers.isNotEmpty) subTeacher = teachers.join(', ');
            }
            if (subTeacher.isEmpty && instructorName.isNotEmpty) {
              subTeacher = instructorName;
            }

            final icon = _pickSubjectIcon(subName);

            // Fetch real topics/chapters for this subject
            List<StudyChapter> loadedChapters = [];
            if (subSlug.isNotEmpty) {
              final topicsJson = await _makeProxyGetRequest(
                '/v2/batches/$batchId/subject/$subSlug/topics?page=1',
              );

              if (topicsJson != null && topicsJson['data'] is List) {
                final rawTopics = topicsJson['data'] as List;
                int chNumber = 1;

                for (final rawTopic in rawTopics) {
                  final tMap = Map<String, dynamic>.from(rawTopic);
                  final topicName = tMap['name']?.toString() ?? 'Chapter $chNumber';
                  final topicSlug = tMap['slug']?.toString() ??
                      tMap['_id']?.toString() ??
                      tMap['tag']?.toString() ??
                      '';
                  final topicId = tMap['_id']?.toString() ?? '${subId}_ch_$topicSlug';
                  final numVideos = (tMap['videos'] as num?)?.toInt() ??
                      (tMap['lectureVideos'] as num?)?.toInt() ??
                      0;

                  // Parse chapter number if formatted in name like "Ch - 01 : ..."
                  int parsedNum = chNumber;
                  final numMatch = RegExp(r'Ch\s*-\s*0*(\d+)', caseSensitive: false)
                      .firstMatch(topicName);
                  if (numMatch != null) {
                    parsedNum = int.tryParse(numMatch.group(1) ?? '') ?? chNumber;
                  }

                  loadedChapters.add(
                    StudyChapter(
                      id: topicId,
                      chapterNumber: parsedNum,
                      title: topicName,
                      description:
                          'Real PW live syllabus topic with official video lectures, class notes PDF, and DPP exercises.',
                      chapterUrl: topicSlug, // Storing topicSlug for easy content fetching
                      totalLectures: numVideos,
                      lectures: const [],
                      resources: const [],
                    ),
                  );
                  chNumber++;
                }
              }
            }

            loadedSubjects.add(
              StudySubject(
                id: subId,
                name: subName,
                icon: icon,
                teacher: subTeacher.isNotEmpty
                    ? subTeacher
                    : (instructorName.isNotEmpty ? instructorName : 'PW Expert Faculty'),
                subjectUrl: subSlug, // Storing subSlug for easy topic fetching
                totalLectures: totalLecs > 0
                    ? totalLecs
                    : loadedChapters.fold<int>(0, (int sum, c) => sum + c.totalLectures),
                chapters: loadedChapters,
              ),
            );
          }
        }

        // Prefetch first chapter's content for the first 2 subjects so classes tab is populated
        if (loadedSubjects.isNotEmpty) {
          for (int si = 0; si < loadedSubjects.length && si < 3; si++) {
            final sub = loadedSubjects[si];
            if (sub.chapters.isNotEmpty) {
              final firstCh = sub.chapters.first;
              final chKey = '${batchId}_${sub.subjectUrl}_${firstCh.chapterUrl}';
              if (!_chapterLecturesCache.containsKey(chKey)) {
                final contents = await fetchChapterContents(
                  batchId: batchId,
                  subjectSlug: sub.subjectUrl,
                  topicSlug: firstCh.chapterUrl,
                  batchImage: image,
                  fallbackTeacher: sub.teacher,
                );

                // Update first chapter with loaded lectures
                final updatedChapters = List<StudyChapter>.from(sub.chapters);
                updatedChapters[0] = firstCh.copyWith(
                  lectures: contents.lectures,
                  resources: contents.resources,
                  totalLectures: contents.lectures.isNotEmpty
                      ? contents.lectures.length
                      : firstCh.totalLectures,
                );
                loadedSubjects[si] = sub.copyWith(
                  chapters: updatedChapters,
                  totalLectures: updatedChapters.fold<int>(0, (int sum, c) => sum + c.totalLectures),
                );
              }
            }
          }
        }

        final detailedBatch = StudyBatch(
          id: batchId,
          title: name,
          description: cleanDesc.isNotEmpty
              ? cleanDesc
              : "Official full syllabus batch extracted live from PWThor. Includes lectures, DPPs, and comprehensive materials.",
          thumbnail: image.isNotEmpty
              ? image
              : 'https://images.unsplash.com/photo-1532094349884-543bc11b234d?auto=format&fit=crop&w=800&q=80',
          category: cat,
          instructor: instructorName.isNotEmpty
              ? instructorName
              : (data['byName']?.toString() ?? "PW Star Faculties"),
          language: language,
          startDate: startDate,
          endDate: endDate,
          rating: 4.9,
          batchUrl: '$_liveBaseUrl/study/batches/$batchId',
          tags: [cat, language, if (instructorName.isNotEmpty) instructorName],
          totalLectures: loadedSubjects.fold<int>(0, (int sum, s) => sum + s.totalLectures),
          subjects: loadedSubjects,
        );

        _detailedBatchCache[batchId] = detailedBatch;
        return detailedBatch;
      }
    } catch (e) {
      debugPrint("Error fetching detailed batch: $e");
    }

    return null;
  }

  /// Fetch real chapters / topics for a specific subject
  Future<List<StudyChapter>> fetchSubjectTopics({
    required String batchId,
    required String subjectSlug,
  }) async {
    try {
      final topicsJson = await _makeProxyGetRequest(
        '/v2/batches/$batchId/subject/$subjectSlug/topics?page=1',
      );

      if (topicsJson != null && topicsJson['data'] is List) {
        final rawTopics = topicsJson['data'] as List;
        int chNumber = 1;
        List<StudyChapter> chapters = [];

        for (final rawTopic in rawTopics) {
          final tMap = Map<String, dynamic>.from(rawTopic);
          final topicName = tMap['name']?.toString() ?? 'Chapter $chNumber';
          final topicSlug = tMap['slug']?.toString() ??
              tMap['_id']?.toString() ??
              tMap['tag']?.toString() ??
              '';
          final topicId = tMap['_id']?.toString() ?? '${batchId}_${subjectSlug}_ch_$topicSlug';
          final numVideos = (tMap['videos'] as num?)?.toInt() ??
              (tMap['lectureVideos'] as num?)?.toInt() ??
              0;

          int parsedNum = chNumber;
          final numMatch = RegExp(r'Ch\s*-\s*0*(\d+)', caseSensitive: false)
              .firstMatch(topicName);
          if (numMatch != null) {
            parsedNum = int.tryParse(numMatch.group(1) ?? '') ?? chNumber;
          }

          chapters.add(
            StudyChapter(
              id: topicId,
              chapterNumber: parsedNum,
              title: topicName,
              description: 'Official PW syllabus chapter containing live lectures, DPPs, and notes.',
              chapterUrl: topicSlug,
              totalLectures: numVideos,
              lectures: const [],
              resources: const [],
            ),
          );
          chNumber++;
        }
        return chapters;
      }
    } catch (e) {
      debugPrint("Error fetching subject topics: $e");
    }
    return [];
  }

  /// Fetch full real content (video lectures, class notes PDF, DPPs) for a specific chapter/topic
  Future<ChapterContentsResult> fetchChapterContents({
    required String batchId,
    required String subjectSlug,
    required String topicSlug,
    String batchImage = '',
    String fallbackTeacher = '',
  }) async {
    final cacheKey = '${batchId}_${subjectSlug}_$topicSlug';
    if (_chapterLecturesCache.containsKey(cacheKey) &&
        _chapterResourcesCache.containsKey(cacheKey)) {
      return ChapterContentsResult(
        lectures: _chapterLecturesCache[cacheKey]!,
        resources: _chapterResourcesCache[cacheKey]!,
      );
    }

    final List<StudyLecture> lectures = [];
    final List<StudyResource> resources = [];

    try {
      debugPrint(
        "Fetching real chapter contents: batch=$batchId, sub=$subjectSlug, topic=$topicSlug",
      );

      // 1. Fetch Real Video Lectures
      final videosJson = await _makeProxyGetRequest(
        '/v2/batches/$batchId/subject/$subjectSlug/contents?tag=$topicSlug&contentType=videos&page=1',
      );

      if (videosJson != null && videosJson['data'] is List) {
        final videoList = videosJson['data'] as List;
        int lecNum = 1;

        for (final v in videoList) {
          final vMap = Map<String, dynamic>.from(v);
          final lecId = vMap['_id']?.toString() ?? '${cacheKey}_lec_$lecNum';
          final topic = vMap['topic']?.toString() ??
              vMap['name']?.toString() ??
              'Lecture ${lecNum.toString().padLeft(2, '0')}';

          // Extract Video Stream URL
          String videoUrl = vMap['url']?.toString() ?? '';
          if (videoUrl.isEmpty && vMap['videoDetails'] is Map) {
            videoUrl = vMap['videoDetails']['videoUrl']?.toString() ??
                vMap['videoDetails']['embedCode']?.toString() ??
                '';
          }
          if (videoUrl.isEmpty) {
            videoUrl = vMap['ytStreamUrl']?.toString() ?? '';
          }

          // If embed URL (e.g. https://youtube.com/embed/xyz), convert to standard watch url
          if (videoUrl.contains('youtube.com/embed/')) {
            final ytId = videoUrl.split('youtube.com/embed/').last.split('?').first;
            if (ytId.isNotEmpty) {
              videoUrl = 'https://www.youtube.com/watch?v=$ytId';
            }
          }

          // Fallback if empty video url
          if (videoUrl.isEmpty) {
            videoUrl = 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';
          }

          // Thumbnail
          String thumb = '';
          if (vMap['videoDetails'] is Map) {
            thumb = vMap['videoDetails']['image']?.toString() ?? '';
          }
          if (thumb.isEmpty) {
            thumb = vMap['image']?.toString() ?? batchImage;
          }

          // Duration
          dynamic rawDur = vMap['duration'];
          if ((rawDur == null || rawDur.toString() == 'null') &&
              vMap['videoDetails'] is Map) {
            rawDur = vMap['videoDetails']['duration'];
          }
          final formattedDur = _formatDuration(rawDur);
          final durSec = _parseDurationSeconds(rawDur);

          // Date
          final date = vMap['date']?.toString().split('T').first ??
              vMap['startTime']?.toString().split('T').first ??
              '';

          lectures.add(
            StudyLecture(
              id: lecId,
              lectureNumber: lecNum,
              title: topic,
              duration: formattedDur.isNotEmpty ? formattedDur : '1h 20m',
              durationSeconds: durSec > 0 ? durSec : 4800,
              videoUrl: videoUrl,
              thumbnail: thumb,
              date: date,
              teacher: fallbackTeacher.isNotEmpty ? fallbackTeacher : 'PW Faculty',
            ),
          );
          lecNum++;
        }
      }

      // 2. Fetch Class Notes PDF
      final notesJson = await _makeProxyGetRequest(
        '/v2/batches/$batchId/subject/$subjectSlug/contents?tag=$topicSlug&contentType=notes&page=1',
      );

      if (notesJson != null && notesJson['data'] is List) {
        final notesList = notesJson['data'] as List;
        int noteNum = 1;

        for (final n in notesList) {
          final nMap = Map<String, dynamic>.from(n);
          if (nMap['homeworkIds'] is List && (nMap['homeworkIds'] as List).isNotEmpty) {
            for (final hw in nMap['homeworkIds'] as List) {
              final hwMap = Map<String, dynamic>.from(hw);
              final hwTitle = hwMap['topic']?.toString() ?? 'Class Notes $noteNum';
              final hwNote = hwMap['note']?.toString() ?? 'Notes';

              String pdfUrl = '';
              String sizeStr = '';
              if (hwMap['attachmentIds'] is List &&
                  (hwMap['attachmentIds'] as List).isNotEmpty) {
                final att = Map<String, dynamic>.from((hwMap['attachmentIds'] as List).first);
                final base = att['baseUrl']?.toString() ?? 'https://static.pw.live/';
                final key = att['key']?.toString() ?? '';
                if (key.isNotEmpty) {
                  pdfUrl = '$base$key';
                }
                if (att['name'] != null) {
                  sizeStr = 'PDF Document';
                }
              }

              if (pdfUrl.isEmpty) {
                pdfUrl = hwMap['documentUrl']?.toString() ?? hwMap['url']?.toString() ?? '';
              }

              if (pdfUrl.isNotEmpty) {
                resources.add(
                  StudyResource(
                    id: hwMap['_id']?.toString() ?? '${cacheKey}_note_$noteNum',
                    title: hwTitle,
                    type: hwNote.toUpperCase().contains('DPP') ? 'DPP' : 'Notes',
                    pdfUrl: pdfUrl,
                    size: sizeStr.isNotEmpty ? sizeStr : 'Class Notes PDF',
                    date: nMap['date']?.toString().split('T').first ?? '',
                  ),
                );
                noteNum++;
              }
            }
          }
        }
      }

      // 3. Fetch DPP Notes
      final dppJson = await _makeProxyGetRequest(
        '/v2/batches/$batchId/subject/$subjectSlug/contents?tag=$topicSlug&contentType=DppNotes&page=1',
      );

      if (dppJson != null && dppJson['data'] is List) {
        final dppList = dppJson['data'] as List;
        int dppNum = 1;

        for (final d in dppList) {
          final dMap = Map<String, dynamic>.from(d);
          if (dMap['homeworkIds'] is List && (dMap['homeworkIds'] as List).isNotEmpty) {
            for (final hw in dMap['homeworkIds'] as List) {
              final hwMap = Map<String, dynamic>.from(hw);
              final hwTitle = hwMap['topic']?.toString() ?? 'DPP Sheet $dppNum';

              String pdfUrl = '';
              if (hwMap['attachmentIds'] is List &&
                  (hwMap['attachmentIds'] as List).isNotEmpty) {
                final att = Map<String, dynamic>.from((hwMap['attachmentIds'] as List).first);
                final base = att['baseUrl']?.toString() ?? 'https://static.pw.live/';
                final key = att['key']?.toString() ?? '';
                if (key.isNotEmpty) {
                  pdfUrl = '$base$key';
                }
              }

              if (pdfUrl.isNotEmpty) {
                resources.add(
                  StudyResource(
                    id: hwMap['_id']?.toString() ?? '${cacheKey}_dpp_$dppNum',
                    title: hwTitle,
                    type: 'DPP',
                    pdfUrl: pdfUrl,
                    size: 'Practice Sheet PDF',
                    date: dMap['date']?.toString().split('T').first ?? '',
                  ),
                );
                dppNum++;
              }
            }
          }
        }
      }

      // 4. Fetch Exercises / Quizzes
      final exerciseJson = await _makeProxyGetRequest(
        '/v2/batches/$batchId/subject/$subjectSlug/contents?tag=$topicSlug&contentType=exercises&page=1',
      );

      if (exerciseJson != null && exerciseJson['data'] is List) {
        final exList = exerciseJson['data'] as List;
        int exNum = 1;

        for (final ex in exList) {
          final exMap = Map<String, dynamic>.from(ex);
          if (exMap['exerciseIds'] is List && (exMap['exerciseIds'] as List).isNotEmpty) {
            for (final item in exMap['exerciseIds'] as List) {
              final itemMap = Map<String, dynamic>.from(item);
              final exTitle = itemMap['title']?.toString() ?? 'Practice Exercise $exNum';

              resources.add(
                StudyResource(
                  id: itemMap['_id']?.toString() ?? '${cacheKey}_quiz_$exNum',
                  title: exTitle,
                  type: 'Exercise Quiz',
                  pdfUrl: 'https://pwthor.live/study/batches/$batchId',
                  size: 'Interactive Test',
                  date: exMap['date']?.toString().split('T').first ?? '',
                ),
              );
              exNum++;
            }
          }
        }
      }
    } catch (e) {
      debugPrint("Error extracting chapter contents: $e");
    }

    _chapterLecturesCache[cacheKey] = lectures;
    _chapterResourcesCache[cacheKey] = resources;

    return ChapterContentsResult(lectures: lectures, resources: resources);
  }

  // ── Local Storage Persistence ───────────────────────────────────────────────

  Future<List<StudyBatch>> _loadBatchesFromDisk() async {
    try {
      final dir = await _getCacheDirectory();
      final file = File(p.join(dir.path, 'batches_cache.json'));
      if (await file.exists()) {
        final content = await file.readAsString();
        final List<dynamic> jsonList = jsonDecode(content);
        return jsonList
            .map((e) => StudyBatch.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (e) {
      debugPrint("Error reading batches disk cache: $e");
    }
    return [];
  }

  Future<void> _saveBatchesToDisk(List<StudyBatch> list) async {
    try {
      final dir = await _getCacheDirectory();
      final file = File(p.join(dir.path, 'batches_cache.json'));
      final data = list.map((b) => b.toJson()).toList();
      await file.writeAsString(jsonEncode(data));
    } catch (e) {
      debugPrint("Error writing batches disk cache: $e");
    }
  }
}

class ChapterContentsResult {
  final List<StudyLecture> lectures;
  final List<StudyResource> resources;

  const ChapterContentsResult({
    required this.lectures,
    required this.resources,
  });
}

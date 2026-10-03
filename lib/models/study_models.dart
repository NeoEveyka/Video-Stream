
/// Represents a full Study Batch (Course / Test Series / Fast-track)
class StudyBatch {
  final String id;
  final String title;
  final String description;
  final String thumbnail;
  final String category; // 'JEE', 'NEET', 'Class 12', 'Class 11', 'Class 10', 'Foundation', 'Upskilling'
  final String instructor;
  final String language; // 'Hinglish', 'Hindi', 'English'
  final String startDate;
  final String endDate;
  final double rating;
  final String batchUrl;
  final List<String> tags;
  final List<StudySubject> subjects;
  final int totalLectures;
  final int completedLectures;

  const StudyBatch({
    required this.id,
    required this.title,
    this.description = '',
    this.thumbnail = '',
    this.category = 'General',
    this.instructor = '',
    this.language = 'Hinglish',
    this.startDate = '',
    this.endDate = '',
    this.rating = 4.8,
    required this.batchUrl,
    this.tags = const [],
    this.subjects = const [],
    this.totalLectures = 0,
    this.completedLectures = 0,
  });

  double get progressPercentage =>
      totalLectures > 0 ? (completedLectures / totalLectures).clamp(0.0, 1.0) : 0.0;

  StudyBatch copyWith({
    String? id,
    String? title,
    String? description,
    String? thumbnail,
    String? category,
    String? instructor,
    String? language,
    String? startDate,
    String? endDate,
    double? rating,
    String? batchUrl,
    List<String>? tags,
    List<StudySubject>? subjects,
    int? totalLectures,
    int? completedLectures,
  }) {
    return StudyBatch(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      thumbnail: thumbnail ?? this.thumbnail,
      category: category ?? this.category,
      instructor: instructor ?? this.instructor,
      language: language ?? this.language,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      rating: rating ?? this.rating,
      batchUrl: batchUrl ?? this.batchUrl,
      tags: tags ?? this.tags,
      subjects: subjects ?? this.subjects,
      totalLectures: totalLectures ?? this.totalLectures,
      completedLectures: completedLectures ?? this.completedLectures,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'thumbnail': thumbnail,
        'category': category,
        'instructor': instructor,
        'language': language,
        'startDate': startDate,
        'endDate': endDate,
        'rating': rating,
        'batchUrl': batchUrl,
        'tags': tags,
        'subjects': subjects.map((s) => s.toJson()).toList(),
        'totalLectures': totalLectures,
        'completedLectures': completedLectures,
      };

  factory StudyBatch.fromJson(Map<String, dynamic> json) => StudyBatch(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        thumbnail: json['thumbnail']?.toString() ?? '',
        category: json['category']?.toString() ?? 'General',
        instructor: json['instructor']?.toString() ?? '',
        language: json['language']?.toString() ?? 'Hinglish',
        startDate: json['startDate']?.toString() ?? '',
        endDate: json['endDate']?.toString() ?? '',
        rating: (json['rating'] as num?)?.toDouble() ?? 4.8,
        batchUrl: json['batchUrl']?.toString() ?? '',
        tags: (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
        subjects: (json['subjects'] as List<dynamic>?)
                ?.map((e) => StudySubject.fromJson(Map<String, dynamic>.from(e)))
                .toList() ??
            const [],
        totalLectures: (json['totalLectures'] as num?)?.toInt() ?? 0,
        completedLectures: (json['completedLectures'] as num?)?.toInt() ?? 0,
      );
}

/// Represents a Subject inside a Batch (e.g. Physics, Chemistry, Maths)
class StudySubject {
  final String id;
  final String name;
  final String icon;
  final String teacher;
  final String subjectUrl;
  final List<StudyChapter> chapters;
  final int totalLectures;
  final int completedLectures;

  const StudySubject({
    required this.id,
    required this.name,
    this.icon = '',
    this.teacher = '',
    this.subjectUrl = '',
    this.chapters = const [],
    this.totalLectures = 0,
    this.completedLectures = 0,
  });

  double get progressPercentage =>
      totalLectures > 0 ? (completedLectures / totalLectures).clamp(0.0, 1.0) : 0.0;

  StudySubject copyWith({
    String? id,
    String? name,
    String? icon,
    String? teacher,
    String? subjectUrl,
    List<StudyChapter>? chapters,
    int? totalLectures,
    int? completedLectures,
  }) {
    return StudySubject(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      teacher: teacher ?? this.teacher,
      subjectUrl: subjectUrl ?? this.subjectUrl,
      chapters: chapters ?? this.chapters,
      totalLectures: totalLectures ?? this.totalLectures,
      completedLectures: completedLectures ?? this.completedLectures,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'teacher': teacher,
        'subjectUrl': subjectUrl,
        'chapters': chapters.map((c) => c.toJson()).toList(),
        'totalLectures': totalLectures,
        'completedLectures': completedLectures,
      };

  factory StudySubject.fromJson(Map<String, dynamic> json) => StudySubject(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        icon: json['icon']?.toString() ?? '',
        teacher: json['teacher']?.toString() ?? '',
        subjectUrl: json['subjectUrl']?.toString() ?? '',
        chapters: (json['chapters'] as List<dynamic>?)
                ?.map((e) => StudyChapter.fromJson(Map<String, dynamic>.from(e)))
                .toList() ??
            const [],
        totalLectures: (json['totalLectures'] as num?)?.toInt() ?? 0,
        completedLectures: (json['completedLectures'] as num?)?.toInt() ?? 0,
      );
}

/// Represents a Chapter / Unit within a Subject
class StudyChapter {
  final String id;
  final int chapterNumber;
  final String title;
  final String description;
  final String chapterUrl;
  final List<StudyLecture> lectures;
  final List<StudyResource> resources;
  final int totalLectures;
  final int completedLectures;

  const StudyChapter({
    required this.id,
    this.chapterNumber = 1,
    required this.title,
    this.description = '',
    this.chapterUrl = '',
    this.lectures = const [],
    this.resources = const [],
    this.totalLectures = 0,
    this.completedLectures = 0,
  });

  bool get isCompleted => totalLectures > 0 && completedLectures >= totalLectures;
  double get progressPercentage =>
      totalLectures > 0 ? (completedLectures / totalLectures).clamp(0.0, 1.0) : 0.0;

  StudyChapter copyWith({
    String? id,
    int? chapterNumber,
    String? title,
    String? description,
    String? chapterUrl,
    List<StudyLecture>? lectures,
    List<StudyResource>? resources,
    int? totalLectures,
    int? completedLectures,
  }) {
    return StudyChapter(
      id: id ?? this.id,
      chapterNumber: chapterNumber ?? this.chapterNumber,
      title: title ?? this.title,
      description: description ?? this.description,
      chapterUrl: chapterUrl ?? this.chapterUrl,
      lectures: lectures ?? this.lectures,
      resources: resources ?? this.resources,
      totalLectures: totalLectures ?? this.totalLectures,
      completedLectures: completedLectures ?? this.completedLectures,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'chapterNumber': chapterNumber,
        'title': title,
        'description': description,
        'chapterUrl': chapterUrl,
        'lectures': lectures.map((l) => l.toJson()).toList(),
        'resources': resources.map((r) => r.toJson()).toList(),
        'totalLectures': totalLectures,
        'completedLectures': completedLectures,
      };

  factory StudyChapter.fromJson(Map<String, dynamic> json) => StudyChapter(
        id: json['id']?.toString() ?? '',
        chapterNumber: (json['chapterNumber'] as num?)?.toInt() ?? 1,
        title: json['title']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        chapterUrl: json['chapterUrl']?.toString() ?? '',
        lectures: (json['lectures'] as List<dynamic>?)
                ?.map((e) => StudyLecture.fromJson(Map<String, dynamic>.from(e)))
                .toList() ??
            const [],
        resources: (json['resources'] as List<dynamic>?)
                ?.map((e) => StudyResource.fromJson(Map<String, dynamic>.from(e)))
                .toList() ??
            const [],
        totalLectures: (json['totalLectures'] as num?)?.toInt() ?? 0,
        completedLectures: (json['completedLectures'] as num?)?.toInt() ?? 0,
      );
}

/// Represents an individual Lecture video
class StudyLecture {
  final String id;
  final int lectureNumber;
  final String title;
  final String duration; // e.g. "1h 24m"
  final int durationSeconds;
  final String videoUrl; // Stream URL (.m3u8, .mp4, direct)
  final String? backupVideoUrl;
  final String thumbnail;
  final String date;
  final String teacher;
  final bool isLive;
  final bool isWatched;
  final int watchedSeconds;
  final Map<String, String> qualities; // '1080p': url, '720p': url, etc.

  const StudyLecture({
    required this.id,
    this.lectureNumber = 1,
    required this.title,
    this.duration = '',
    this.durationSeconds = 0,
    required this.videoUrl,
    this.backupVideoUrl,
    this.thumbnail = '',
    this.date = '',
    this.teacher = '',
    this.isLive = false,
    this.isWatched = false,
    this.watchedSeconds = 0,
    this.qualities = const {},
  });

  double get watchPercentage => durationSeconds > 0
      ? (watchedSeconds / durationSeconds).clamp(0.0, 1.0)
      : (isWatched ? 1.0 : 0.0);

  StudyLecture copyWith({
    String? id,
    int? lectureNumber,
    String? title,
    String? duration,
    int? durationSeconds,
    String? videoUrl,
    String? backupVideoUrl,
    String? thumbnail,
    String? date,
    String? teacher,
    bool? isLive,
    bool? isWatched,
    int? watchedSeconds,
    Map<String, String>? qualities,
  }) {
    return StudyLecture(
      id: id ?? this.id,
      lectureNumber: lectureNumber ?? this.lectureNumber,
      title: title ?? this.title,
      duration: duration ?? this.duration,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      videoUrl: videoUrl ?? this.videoUrl,
      backupVideoUrl: backupVideoUrl ?? this.backupVideoUrl,
      thumbnail: thumbnail ?? this.thumbnail,
      date: date ?? this.date,
      teacher: teacher ?? this.teacher,
      isLive: isLive ?? this.isLive,
      isWatched: isWatched ?? this.isWatched,
      watchedSeconds: watchedSeconds ?? this.watchedSeconds,
      qualities: qualities ?? this.qualities,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'lectureNumber': lectureNumber,
        'title': title,
        'duration': duration,
        'durationSeconds': durationSeconds,
        'videoUrl': videoUrl,
        'backupVideoUrl': backupVideoUrl,
        'thumbnail': thumbnail,
        'date': date,
        'teacher': teacher,
        'isLive': isLive,
        'isWatched': isWatched,
        'watchedSeconds': watchedSeconds,
        'qualities': qualities,
      };

  factory StudyLecture.fromJson(Map<String, dynamic> json) => StudyLecture(
        id: json['id']?.toString() ?? '',
        lectureNumber: (json['lectureNumber'] as num?)?.toInt() ?? 1,
        title: json['title']?.toString() ?? '',
        duration: json['duration']?.toString() ?? '',
        durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
        videoUrl: json['videoUrl']?.toString() ?? '',
        backupVideoUrl: json['backupVideoUrl']?.toString(),
        thumbnail: json['thumbnail']?.toString() ?? '',
        date: json['date']?.toString() ?? '',
        teacher: json['teacher']?.toString() ?? '',
        isLive: json['isLive'] == true,
        isWatched: json['isWatched'] == true,
        watchedSeconds: (json['watchedSeconds'] as num?)?.toInt() ?? 0,
        qualities: (json['qualities'] as Map<dynamic, dynamic>?)
                ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
            const {},
      );
}

/// Represents downloadable Study Material (Notes PDF, DPP, Solution PDF)
class StudyResource {
  final String id;
  final String title;
  final String type; // 'Notes', 'DPP', 'DPP Solution', 'Assignment', 'Test'
  final String pdfUrl;
  final String size;
  final String date;

  const StudyResource({
    required this.id,
    required this.title,
    this.type = 'Notes',
    required this.pdfUrl,
    this.size = '',
    this.date = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type,
        'pdfUrl': pdfUrl,
        'size': size,
        'date': date,
      };

  factory StudyResource.fromJson(Map<String, dynamic> json) => StudyResource(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        type: json['type']?.toString() ?? 'Notes',
        pdfUrl: json['pdfUrl']?.toString() ?? '',
        size: json['size']?.toString() ?? '',
        date: json['date']?.toString() ?? '',
      );
}

/// Tracking model for user watch progress
class StudyProgressRecord {
  final String lectureId;
  final String batchId;
  final String subjectId;
  final String chapterId;
  final String lectureTitle;
  final String batchTitle;
  final int watchedSeconds;
  final int totalSeconds;
  final bool isCompleted;
  final DateTime lastWatchedAt;

  const StudyProgressRecord({
    required this.lectureId,
    required this.batchId,
    required this.subjectId,
    required this.chapterId,
    required this.lectureTitle,
    required this.batchTitle,
    required this.watchedSeconds,
    required this.totalSeconds,
    required this.isCompleted,
    required this.lastWatchedAt,
  });

  double get percentage =>
      totalSeconds > 0 ? (watchedSeconds / totalSeconds).clamp(0.0, 1.0) : (isCompleted ? 1.0 : 0.0);

  Map<String, dynamic> toJson() => {
        'lectureId': lectureId,
        'batchId': batchId,
        'subjectId': subjectId,
        'chapterId': chapterId,
        'lectureTitle': lectureTitle,
        'batchTitle': batchTitle,
        'watchedSeconds': watchedSeconds,
        'totalSeconds': totalSeconds,
        'isCompleted': isCompleted,
        'lastWatchedAt': lastWatchedAt.toIso8601String(),
      };

  factory StudyProgressRecord.fromJson(Map<String, dynamic> json) => StudyProgressRecord(
        lectureId: json['lectureId']?.toString() ?? '',
        batchId: json['batchId']?.toString() ?? '',
        subjectId: json['subjectId']?.toString() ?? '',
        chapterId: json['chapterId']?.toString() ?? '',
        lectureTitle: json['lectureTitle']?.toString() ?? '',
        batchTitle: json['batchTitle']?.toString() ?? '',
        watchedSeconds: (json['watchedSeconds'] as num?)?.toInt() ?? 0,
        totalSeconds: (json['totalSeconds'] as num?)?.toInt() ?? 0,
        isCompleted: json['isCompleted'] == true,
        lastWatchedAt: json['lastWatchedAt'] != null
            ? DateTime.tryParse(json['lastWatchedAt'].toString()) ?? DateTime.now()
            : DateTime.now(),
      );
}

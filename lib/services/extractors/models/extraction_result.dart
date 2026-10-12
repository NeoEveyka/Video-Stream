import '../../../models/vegamovies_model.dart';

class ExtractionResult {
  final bool success;
  final String? extractedMp4Url;
  final Map<String, String>? qualities;
  final Map<String, String>? subtitles;
  final String? title;
  final String? thumbnailUrl;
  final String? category;
  final String? duration;
  final String? videoUploadDate;
  final String message;
  final Map<String, String>? headers;
  final bool needsProxy;
  final List<VegaSeason>? seasons;

  ExtractionResult({
    required this.success,
    this.extractedMp4Url,
    this.qualities,
    this.subtitles,
    this.title,
    this.thumbnailUrl,
    this.category,
    this.duration,
    this.videoUploadDate,
    this.message = '',
    this.headers,
    this.needsProxy = false,
    this.seasons,
  });

  ExtractionResult copyWith({
    bool? success,
    String? extractedMp4Url,
    Map<String, String>? qualities,
    Map<String, String>? subtitles,
    String? title,
    String? thumbnailUrl,
    String? category,
    String? duration,
    String? videoUploadDate,
    String? message,
    Map<String, String>? headers,
    bool? needsProxy,
    List<VegaSeason>? seasons,
  }) {
    return ExtractionResult(
      success: success ?? this.success,
      extractedMp4Url: extractedMp4Url ?? this.extractedMp4Url,
      qualities: qualities ?? this.qualities,
      subtitles: subtitles ?? this.subtitles,
      title: title ?? this.title,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      category: category ?? this.category,
      duration: duration ?? this.duration,
      videoUploadDate: videoUploadDate ?? this.videoUploadDate,
      message: message ?? this.message,
      headers: headers ?? this.headers,
      needsProxy: needsProxy ?? this.needsProxy,
      seasons: seasons ?? this.seasons,
    );
  }

  bool get hasDirectStream =>
      extractedMp4Url != null && extractedMp4Url!.isNotEmpty;
  bool get hasQualities => qualities != null && qualities!.isNotEmpty;
  bool get hasSubtitles => subtitles != null && subtitles!.isNotEmpty;
  bool get hasSeasons => seasons != null && seasons!.isNotEmpty;
}

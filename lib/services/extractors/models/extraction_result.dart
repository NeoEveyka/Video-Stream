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
  final List<ExtractedAudioTrack>? audioTracks;

  /// Same-host relay URL (server fetches the page and streams the bytes).
  /// Required for CDNs that bind their media token to the requesting IP, such
  /// as PimpBunny's `v-acctoken`.
  final String? relayUrl;

  /// Quality label -> relay URL map for the same-host relay.
  final Map<String, String>? relayQualities;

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
    this.audioTracks,
    this.relayUrl,
    this.relayQualities,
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
    List<ExtractedAudioTrack>? audioTracks,
    String? relayUrl,
    Map<String, String>? relayQualities,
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
      audioTracks: audioTracks ?? this.audioTracks,
      relayUrl: relayUrl ?? this.relayUrl,
      relayQualities: relayQualities ?? this.relayQualities,
    );
  }

  bool get hasDirectStream =>
      extractedMp4Url != null && extractedMp4Url!.isNotEmpty;
  bool get hasRelayStream => relayUrl != null && relayUrl!.isNotEmpty;
  bool get hasQualities => qualities != null && qualities!.isNotEmpty;
  bool get hasSubtitles => subtitles != null && subtitles!.isNotEmpty;
  bool get hasSeasons => seasons != null && seasons!.isNotEmpty;
  bool get hasAudioTracks => audioTracks != null && audioTracks!.isNotEmpty;
}

class ExtractedAudioTrack {
  final String label;
  final String language;
  final String url;
  final String? trackId;
  final bool isDefault;

  const ExtractedAudioTrack({
    required this.label,
    required this.language,
    required this.url,
    this.trackId,
    this.isDefault = false,
  });

  factory ExtractedAudioTrack.fromJson(Map<String, dynamic> json) => ExtractedAudioTrack(
        label: json['label']?.toString() ?? '',
        language: json['language']?.toString() ?? '',
        url: json['url']?.toString() ?? '',
        trackId: json['track_id']?.toString(),
        isDefault: json['default'] == true,
      );
}


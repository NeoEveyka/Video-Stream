/// Comprehensive string and media title formatting utilities for CNEVOZ
class StringUtils {
  /// Cleans raw movie/series torrent, rip, or stream filenames into a clean human-readable title.
  /// Example:
  ///   "Epic-First.Semester.2026.1080p.HEVC.DS4K.WEB-DL.Hindi.5.1-Telugu.5.1.ESub.x265-HDHub4u.Ms.mkv"
  ///   -> "Epic First Semester"
  ///
  ///   "Stranger.Things.S04E01.1080p.NF.WEB-DL.DDP5.1.Atmos.x264.mkv"
  ///   -> "Stranger Things • S04E01"
  static String cleanMediaTitle(String? rawTitle) {
    if (rawTitle == null || rawTitle.trim().isEmpty) {
      return "Streaming Video";
    }

    String title = rawTitle.trim();

    // 0. URL decode if percent-encoded (e.g. %20, %2E)
    try {
      if (title.contains('%')) {
        title = Uri.decodeComponent(title);
      }
    } catch (_) {}

    // 1. Strip file extensions (.mkv, .mp4, .webm, .avi, .ts, .m3u8, .mov, etc.)
    title = title.replaceAll(
      RegExp(r'\.(mkv|mp4|webm|avi|ts|m3u8|mov|flv|wmv|m4v|3gp|mp3|aac|m4a|part|tmp)$', caseSensitive: false),
      '',
    );

    // 2. Handle HotPic / KamaBaba special format (e.g. 0-video-2026-03-01)
    if (RegExp(r'^\d+[-_]video[-_]', caseSensitive: false).hasMatch(title)) {
      final clean = title.replaceAll(RegExp(r'^\d+[-_]video[-_]', caseSensitive: false), '').replaceAll(RegExp(r'[-_]'), ' ').trim();
      if (clean.isNotEmpty) {
        return _capitalizeWords(clean);
      }
    }

    // 3. Extract Season & Episode info if present before cutting
    String? seasonEpisodeInfo;
    final seMatch = RegExp(
      r'\b(S\d{1,2}(?:\s*[-._]?\s*E\d{1,3})?|Season\s*\d+(?:\s*Episode\s*\d+)?|EP?\d{1,3})\b',
      caseSensitive: false,
    ).firstMatch(title);

    if (seMatch != null) {
      final rawSe = seMatch.group(1)!;
      // Normalize S01E02 or Season 1
      seasonEpisodeInfo = rawSe.toUpperCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    }

    // 4. Cut off at the first occurrence of release/rip markers or years
    // Look for technical tags: resolutions, years, codecs, sources, audios, release sites
    final cutoffPattern = RegExp(
      r'[\s._\-](?:(?:19|20)\d{2}|4k|2160p|1080p|720p|480p|360p|240p|ds4k|uhd|fhd|hd|sd|hevc|x265|x264|h265|h264|avc|10bit|8bit|remux|hdr10\+?|hdr|web[\-_.]?dl|web[\-_.]?rip|bluray|blu[\-_.]?ray|brrip|bdrip|hdrip|dvdrip|hdtv|camrip|predvd|hdcam|dvd|hindi|telugu|tamil|english|kannada|malayalam|bengali|marathi|punjabi|gujarati|dual[\-_.]?audio|multi[\-_.]?audio|org[\-_.]?audio|dubbed|esub|subs?|5\.1|7\.1|2\.0|aac\d*|ac3|ddp?5?\.?1?|dts|atmos|hdhub4u|vegamovies|bolly4u|katmoviehd|1tamilmv|filmyzilla|moviesmod|topmovies|hubdrive|mkvking|cinevood|desiremovies|world4ufree|9xmovies)[\s._\-]',
      caseSensitive: false,
    );

    final match = cutoffPattern.firstMatch(" $title ");
    if (match != null && match.start > 0) {
      // Extract prefix before the cutoff
      final prefix = (" $title ").substring(0, match.start).trim();
      if (prefix.length >= 2) {
        title = prefix;
      }
    }

    // 5. Strip bracketed / parenthesized metadata
    title = title.replaceAll(RegExp(r'\[.*?\]'), ' ');
    title = title.replaceAll(RegExp(r'\((?!(?:19|20)\d{2}\)).*?\)', caseSensitive: false), ' ');

    // 6. Remove known standalone noise keywords & release site names if still present
    final noiseRegex = RegExp(
      r'\b(DS4K|4K\s*UHD|4K|2160p|1080p|720p|480p|360p|240p|FHD|UHD|HD|WEB-?DL|WEBRip|HDRip|BluRay|BRRip|DVDRip|HDTC|CAMRip|PreDVD|HDCAM|DVD|BDRip|Rip|10-?Bit|8-?Bit|HEVC|H\.?264|H\.?265|x264|x265|AVC|AAC\d*|AC3|DDP5\.1|DD5\.1|DTS|HDR10\+?|HDR|Dolby\s*Vision|DV|60FPS|Remux|Dual\s*Audio|Multi\s*Audio|Hindi\s*Dubbed|Hindi\s*Studio\s*Dub|Hindi\s*Org|Org\s*Audio|ESub|English|Hindi|Tamil|Telugu|Kannada|Malayalam|HDHub4u|VegaMovies|KatMovieHD|MoviesMod|Filmyzilla|HubDrive|1TamilMV|Ms|Ag|In|Cc|Org|To|Lat)\b',
      caseSensitive: false,
    );
    title = title.replaceAll(noiseRegex, ' ');

    // 7. Replace dots (.), underscores (_), hyphens (-) and special characters with spaces
    title = title.replaceAll(RegExp(r'[\._\-+]+'), ' ');

    // 8. Normalize multiple spaces into single space
    title = title.replaceAll(RegExp(r'\s+'), ' ').trim();

    // 9. If empty fallback
    if (title.isEmpty) {
      title = rawTitle.trim();
      title = title.replaceAll(RegExp(r'\.(mkv|mp4|webm|avi|ts|mov)$', caseSensitive: false), '');
      title = title.replaceAll(RegExp(r'[\._\-]+'), ' ').trim();
    }

    // 10. Format words (Capitalize first letter of each word)
    title = _capitalizeWords(title);

    // 11. Attach Season / Episode Info if present and not already in title
    if (seasonEpisodeInfo != null && !title.toUpperCase().contains(seasonEpisodeInfo)) {
      title = "$title • $seasonEpisodeInfo";
    }

    return title;
  }

  /// Capitalizes the first letter of each word in a string
  static String _capitalizeWords(String str) {
    if (str.isEmpty) return str;
    return str.split(' ').map((word) {
      if (word.isEmpty) return word;
      if (word.length == 1) return word.toUpperCase();
      // Keep acronyms like 4K, HD, PW, TV, etc. uppercase
      if (word == word.toUpperCase() && word.length <= 3) return word;
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');
  }
}

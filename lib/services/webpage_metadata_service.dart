import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../utils/constants.dart';
import 'extractors/models/extraction_result.dart';

/// Universal Webpage & OpenGraph Metadata Extractor
/// Extracts title, cover thumbnail, description, category, and direct video streams
/// for YouTube, Vimeo, Dailymotion, Twitter/X, Instagram, TikTok, and any web URL.
class WebpageMetadataService {
  /// Extract YouTube Video ID from any format: watch, shorts, live, embed, youtu.be
  static String? extractYouTubeVideoId(String url) {
    final clean = url.trim();
    if (clean.isEmpty) return null;
    final regExp = RegExp(
      r'(?:youtube\.com\/(?:watch\?.*?v=|shorts\/|live\/|embed\/|v\/)|youtu\.be\/)([a-zA-Z0-9_-]{11})',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(clean);
    if (match != null && match.group(1) != null) {
      return match.group(1);
    }
    final regExp2 = RegExp(
      r'(?:youtube\.com\/(?:[^\/\n\s]+\/\S+\/|(?:v|e(?:mbed)?)\/|\S*?[?&]v=)|youtu\.be\/)([a-zA-Z0-9_-]{11})',
      caseSensitive: false,
    );
    final match2 = regExp2.firstMatch(clean);
    if (match2 != null && match2.group(1) != null) {
      return match2.group(1);
    }
    final viMatch = RegExp(r'\/vi\/([a-zA-Z0-9_-]{11})', caseSensitive: false).firstMatch(clean);
    if (viMatch != null && viMatch.group(1) != null) {
      return viMatch.group(1);
    }
    return null;
  }

  /// Get 100% reliable permanent thumbnail for YouTube (including Shorts)
  static String getYouTubeThumbnail(String url) {
    final id = extractYouTubeVideoId(url);
    if (id != null && id.isNotEmpty) {
      return 'https://img.youtube.com/vi/$id/hqdefault.jpg';
    }
    return '';
  }

  /// Unescape HTML entities like &amp;, &quot;, &#39;
  static String unescapeHtml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&#8217;', "'")
        .replaceAll('&#8216;', "'")
        .replaceAll('&#8220;', '"')
        .replaceAll('&#8221;', '"')
        .replaceAll('\uFFFD', "'")
        .replaceAll('\u200b', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Extract slug-based fallback title
  static String extractTitleFromUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final lastPart = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : uri.host;
      final cleanPart = lastPart.replaceAll(RegExp(r'[-_]'), ' ').replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '').trim();
      return cleanPart.isNotEmpty ? cleanPart : "Web Video";
    } catch (_) {
      return "Web Video";
    }
  }

  /// Fast oEmbed & metadata resolution for YouTube
  static Future<ExtractionResult?> extractYouTubeMetadata(String url) async {
    final clean = url.trim();
    if (!clean.contains('youtube.com') && !clean.contains('youtu.be')) return null;

    final ytThumb = getYouTubeThumbnail(clean);
    final ytId = extractYouTubeVideoId(clean);
    String ytTitle = "YouTube Video";
    String ytAuthor = "";

    final canonicalUrl = ytId != null ? "https://www.youtube.com/watch?v=$ytId" : clean;
    try {
      final oembedUri = Uri.parse("https://www.youtube.com/oembed?url=${Uri.encodeComponent(canonicalUrl)}&format=json");
      final oembedRes = await http.get(oembedUri).timeout(const Duration(seconds: 4));
      if (oembedRes.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(oembedRes.body);
        if (data['title'] != null && data['title'].toString().trim().isNotEmpty) {
          ytTitle = unescapeHtml(data['title'].toString().trim());
        }
        if (data['author_name'] != null) {
          ytAuthor = unescapeHtml(data['author_name'].toString().trim());
        }
      } else {
        // Fallback to noembed
        final noembedUri = Uri.parse("https://noembed.com/embed?url=${Uri.encodeComponent(canonicalUrl)}");
        final noembedRes = await http.get(noembedUri).timeout(const Duration(seconds: 4));
        if (noembedRes.statusCode == 200) {
          final Map<String, dynamic> data = jsonDecode(noembedRes.body);
          if (data['title'] != null && data['title'].toString().trim().isNotEmpty) {
            ytTitle = unescapeHtml(data['title'].toString().trim());
          }
          if (data['author_name'] != null) {
            ytAuthor = unescapeHtml(data['author_name'].toString().trim());
          }
        }
      }
    } catch (_) {}

    final bool isShorts = clean.toLowerCase().contains('/shorts/');
    return ExtractionResult(
      success: true,
      extractedMp4Url: clean,
      title: ytTitle,
      thumbnailUrl: ytThumb,
      category: isShorts ? "Shorts" : "YouTube",
      message: ytAuthor.isNotEmpty ? "YouTube video by $ytAuthor" : "YouTube video resolved",
    );
  }

  /// Fast oEmbed resolution for Vimeo
  static Future<ExtractionResult?> extractVimeoMetadata(String url) async {
    final clean = url.trim();
    if (!clean.contains('vimeo.com')) return null;

    String vimeoTitle = extractTitleFromUrl(clean);
    String vimeoThumb = "";
    String? vimeoDuration;
    try {
      final oembedUri = Uri.parse("https://vimeo.com/api/oembed.json?url=${Uri.encodeComponent(clean)}");
      final oembedRes = await http.get(oembedUri).timeout(const Duration(seconds: 4));
      if (oembedRes.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(oembedRes.body);
        if (data['title'] != null && data['title'].toString().trim().isNotEmpty) {
          vimeoTitle = unescapeHtml(data['title'].toString().trim());
        }
        if (data['thumbnail_url'] != null) {
          vimeoThumb = data['thumbnail_url'].toString().trim();
        }
        if (data['duration'] != null) {
          final secs = int.tryParse(data['duration'].toString()) ?? 0;
          if (secs > 0) {
            final m = secs ~/ 60;
            final s = secs % 60;
            vimeoDuration = "$m:${s.toString().padLeft(2, '0')}";
          }
        }
      }
    } catch (_) {}

    if (vimeoThumb.isNotEmpty || (vimeoTitle.isNotEmpty && vimeoTitle != "Web Video")) {
      return ExtractionResult(
        success: true,
        extractedMp4Url: clean,
        title: vimeoTitle,
        thumbnailUrl: vimeoThumb,
        category: "Vimeo",
        duration: vimeoDuration,
        message: "Vimeo video metadata extracted ⚡",
      );
    }
    return null;
  }

  /// Fast oEmbed resolution for Dailymotion
  static Future<ExtractionResult?> extractDailymotionMetadata(String url) async {
    final clean = url.trim();
    if (!clean.contains('dailymotion.com') && !clean.contains('dai.ly')) return null;

    String dmTitle = extractTitleFromUrl(clean);
    String dmThumb = "";
    try {
      final oembedUri = Uri.parse("https://www.dailymotion.com/services/oembed?url=${Uri.encodeComponent(clean)}");
      final oembedRes = await http.get(oembedUri).timeout(const Duration(seconds: 4));
      if (oembedRes.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(oembedRes.body);
        if (data['title'] != null && data['title'].toString().trim().isNotEmpty) {
          dmTitle = unescapeHtml(data['title'].toString().trim());
        }
        if (data['thumbnail_url'] != null) {
          dmThumb = data['thumbnail_url'].toString().trim();
        }
      }
    } catch (_) {}

    if (dmThumb.isNotEmpty || (dmTitle.isNotEmpty && dmTitle != "Web Video")) {
      return ExtractionResult(
        success: true,
        extractedMp4Url: clean,
        title: dmTitle,
        thumbnailUrl: dmThumb,
        category: "Dailymotion",
        message: "Dailymotion video metadata extracted ⚡",
      );
    }
    return null;
  }

  /// Universal OpenGraph, Twitter Cards, HTML <title>, and Schema.org metadata extractor
  static Future<ExtractionResult?> extractMetadata(String rawUrl) async {
    final clean = rawUrl.trim();
    if (clean.isEmpty) return null;

    // 1. YouTube specialized fast-path
    if (clean.contains('youtube.com') || clean.contains('youtu.be')) {
      final ytResult = await extractYouTubeMetadata(clean);
      if (ytResult != null) return ytResult;
    }

    // 2. Vimeo specialized fast-path
    if (clean.contains('vimeo.com')) {
      final vimResult = await extractVimeoMetadata(clean);
      if (vimResult != null) return vimResult;
    }

    // 3. Dailymotion specialized fast-path
    if (clean.contains('dailymotion.com') || clean.contains('dai.ly')) {
      final dmResult = await extractDailymotionMetadata(clean);
      if (dmResult != null) return dmResult;
    }

    // 4. Universal HTML Webpage Fetch (Direct + Cloudflare Worker Proxy Fallback)
    String htmlBody = "";
    final headers = {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
      'Accept-Language': 'en-US,en;q=0.9',
    };

    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 4);
      final request = await client.getUrl(Uri.parse(clean));
      headers.forEach((k, v) => request.headers.set(k, v));
      final response = await request.close().timeout(const Duration(seconds: 4));
      if (response.statusCode == 200 || response.statusCode == 206) {
        final bytes = <int>[];
        await for (final chunk in response) {
          bytes.addAll(chunk);
          if (bytes.length >= 200000) break;
        }
        htmlBody = utf8.decode(bytes, allowMalformed: true);
      }
    } catch (e) {
      debugPrint("Direct webpage fetch note: $e");
    }

    // Fallback to Cloudflare Worker proxy if direct fetch was blocked (e.g. CORS, Cloudflare, 403)
    if (htmlBody.isEmpty) {
      try {
        final proxyUrl = "${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(clean)}";
        final proxyRes = await http.get(Uri.parse(proxyUrl), headers: headers).timeout(const Duration(seconds: 6));
        if (proxyRes.statusCode == 200) {
          htmlBody = proxyRes.body;
        }
      } catch (e) {
        debugPrint("Proxy webpage fetch note: $e");
      }
    }

    if (htmlBody.isEmpty) return null;

    // A. Extract Title
    String? title;
    final ogTitleMatch = RegExp(
      r'<meta\s+[^>]*?(?:property|name)=["\x27](?:og:title|twitter:title)["\x27][^>]*?content=["\x27]([^"\x27]+)["\x27]',
      caseSensitive: false,
    ).firstMatch(htmlBody) ?? RegExp(
      r'<meta\s+[^>]*?content=["\x27]([^"\x27]+)["\x27][^>]*?(?:property|name)=["\x27](?:og:title|twitter:title)["\x27]',
      caseSensitive: false,
    ).firstMatch(htmlBody);

    if (ogTitleMatch != null && ogTitleMatch.group(1) != null && ogTitleMatch.group(1)!.trim().isNotEmpty) {
      title = unescapeHtml(ogTitleMatch.group(1)!.trim());
    } else {
      final titleTag = RegExp(r'<title[^>]*>(.*?)</title>', caseSensitive: false, dotAll: true).firstMatch(htmlBody);
      if (titleTag != null && titleTag.group(1) != null && titleTag.group(1)!.trim().isNotEmpty) {
        title = unescapeHtml(titleTag.group(1)!.trim());
      }
    }

    // B. Extract Thumbnail / Image
    String? thumbnail;
    final ogImgMatch = RegExp(
      r'<meta\s+[^>]*?(?:property|name)=["\x27](?:og:image|og:image:secure_url|twitter:image|twitter:image:src)["\x27][^>]*?content=["\x27]([^"\x27]+)["\x27]',
      caseSensitive: false,
    ).firstMatch(htmlBody) ?? RegExp(
      r'<meta\s+[^>]*?content=["\x27]([^"\x27]+)["\x27][^>]*?(?:property|name)=["\x27](?:og:image|og:image:secure_url|twitter:image|twitter:image:src)["\x27]',
      caseSensitive: false,
    ).firstMatch(htmlBody);

    if (ogImgMatch != null && ogImgMatch.group(1) != null && ogImgMatch.group(1)!.trim().isNotEmpty) {
      thumbnail = ogImgMatch.group(1)!.trim();
    } else {
      final linkImg = RegExp(r'<link\s+[^>]*?rel=["\x27](?:image_src|shortcut icon|icon)["\x27][^>]*?href=["\x27]([^"\x27]+)["\x27]', caseSensitive: false).firstMatch(htmlBody);
      if (linkImg != null && linkImg.group(1) != null && linkImg.group(1)!.trim().isNotEmpty) {
        thumbnail = linkImg.group(1)!.trim();
      }
    }

    // Resolve relative thumbnail URL
    if (thumbnail != null && thumbnail.isNotEmpty && !thumbnail.startsWith('http://') && !thumbnail.startsWith('https://')) {
      try {
        thumbnail = Uri.parse(clean).resolve(thumbnail).toString();
      } catch (_) {}
    }

    // C. Extract Embedded Video Stream (if available directly on page)
    String? videoUrl;
    final ogVideoMatch = RegExp(
      r'<meta\s+[^>]*?(?:property|name)=["\x27](?:og:video|og:video:url|og:video:secure_url)["\x27][^>]*?content=["\x27]([^"\x27]+)["\x27]',
      caseSensitive: false,
    ).firstMatch(htmlBody);
    if (ogVideoMatch != null && ogVideoMatch.group(1) != null) {
      final rawVid = ogVideoMatch.group(1)!.trim();
      if (rawVid.contains('.mp4') || rawVid.contains('.m3u8') || rawVid.contains('.webm')) {
        videoUrl = rawVid;
      }
    }

    if (videoUrl == null) {
      final videoTag = RegExp(r'<video[^>]+src=["\x27]([^"\x27]+\.(?:mp4|m3u8|webm)[^"\x27]*)["\x27]', caseSensitive: false).firstMatch(htmlBody);
      if (videoTag != null && videoTag.group(1) != null) {
        videoUrl = videoTag.group(1)!.trim();
        if (!videoUrl.startsWith('http://') && !videoUrl.startsWith('https://')) {
          try {
            videoUrl = Uri.parse(clean).resolve(videoUrl).toString();
          } catch (_) {}
        }
      }
    }

    // D. Check Schema.org JSON-LD
    if (title == null || thumbnail == null) {
      try {
        final jsonLdMatches = RegExp(r'<script[^>]+type=["\x27]application\/ld\+json["\x27][^>]*>(.*?)<\/script>', caseSensitive: false, dotAll: true).allMatches(htmlBody);
        for (final m in jsonLdMatches) {
          final jsonText = m.group(1)?.trim();
          if (jsonText != null && jsonText.isNotEmpty) {
            try {
              final parsed = jsonDecode(jsonText);
              if (parsed is Map) {
                if (title == null && parsed['name'] != null) {
                  title = unescapeHtml(parsed['name'].toString().trim());
                }
                if (thumbnail == null && parsed['thumbnailUrl'] != null) {
                  thumbnail = parsed['thumbnailUrl'].toString().trim();
                } else if (thumbnail == null && parsed['image'] is String) {
                  thumbnail = parsed['image'].toString().trim();
                }
                if (videoUrl == null && parsed['contentUrl'] != null) {
                  final cu = parsed['contentUrl'].toString().trim();
                  if (cu.contains('.mp4') || cu.contains('.m3u8')) videoUrl = cu;
                }
              }
            } catch (_) {}
          }
        }
      } catch (_) {}
    }

    final hasContent = (title != null && title.isNotEmpty) || (thumbnail != null && thumbnail.isNotEmpty) || videoUrl != null;
    if (!hasContent) return null;

    return ExtractionResult(
      success: true,
      extractedMp4Url: videoUrl,
      title: title ?? extractTitleFromUrl(clean),
      thumbnailUrl: thumbnail ?? '',
      message: videoUrl != null
          ? "⚡ Video stream & metadata extracted from webpage!"
          : "Webpage metadata extracted! Ready to save & play in Web Player.",
    );
  }
}


import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/vegamovies_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../utils/constants.dart';
import 'hd_movies_service.dart';
import 'plugin_service.dart';

/// Central Core Service for VegaMovies Scraping, Search, Detail & Fast-DL 10Gbps Stream Resolution
class VegaMoviesService {
  static final VegaMoviesService instance = VegaMoviesService._internal();
  VegaMoviesService._internal();

  static const String pluginId = 'in.stream.vegamovies';
  static const String defaultBaseUrl = 'https://vegamoviess.actor';

  /// Primary known active mirrors
  static const List<String> fallbackBaseUrls = [
    'https://vegamoviess.actor',
    'https://vegamoviess.nl',
    'https://vegamoviess.io',
    'https://vegamovies.is',
    'https://vegamovies.ph',
  ];

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
    'Referer': 'https://vegamoviess.actor/',
  };

  /// Active Base URL
  String _activeBaseUrl = defaultBaseUrl;

  /// Check whether VegaMovies plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => p.id == pluginId && p.isInstalled);
  }

  /// Helper to get a working image URL
  static String getDisplayPosterUrl(String? posterUrl) {
    if (posterUrl == null || posterUrl.trim().isEmpty) return '';
    var clean = posterUrl.trim();
    if (!clean.startsWith('http')) {
      if (clean.startsWith('//')) {
        clean = 'https:$clean';
      } else if (clean.startsWith('/')) {
        clean = '$defaultBaseUrl$clean';
      } else {
        clean = '$defaultBaseUrl/$clean';
      }
    }
    return clean;
  }

  /// Direct HTML fetcher with automatic Cloudflare Worker proxy fallback
  Future<String> _fetchHtml(String targetUrl, {int timeoutSec = 8, String? referer}) async {
    try {
      final directUri = Uri.parse(targetUrl);
      final res = await http
          .get(directUri, headers: {
            ...requestHeaders,
            'Referer': referer ?? '${directUri.scheme}://${directUri.host}/',
          })
          .timeout(Duration(seconds: timeoutSec));

      if (res.statusCode == 200 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (e) {
      debugPrint("VegaMovies _fetchHtml direct error ($targetUrl): $e");
    }

    try {
      final ref = referer ?? targetUrl;
      final cfUrl =
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(targetUrl)}&referer=${Uri.encodeComponent(ref)}';
      final res = await http.get(Uri.parse(cfUrl)).timeout(Duration(seconds: timeoutSec));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (e) {
      debugPrint("VegaMovies _fetchHtml CF fallback error ($targetUrl): $e");
    }

    return '';
  }

  // ── 1. MOVIE CATALOG & LISTING ─────────────────────────────────────────────

  /// Fetches movies list with pagination and category filtering matching vegamoviess.actor
  Future<List<VegaMovieItem>> fetchMovies({
    int page = 1,
    String category = 'All',
  }) async {
    String endpointPath;

    switch (category.toLowerCase()) {
      case 'bollywood':
        endpointPath = page == 1
            ? '/bollywood-movies/'
            : '/bollywood-movies/page/$page/';
        break;
      case 'hollywood':
        endpointPath = page == 1
            ? '/hollywood-movies/'
            : '/hollywood-movies/page/$page/';
        break;
      case 'dual audio':
      case 'dual-audio':
        endpointPath = page == 1
            ? '/dual-audio-hindi-english-movies/'
            : '/dual-audio-hindi-english-movies/page/$page/';
        break;
      case 'web series':
      case 'tv shows':
      case 'series':
        endpointPath = page == 1
            ? '/tv-shows/'
            : '/tv-shows/page/$page/';
        break;
      case 'south hindi':
      case 'south':
        endpointPath = page == 1
            ? '/dual-audio-hindi-english-movies/south-indian-dubbed-movies-download/'
            : '/dual-audio-hindi-english-movies/south-indian-dubbed-movies-download/page/$page/';
        break;
      case '1080p fhd':
      case '1080p':
        endpointPath = page == 1
            ? '/bollywood-movies/1080p-bollywood-movies-dvdrip-brrip/'
            : '/bollywood-movies/1080p-bollywood-movies-dvdrip-brrip/page/$page/';
        break;
      case '720p hd':
      case '720p':
        endpointPath = page == 1
            ? '/bollywood-movies/720p-bollywood-movies-dvdrip-brrip/'
            : '/bollywood-movies/720p-bollywood-movies-dvdrip-brrip/page/$page/';
        break;
      case '300mb movies':
      case '300mb':
        endpointPath = page == 1
            ? '/dual-audio-hindi-english-movies/dual-audio-hindi-english-movies-300mb/'
            : '/dual-audio-hindi-english-movies/dual-audio-hindi-english-movies-300mb/page/$page/';
        break;
      case 'action':
        endpointPath = page == 1 ? '/action/' : '/action/page/$page/';
        break;
      case 'comedy':
        endpointPath = page == 1 ? '/comedy/' : '/comedy/page/$page/';
        break;
      case 'drama':
        endpointPath = page == 1 ? '/drama/' : '/drama/page/$page/';
        break;
      case 'horror':
        endpointPath = page == 1 ? '/horror/' : '/horror/page/$page/';
        break;
      case 'thriller':
        endpointPath = page == 1 ? '/thriller/' : '/thriller/page/$page/';
        break;
      case 'animation':
        endpointPath = page == 1 ? '/animation/' : '/animation/page/$page/';
        break;
      case 'telugu':
        endpointPath = page == 1 ? '/telugu-movies-free-download/' : '/telugu-movies-free-download/page/$page/';
        break;
      case 'tamil':
        endpointPath = page == 1 ? '/tamil-movies/' : '/tamil-movies/page/$page/';
        break;
      default:
        endpointPath = page == 1 ? '/' : '/page/$page/';
        break;
    }

    final candidateBases = [
      _activeBaseUrl,
      ...fallbackBaseUrls.where((b) => b != _activeBaseUrl),
    ];

    for (final base in candidateBases) {
      try {
        final targetUrl = '$base$endpointPath';
        final html = await _fetchHtml(targetUrl, timeoutSec: 6);

        if (html.isNotEmpty) {
          final items = _parseMovieCards(html, defaultCategory: category, currentBaseUrl: base);
          if (items.isNotEmpty) {
            _activeBaseUrl = base;
            return items;
          }
        }
      } catch (e) {
        debugPrint("VegaMovies fetchMovies ($base) error: $e");
      }
    }

    return [];
  }

  // ── 2. SEARCH MOVIES ───────────────────────────────────────────────────────

  /// Searches VegaMovies by keyword with WordPress search & DLE fallback
  Future<List<VegaMovieItem>> searchMovies(
    String query, {
    int page = 1,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    final candidateBases = [
      _activeBaseUrl,
      ...fallbackBaseUrls.where((b) => b != _activeBaseUrl),
    ];

    for (final base in candidateBases) {
      try {
        // 1. WordPress search
        final wpSearchUrl = page == 1
            ? '$base/?s=${Uri.encodeComponent(cleanQuery)}'
            : '$base/page/$page/?s=${Uri.encodeComponent(cleanQuery)}';

        final html = await _fetchHtml(wpSearchUrl, timeoutSec: 6);
        if (html.isNotEmpty) {
          final items = _parseMovieCards(html, defaultCategory: 'Search', currentBaseUrl: base);
          if (items.isNotEmpty) {
            _activeBaseUrl = base;
            return items;
          }
        }

        // 2. DLE fallback
        final dleSearchUrl =
            '$base/index.php?do=search&subaction=search&story=${Uri.encodeComponent(cleanQuery)}';
        final dleHtml = await _fetchHtml(dleSearchUrl, timeoutSec: 6);
        if (dleHtml.isNotEmpty) {
          final items = _parseMovieCards(dleHtml, defaultCategory: 'Search', currentBaseUrl: base);
          if (items.isNotEmpty) {
            _activeBaseUrl = base;
            return items;
          }
        }
      } catch (e) {
        debugPrint("VegaMovies searchMovies ($base) error: $e");
      }
    }

    return [];
  }

  // ── 3. PARSE HTML CARDS ───────────────────────────────────────────────────

  List<VegaMovieItem> _parseMovieCards(
    String htmlBody, {
    String defaultCategory = 'Movie',
    String currentBaseUrl = defaultBaseUrl,
  }) {
    final List<VegaMovieItem> items = [];
    final Set<String> seenUrls = {};
    final document = html_parser.parse(htmlBody);

    var articles = document.querySelectorAll('article.post-item');
    if (articles.isEmpty) {
      articles = document.querySelectorAll('article');
    }
    if (articles.isEmpty) {
      articles = document.querySelectorAll('.post-item-wrap');
    }

    for (final article in articles) {
      final linkElem = article.querySelector('a.blog-img') ??
          article.querySelector('.post-title a') ??
          article.querySelector('h2.entry-title a') ??
          article.querySelector('a[href*=".html"]') ??
          article.querySelector('a');
      if (linkElem == null) continue;

      var movieUrl = linkElem.attributes['href']?.trim() ?? '';
      if (movieUrl.isEmpty || movieUrl == '#' || movieUrl.contains('javascript:')) continue;
      if (!movieUrl.startsWith('http')) {
        movieUrl = '$currentBaseUrl$movieUrl';
      }

      if (seenUrls.contains(movieUrl)) continue;
      seenUrls.add(movieUrl);

      // Title
      var rawTitle = article.querySelector('.post-title a')?.text.trim() ??
          article.querySelector('h2.entry-title a')?.text.trim() ??
          article.querySelector('h2 a')?.text.trim() ??
          article.querySelector('h3 a')?.text.trim() ??
          linkElem.attributes['title']?.trim() ??
          '';
      if (rawTitle.isEmpty) {
        rawTitle = article.querySelector('img')?.attributes['alt']?.trim() ?? 'Untitled Movie';
      }

      final title = _cleanHtmlEntities(rawTitle);

      // Poster Image
      final imgElem = article.querySelector('img.blog-picture') ??
          article.querySelector('img');
      var poster = imgElem?.attributes['data-src'] ??
          imgElem?.attributes['src'] ??
          '';
      if (poster.isNotEmpty && !poster.startsWith('http')) {
        if (poster.startsWith('//')) {
          poster = 'https:$poster';
        } else if (poster.startsWith('/')) {
          poster = '$currentBaseUrl$poster';
        } else {
          poster = '$currentBaseUrl/$poster';
        }
      }

      // Date
      final dateText = article.querySelector('.date-time span')?.text.trim() ??
          article.querySelector('.post-date')?.text.trim() ??
          '';

      final postId = linkElem.attributes['data-post-id'] ??
          movieUrl.hashCode.abs().toString();

      items.add(VegaMovieItem(
        id: 'vm_$postId',
        title: title,
        url: movieUrl,
        posterUrl: poster,
        date: dateText,
        category: defaultCategory,
      ));
    }

    return items;
  }

  // ── 4. MOVIE & SERIES DETAIL & RESOLUTION ─────────────────────────────────

  /// Fetches rich movie detail page: synopsis, IMDb score, screenshots, and download/streaming links per quality
  Future<VegaMovieDetail?> fetchMovieDetail(VegaMovieItem movie) async {
    try {
      String htmlBody = await _fetchHtml(movie.url, timeoutSec: 8);

      if (htmlBody.isEmpty) {
        final uri = Uri.parse(movie.url);
        for (final base in fallbackBaseUrls) {
          if (base == _activeBaseUrl) continue;
          final altUrl = '$base${uri.path}';
          htmlBody = await _fetchHtml(altUrl, timeoutSec: 6);
          if (htmlBody.isNotEmpty) break;
        }
      }

      if (htmlBody.isEmpty) {
        return VegaMovieDetail(movie: movie);
      }

      final document = html_parser.parse(htmlBody);
      final entryContent = document.querySelector('.entry-content') ??
          document.querySelector('#main-content') ??
          document.body;

      final text = entryContent?.text ?? '';

      // 1. IMDb Rating
      String imdb = '';
      final imdbMatch = RegExp(
        r'IMDb Rating:?[\s\-]*([0-9.]+)(?:/[0-9.]+)?',
        caseSensitive: false,
      ).firstMatch(text);
      if (imdbMatch != null) {
        imdb = imdbMatch.group(1) ?? '';
      }

      // 2. Release Year
      String year = '';
      final yearMatch = RegExp(
        r'Release Year:?\s*(\d{4})',
        caseSensitive: false,
      ).firstMatch(text);
      if (yearMatch != null) {
        year = yearMatch.group(1) ?? '';
      } else {
        final titleYear = RegExp(r'\b(19\d\d|20\d\d)\b').firstMatch(movie.title);
        if (titleYear != null) year = titleYear.group(1) ?? '';
      }

      // 3. Language
      String lang = 'Hindi / Dual Audio';
      final langMatch = RegExp(
        r'Language:?\s*([^\n\r]+)',
        caseSensitive: false,
      ).firstMatch(text);
      if (langMatch != null) {
        lang = langMatch.group(1)?.replaceAll(RegExp(r'👉|•'), '').trim() ?? lang;
      }

      // 4. Runtime
      String runtime = '';
      final runtimeMatch = RegExp(
        r'Runtime\s*:?\s*([^\n\r]+)',
        caseSensitive: false,
      ).firstMatch(text);
      if (runtimeMatch != null) {
        runtime = runtimeMatch.group(1)?.replaceAll(RegExp(r'👉|•'), '').trim() ?? '';
      }

      // 5. Genres
      List<String> genres = [];
      final genreMatch = RegExp(
        r'Genres?:?\s*([^\n\r]+)',
        caseSensitive: false,
      ).firstMatch(text);
      if (genreMatch != null) {
        genres = (genreMatch.group(1) ?? '')
            .split(',')
            .map((g) => g.replaceAll(RegExp(r'👉|•'), '').trim())
            .where((g) => g.isNotEmpty)
            .toList();
      }

      // 6. Synopsis / Plot
      String synopsis = '';
      for (final el in document.querySelectorAll('h3, h4, p, strong, span')) {
        final t = el.text.toLowerCase();
        if (t.contains('synopsis') || t.contains('plot') || t.contains('storyline')) {
          final nextElem = el.parent?.nextElementSibling ?? el.nextElementSibling;
          if (nextElem != null && nextElem.text.trim().length > 20) {
            synopsis = nextElem.text.trim();
            break;
          }
        }
      }
      if (synopsis.isEmpty) {
        final plotMatch = RegExp(
          r'(?:SYNOPSIS/PLOT:|Plot:)\s*([^\n\r]+(?:\n[^\n\r]+)?)',
          caseSensitive: false,
        ).firstMatch(text);
        if (plotMatch != null) {
          synopsis = plotMatch.group(1)?.trim() ?? '';
        }
      }
      if (synopsis.isEmpty) {
        final paragraphs = entryContent?.querySelectorAll('p') ?? [];
        for (final p in paragraphs) {
          final pText = p.text.trim();
          if (pText.length > 50 &&
              !pText.contains('Download') &&
              !pText.contains('vegamovies') &&
              !pText.contains('Telegram')) {
            synopsis = pText;
            break;
          }
        }
      }

      // 7. Screenshots
      final List<String> screenshots = [];
      final ssImgs = entryContent?.querySelectorAll('img') ?? document.querySelectorAll('img');
      for (final img in ssImgs) {
        var src = img.attributes['data-src'] ?? img.attributes['src'] ?? '';
        if (src.isNotEmpty &&
            !src.contains('emoji') &&
            !src.contains('logo') &&
            !src.contains('covers') &&
            !src.contains('banner')) {
          if (!src.startsWith('http')) src = '$_activeBaseUrl$src';
          final displaySrc = getDisplayPosterUrl(src);
          if (!screenshots.contains(displaySrc)) {
            screenshots.add(displaySrc);
          }
        }
      }

      // 8. Quality Download Links parsing from vegamoviess.actor
      final List<VegaMovieQualityLink> qualityLinks = [];
      final Set<String> seenUrls = {};

      final linkElements = entryContent?.querySelectorAll('a') ?? [];
      for (final a in linkElements) {
        final href = a.attributes['href']?.trim() ?? '';
        if (href.isEmpty ||
            href.startsWith('#') ||
            href.contains('telegram') ||
            href.contains('apk') ||
            href.contains('javascript:')) {
          continue;
        }

        final hrefLower = href.toLowerCase();
        final rawBtnText = a.text.trim();
        final btnLower = rawBtnText.toLowerCase();

        final isDownloadTarget = hrefLower.contains('nexdrive') ||
            hrefLower.contains('fast-dl') ||
            hrefLower.contains('vgmlinks') ||
            hrefLower.contains('hubcloud') ||
            hrefLower.contains('drive') ||
            btnLower.contains('click here to download') ||
            btnLower.contains('download [') ||
            btnLower.contains('download');

        if (!isDownloadTarget || seenUrls.contains(href)) continue;
        seenUrls.add(href);

        final contextText = _getPrecedingContextText(a);
        final combined = '$contextText $rawBtnText'.toLowerCase();

        var quality = '720p HD';
        if (combined.contains('4k') || combined.contains('2160p')) {
          quality = '4K UHD';
        } else if (combined.contains('1080p')) {
          quality = combined.contains('x265') || combined.contains('hevc')
              ? '1080p x265 (HEVC)'
              : '1080p x264 (FHD)';
        } else if (combined.contains('720p')) {
          quality = combined.contains('x265') || combined.contains('hevc')
              ? '720p x265 (HEVC)'
              : '720p x264 (HD)';
        } else if (combined.contains('480p')) {
          quality = '480p SD';
        }

        // Extract Size e.g. [321MB], [2.97GB]
        var size = '';
        final sizeMatch = RegExp(
          r'[\[\(]([0-9.]+\s*[MG]B)[\]\)]',
          caseSensitive: false,
        ).firstMatch('$rawBtnText $contextText');
        if (sizeMatch != null) {
          size = sizeMatch.group(1)?.trim() ?? '';
        }

        final buttonText = size.isNotEmpty
            ? "Download $quality [$size]"
            : "Download $quality";

        qualityLinks.add(VegaMovieQualityLink(
          quality: quality,
          size: size,
          downloadUrl: href,
          buttonText: buttonText,
        ));
      }

      // 9. TV Series Episodes Extraction
      List<VegaSeason> seasons = [];
      final bool isSeriesCandidate = movie.category.toLowerCase().contains('series') ||
          movie.category.toLowerCase().contains('tv') ||
          movie.title.toLowerCase().contains('season') ||
          movie.title.toLowerCase().contains('episode') ||
          movie.title.toLowerCase().contains('ep-') ||
          movie.title.toLowerCase().contains('ep ');

      if (isSeriesCandidate && qualityLinks.isNotEmpty) {
        seasons = await _extractSeriesEpisodes(qualityLinks);
      }

      // Map qualities map for instant player quality selector
      final Map<String, String> qualitiesMap = {};
      for (final q in qualityLinks) {
        qualitiesMap[q.quality] = q.downloadUrl;
      }

      return VegaMovieDetail(
        movie: movie,
        synopsis: synopsis,
        imdbRating: imdb,
        releaseYear: year,
        language: lang,
        runtime: runtime,
        genres: genres,
        screenshots: screenshots,
        qualityLinks: qualityLinks,
        streamQualities: qualitiesMap.isNotEmpty ? qualitiesMap : null,
        streamHeaders: {'Referer': 'https://vegamoviess.actor/'},
        seasons: seasons,
      );
    } catch (e) {
      debugPrint("VegaMoviesService fetchMovieDetail error: $e");
      return VegaMovieDetail(movie: movie);
    }
  }

  /// Extracts individual episodes from Nexdrive for TV Series
  Future<List<VegaSeason>> _extractSeriesEpisodes(
    List<VegaMovieQualityLink> qualityLinks,
  ) async {
    final List<VegaSeason> seasons = [];

    final candidate = qualityLinks.firstWhere(
      (q) => q.downloadUrl.contains('nexdrive'),
      orElse: () => qualityLinks.first,
    );

    try {
      final nexHtml = await _fetchHtml(candidate.downloadUrl, timeoutSec: 8);
      if (nexHtml.isEmpty) return seasons;

      final document = html_parser.parse(nexHtml);
      final links = document.querySelectorAll('a');

      final List<VegaEpisode> episodes = [];
      int epCounter = 1;

      for (final a in links) {
        final href = a.attributes['href']?.trim() ?? '';
        final text = a.text.trim();
        if (href.isEmpty || href.startsWith('#')) continue;

        if (href.contains('fast-dl') ||
            href.contains('vgmlinks') ||
            href.contains('hubcloud') ||
            text.toLowerCase().contains('instant') ||
            text.toLowerCase().contains('g-direct')) {
          String epNum = '$epCounter';
          final numMatch = RegExp(r'(?:EP|Episode)s?[\s:-]*(\d+)', caseSensitive: false).firstMatch(text);
          if (numMatch != null) {
            epNum = numMatch.group(1)!;
          }

          var title = "Episode $epNum";
          if (text.contains('(')) {
            final sizeMatch = RegExp(r'\(([^)]+)\)').firstMatch(text);
            if (sizeMatch != null) {
              title = "Episode $epNum [${sizeMatch.group(1)}]";
            }
          }

          episodes.add(VegaEpisode(
            seasonNumber: '1',
            episodeNumber: epNum,
            title: title,
            fileToken: href,
            playableUrl: href,
          ));
          epCounter++;
        }
      }

      if (episodes.isNotEmpty) {
        seasons.add(VegaSeason(
          seasonNumber: '1',
          title: 'Season 1',
          episodes: episodes,
        ));
      }
    } catch (e) {
      debugPrint("VegaMovies series episodes extraction note: $e");
    }

    return seasons;
  }

  String _getPrecedingContextText(dynamic element) {
    try {
      dynamic current = element;
      for (int i = 0; i < 4; i++) {
        final parent = current.parent;
        if (parent == null) break;
        final prev = parent.previousElementSibling;
        if (prev != null) {
          final t = prev.text.trim();
          if (t.isNotEmpty) return t;
        }
        current = parent;
      }
    } catch (_) {}
    return '';
  }

  // ── 5. FAST-DL 10GBPS STREAM RESOLVER (SAME LIKE HDHUB4U) ───────────────────

  /// Resolves any VegaMovies / Nexdrive / Fast-DL link directly into a high-speed Google User Content video stream
  Future<String?> resolvePlayableStreamUrl(
    String rawUrl, {
    String? title,
    List<String> serverUrls = const [],
  }) async {
    final allUrls = <String>{};
    if (rawUrl.trim().isNotEmpty) allUrls.add(rawUrl.trim());
    for (final u in serverUrls) {
      if (u.trim().isNotEmpty) allUrls.add(u.trim());
    }

    if (allUrls.isEmpty) return null;

    // 1. Direct media check
    for (final u in allUrls) {
      if (u.endsWith('.mp4') ||
          u.endsWith('.mkv') ||
          u.endsWith('.m3u8') ||
          u.contains('video-downloads.googleusercontent.com') ||
          u.contains('.r2.cloudflarestorage.com')) {
        return u;
      }
    }

    // 2. Try each candidate URL
    for (final candidate in allUrls) {
      debugPrint("VegaMovies: Resolving candidate URL: $candidate");
      final resolved = await _resolveSingleUrl(candidate);
      if (resolved != null && resolved.isNotEmpty) {
        debugPrint("VegaMovies: Successfully resolved playable stream: $resolved");
        return resolved;
      }
    }

    // 3. Fallback to Go backend extractor
    for (final fallbackCandidate in allUrls) {
      try {
        final goEngineUrl =
            "${AppConstants.goBackendUrl}/api/extract?url=${Uri.encodeComponent(fallbackCandidate)}";
        final res = await http.get(Uri.parse(goEngineUrl)).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is Map && data['success'] == true) {
            final directUrl = data['playable_url'] ??
                (data['data'] != null ? (data['data']['extracted_mp4_url'] ?? data['data']['original_url']) : null);
            if (directUrl != null &&
                directUrl.toString().startsWith('http') &&
                !directUrl.toString().contains('.html')) {
              return directUrl.toString();
            }
          }
        }
      } catch (_) {}
    }

    return null;
  }

  /// Resolve a single URL (fast-dl -> nexdrive -> hubcloud -> post)
  Future<String?> _resolveSingleUrl(String url) async {
    String currentUrl = url.trim();

    // Direct check
    if (currentUrl.contains('video-downloads.googleusercontent.com') ||
        currentUrl.endsWith('.mp4') ||
        currentUrl.endsWith('.mkv') ||
        currentUrl.endsWith('.m3u8')) {
      return currentUrl;
    }

    // A. If fast-dl.one URL (e.g. https://fast-dl.one/dl/29af8f)
    if (currentUrl.contains('fast-dl.')) {
      final direct = await _resolveFastDlStream(currentUrl);
      if (direct != null && direct.isNotEmpty) return direct;
    }

    // B. If nexdrive URL (e.g. https://nexdrive.you/genxfm... or nexdrive.bet)
    if (currentUrl.contains('nexdrive.')) {
      final candidates = await _extractLinksFromNexdrive(currentUrl);
      for (final cand in candidates) {
        if (cand.contains('fast-dl.')) {
          final direct = await _resolveFastDlStream(cand, referer: currentUrl);
          if (direct != null && direct.isNotEmpty) return direct;
        } else if (cand.contains('video-downloads.googleusercontent.com') ||
            cand.endsWith('.mp4') ||
            cand.endsWith('.mkv') ||
            cand.endsWith('.m3u8')) {
          return cand;
        } else if (cand.contains('hubcloud') ||
            cand.contains('hubdrive') ||
            cand.contains('vcloud') ||
            cand.contains('gdflix') ||
            cand.contains('gamerxyt')) {
          final resolved = await HdMoviesService.instance.resolvePlayableStreamUrl(
            cand,
            title: 'VegaMovies Stream',
          );
          if (resolved != null && resolved.isNotEmpty) return resolved;
        }
      }
    }

    // C. If HubCloud / HubDrive / VCloud / GDFlix, delegate to HdMoviesService resolver
    if (currentUrl.contains('hubcloud') ||
        currentUrl.contains('hubdrive') ||
        currentUrl.contains('vcloud') ||
        currentUrl.contains('gdflix') ||
        currentUrl.contains('gamerxyt')) {
      final resolved = await HdMoviesService.instance.resolvePlayableStreamUrl(currentUrl, title: 'VegaMovies Stream');
      if (resolved != null && resolved.isNotEmpty) return resolved;
    }

    // D. If movie post URL (e.g. https://vegamoviess.actor/60216-...)
    if (currentUrl.contains('vegamoviess.') || currentUrl.contains('vegamovies.')) {
      final nexUrl = await _extractFirstNexdriveFromPost(currentUrl);
      if (nexUrl != null && nexUrl.isNotEmpty) {
        return await _resolveSingleUrl(nexUrl);
      }
    }

    return null;
  }

  /// Extracts the direct video stream from fast-dl.* via prepare API or direct HTML link
  Future<String?> _resolveFastDlStream(String fastDlUrl, {String? referer}) async {
    try {
      final body = await _fetchHtml(
        fastDlUrl,
        timeoutSec: 10,
        referer: referer ?? 'https://nexdrive.you/',
      );
      if (body.isEmpty) return null;

      // Direct googleusercontent / mp4 / mkv match in HTML
      final directMatch = RegExp(
        r'''https?://video-downloads\.googleusercontent\.com/[^\s"'<>]+|https?://[^\s"'<>]+\.(?:mp4|mkv)(?:\?[^\s"'<>]*)?''',
        caseSensitive: false,
      ).firstMatch(body);
      if (directMatch != null) {
        return directMatch.group(0)!;
      }

      final dlMatch = RegExp(r"""href=["'](dl\.php\?[^"']+)["']""").firstMatch(body);
      if (dlMatch == null) return null;

      final rawDl = dlMatch.group(1)!.replaceAll('&amp;', '&');
      final hash = _randomHex(12);
      final cfs = _randomHex(8);

      final parsedFast = Uri.parse(fastDlUrl);
      final prepareUrl = '${parsedFast.scheme}://${parsedFast.host}/dl/$rawDl&prepare=1&hash=$hash&cfs=$cfs';

      String jsonBody = '';
      try {
        final jsonRes = await http.get(Uri.parse(prepareUrl), headers: {
          'User-Agent': requestHeaders['User-Agent']!,
          'Accept': 'application/json',
          'Referer': fastDlUrl,
          'X-Requested-With': 'XMLHttpRequest',
        }).timeout(const Duration(seconds: 10));
        if (jsonRes.statusCode == 200) jsonBody = jsonRes.body;
      } catch (_) {}

      if (jsonBody.isEmpty) {
        jsonBody = await _fetchHtml(prepareUrl, timeoutSec: 10, referer: fastDlUrl);
      }

      if (jsonBody.isNotEmpty) {
        final data = jsonDecode(jsonBody);
        final rawOut = (data is Map)
            ? (data['url'] ?? data['link'] ?? data['download'])
            : null;
        if (rawOut != null) {
          final directUrl = rawOut.toString();
          if (directUrl.startsWith('http')) {
            debugPrint("VegaMovies: Resolved fast-dl stream: $directUrl");
            return directUrl;
          }
        }
      }
    } catch (e) {
      debugPrint("VegaMovies _resolveFastDlStream error: $e");
    }
    return null;
  }

  /// Extracts all candidate fast-dl / hubcloud / vcloud / direct links from nexdrive page
  Future<List<String>> _extractLinksFromNexdrive(String nexdriveUrl) async {
    final List<String> links = [];
    try {
      final body = await _fetchHtml(
        nexdriveUrl,
        timeoutSec: 10,
        referer: '$_activeBaseUrl/',
      );
      if (body.isEmpty) return links;

      final patterns = [
        RegExp(r"""https?://(?:www\.)?fast-dl\.[a-zA-Z0-9.-]+/dl/[a-zA-Z0-9_-]+"""),
        RegExp(r"""https?://(?:[a-z0-9-]+\.)?(?:hubcloud|hubdrive|vcloud|gdflix|gamerxyt)\.[a-zA-Z0-9.-]+/[^\s"'<>]+"""),
        RegExp(r"""https?://video-downloads\.googleusercontent\.com/[^\s"'<>]+"""),
      ];

      for (final pat in patterns) {
        for (final m in pat.allMatches(body)) {
          final u = m.group(0);
          if (u != null && u.isNotEmpty && !links.contains(u)) {
            links.add(u);
          }
        }
      }
    } catch (e) {
      debugPrint("VegaMovies _extractLinksFromNexdrive error: $e");
    }
    return links;
  }

  /// Extracts the first nexdrive quality link from a post page
  Future<String?> _extractFirstNexdriveFromPost(String postUrl) async {
    try {
      final body = await _fetchHtml(postUrl, timeoutSec: 8);
      if (body.isEmpty) return null;

      final nexMatch = RegExp(r"""https?://nexdrive\.[a-zA-Z0-9.-]+/[a-zA-Z0-9_-]+/?(?:[^"'\s]*)""").firstMatch(body);
      if (nexMatch != null) {
        return nexMatch.group(0)!;
      }
    } catch (e) {
      debugPrint("VegaMovies _extractFirstNexdriveFromPost error: $e");
    }
    return null;
  }

  String _randomHex(int bytes) {
    final rand = Random.secure();
    return List.generate(bytes, (_) => rand.nextInt(256).toRadixString(16).padLeft(2, '0')).join('');
  }

  // ── 6. SAVE MOVIE TO CLOUDFLARE DATABASE ──────────────────────────────────

  Future<bool> saveMovieToDatabase(
    BuildContext context,
    VegaMovieItem movie, {
    String? streamOrDownloadUrl,
    String? synopsis,
  }) async {
    try {
      final auth = context.read<AuthProvider>();
      final linkProv = context.read<LinkProvider>();

      final link = LinkModel(
        id: 'vm_${DateTime.now().millisecondsSinceEpoch}',
        userId: auth.userModel.uid,
        userName: auth.userModel.displayName,
        userAvatar: auth.userModel.photoUrl,
        title: movie.title,
        description: synopsis != null && synopsis.isNotEmpty
            ? synopsis
            : 'VegaMovies: ${movie.category}',
        originalUrl: movie.url,
        extractedMp4Url: streamOrDownloadUrl ?? movie.url,
        thumbnailUrl: getDisplayPosterUrl(movie.posterUrl),
        category: 'Movies & Series',
        isPublic: false,
        createdAt: DateTime.now(),
      );

      final success = await linkProv.addLink(link);
      if (success && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Saved to your Library: ${movie.title}"),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return success;
    } catch (e) {
      debugPrint("VegaMovies save to database error: $e");
      return false;
    }
  }

  Future<void> openExternalUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  String _cleanHtmlEntities(String str) {
    return str
        .replaceAll('&amp;', '&')
        .replaceAll('&#038;', '&')
        .replaceAll('&#8211;', '–')
        .replaceAll('&#8217;', "'")
        .replaceAll('&quot;', '"')
        .replaceAll('&#8220;', '"')
        .replaceAll('&#8221;', '"')
        .replaceAll('&nbsp;', ' ')
        .trim();
  }
}

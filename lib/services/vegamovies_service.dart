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
import 'backend_extractor_service.dart';
import 'plugin_service.dart';

/// Central Core Service for VegaMovies Scraping, Search, Detail & Resilient Proxy Resolution
class VegaMoviesService {
  static final VegaMoviesService instance = VegaMoviesService._internal();
  VegaMoviesService._internal();

  static const String pluginId = 'in.stream.vegamovies';
  static const String defaultBaseUrl = 'https://vegamoviess.build';

  /// Primary known active mirrors
  static const List<String> fallbackBaseUrls = [
    'https://vegamoviess.build',
    'https://vegamoviess.io',
    'https://vegamoviess.nl',
    'https://vegamovies.is',
    'https://vegamovies.ph',
  ];

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
    'Referer': 'https://vegamoviess.build/',
  };

  /// Whether connection to VegaMovies requires routing through the Cloudflare proxy
  /// (e.g. when local ISP DNS/SNI blocks VegaMovies domains)
  bool _preferProxy = false;
  String _activeBaseUrl = defaultBaseUrl;

  /// Check whether VegaMovies plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => p.id == pluginId && p.isInstalled);
  }

  /// Helper to get a guaranteed working image URL (proxied if direct is blocked by ISP)
  static String getDisplayPosterUrl(String? posterUrl) {
    if (posterUrl == null || posterUrl.trim().isEmpty) return '';
    var clean = posterUrl.trim();
    if (!clean.startsWith('http')) {
      clean = '$defaultBaseUrl$clean';
    }
    // Always proxy images from vegamovies domains to bypass ISP blocking & TLS handshakes
    if (clean.contains('vegamovies') || clean.contains('vegamoviess')) {
      return '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(clean)}';
    }
    return clean;
  }

  /// Resilient HTML fetcher that tries direct connection first and automatically
  /// falls back to the Cloudflare Worker proxy if ISP blocks the domain.
  Future<String> _fetchHtml(String targetUrl, {int timeoutSec = 5}) async {
    // 1. If proxy is already preferred, route through CF Worker directly for maximum speed
    if (_preferProxy) {
      try {
        final proxiedUri = Uri.parse(
          '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(targetUrl)}',
        );
        final res = await http
            .get(proxiedUri, headers: requestHeaders)
            .timeout(Duration(seconds: timeoutSec + 5));
        if (res.statusCode == 200 && res.body.isNotEmpty) {
          return res.body;
        }
      } catch (e) {
        debugPrint("VegaMovies proxy fetch note: $e");
      }
    }

    // 2. Try direct request
    try {
      final directUri = Uri.parse(targetUrl);
      final res = await http
          .get(directUri, headers: {
            ...requestHeaders,
            'Referer': '${directUri.scheme}://${directUri.host}/',
          })
          .timeout(Duration(seconds: timeoutSec));

      if (res.statusCode == 200 && res.body.isNotEmpty) {
        return res.body;
      }
    } catch (_) {
      // Direct connection failed (ISP DNS/SNI block or timeout) -> switch to proxy
      _preferProxy = true;
    }

    // 3. Fallback to Cloudflare Worker proxy
    try {
      final proxiedUri = Uri.parse(
        '${AppConstants.cfWorkerProxyBase}${Uri.encodeComponent(targetUrl)}',
      );
      final res = await http
          .get(proxiedUri, headers: requestHeaders)
          .timeout(Duration(seconds: timeoutSec + 5));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        _preferProxy = true;
        return res.body;
      }
    } catch (e) {
      debugPrint("VegaMovies proxy fallback error: $e");
    }

    return '';
  }

  // ── 1. MOVIE CATALOG & LISTING ─────────────────────────────────────────────

  /// Fetches movies list with pagination and category filtering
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
      case '300mb movies':
      case '300mb':
        endpointPath = page == 1
            ? '/dual-audio-hindi-english-movies/dual-audio-hindi-english-movies-300mb/'
            : '/dual-audio-hindi-english-movies/dual-audio-hindi-english-movies-300mb/page/$page/';
        break;
      case 'action':
        endpointPath = page == 1 ? '/action/' : '/action/page/$page/';
        break;
      case 'adventure':
        endpointPath = page == 1 ? '/adventure/' : '/adventure/page/$page/';
        break;
      case 'comedy':
        endpointPath = page == 1 ? '/comedy/' : '/comedy/page/$page/';
        break;
      case 'horror':
        endpointPath = page == 1 ? '/horror/' : '/horror/page/$page/';
        break;
      case 'thriller':
        endpointPath = page == 1 ? '/thriller/' : '/thriller/page/$page/';
        break;
      case 'drama':
        endpointPath = page == 1 ? '/drama/' : '/drama/page/$page/';
        break;
      case 'sci-fi':
      case 'science fiction':
        endpointPath = page == 1 ? '/science-fiction/' : '/science-fiction/page/$page/';
        break;
      case 'animation':
        endpointPath = page == 1 ? '/animation/' : '/animation/page/$page/';
        break;
      default:
        endpointPath = page == 1 ? '/' : '/page/$page/';
        break;
    }

    // Try active base first, then fallbacks
    final candidateBases = [
      _activeBaseUrl,
      ...fallbackBaseUrls.where((b) => b != _activeBaseUrl),
    ];

    for (final base in candidateBases) {
      try {
        final targetUrl = '$base$endpointPath';
        final html = await _fetchHtml(targetUrl, timeoutSec: 4);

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

  /// Searches VegaMovies by title keyword with WordPress and DLE fallback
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
        // 1. Try WordPress standard search: /?s=query or /page/2/?s=query
        final wpSearchUrl = page == 1
            ? '$base/?s=${Uri.encodeComponent(cleanQuery)}'
            : '$base/page/$page/?s=${Uri.encodeComponent(cleanQuery)}';

        final html = await _fetchHtml(wpSearchUrl, timeoutSec: 5);
        if (html.isNotEmpty) {
          final items = _parseMovieCards(html, defaultCategory: 'Search', currentBaseUrl: base);
          if (items.isNotEmpty) {
            _activeBaseUrl = base;
            return items;
          }
        }

        // 2. Fallback to DLE search
        final dleSearchUrl =
            '$base/index.php?do=search&subaction=search&story=${Uri.encodeComponent(cleanQuery)}';
        final dleHtml = await _fetchHtml(dleSearchUrl, timeoutSec: 5);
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
    final document = html_parser.parse(htmlBody);

    final articles = document.querySelectorAll('article.post-item, .post-item-wrap, article');

    for (final article in articles) {
      final linkElem = article.querySelector('a.blog-img') ??
          article.querySelector('.post-title a') ??
          article.querySelector('h2.entry-title a') ??
          article.querySelector('a[href*=".html"]');
      if (linkElem == null) continue;

      var movieUrl = linkElem.attributes['href']?.trim() ?? '';
      if (movieUrl.isEmpty) continue;
      if (!movieUrl.startsWith('http')) {
        movieUrl = '$currentBaseUrl$movieUrl';
      }

      // Title
      var rawTitle = article.querySelector('.post-title a')?.text.trim() ??
          article.querySelector('h2.entry-title a')?.text.trim() ??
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
        poster = '$currentBaseUrl$poster';
      }

      // Always guarantee poster is playable/renderable through proxy
      final proxiedPoster = getDisplayPosterUrl(poster);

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
        posterUrl: proxiedPoster,
        date: dateText,
        category: defaultCategory,
      ));
    }

    return items;
  }

  // ── 4. MOVIE & SERIES DETAIL & RESOLUTION ─────────────────────────────────

  /// Fetches rich movie detail page: synopsis, IMDb score, screenshots, download/streaming links,
  /// and automatically resolves episodes if it's a TV series.
  Future<VegaMovieDetail?> fetchMovieDetail(VegaMovieItem movie) async {
    try {
      // 1. Fetch Page HTML
      String htmlBody = await _fetchHtml(movie.url, timeoutSec: 6);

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
      final synopsisHeader = document.querySelector(
        'h3:has(span:contains("SYNOPSIS")), h3:has(span:contains("Plot")), p:has(strong:contains("Plot"))',
      );
      if (synopsisHeader != null) {
        final nextP = synopsisHeader.nextElementSibling;
        if (nextP != null && (nextP.localName == 'p' || nextP.localName == 'div')) {
          synopsis = nextP.text.trim();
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
        // Fallback: look for first descriptive paragraph in entryContent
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
      final ssImgs = document.querySelectorAll(
        '.container img, .entry-content img, img[src*="screenshot"], img[data-src*="screenshot"]',
      );
      for (final img in ssImgs) {
        var src = img.attributes['data-src'] ?? img.attributes['src'] ?? '';
        if (src.isNotEmpty &&
            !src.contains('emoji') &&
            !src.contains('logo') &&
            !src.contains('covers') &&
            !src.contains('banner')) {
          if (!src.startsWith('http')) src = '$_activeBaseUrl$src';
          final proxiedSrc = getDisplayPosterUrl(src);
          if (!screenshots.contains(proxiedSrc)) {
            screenshots.add(proxiedSrc);
          }
        }
      }

      // 8. Download / External Mirror Buttons per Quality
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

        // Match cloud download domains & download text
        final hrefLower = href.toLowerCase();
        final rawBtnText = a.text.trim();
        final btnLower = rawBtnText.toLowerCase();

        final isDownloadTarget = hrefLower.contains('nexdrive') ||
            hrefLower.contains('hubcloud') ||
            hrefLower.contains('fast-dl') ||
            hrefLower.contains('vgmlinks') ||
            hrefLower.contains('drive') ||
            hrefLower.contains('v-cloud') ||
            hrefLower.contains('gofile') ||
            hrefLower.contains('download') ||
            btnLower.contains('download') ||
            btnLower.contains('episode') ||
            btnLower.contains('720p') ||
            btnLower.contains('1080p') ||
            btnLower.contains('480p') ||
            btnLower.contains('4k');

        if (!isDownloadTarget || seenUrls.contains(href)) continue;
        seenUrls.add(href);

        // Gather context from preceding headings / paragraphs
        final contextText = _getPrecedingContextText(a);
        final combined = '$contextText $rawBtnText'.toLowerCase();

        var quality = 'HD';
        if (combined.contains('4k') || combined.contains('2160p')) {
          quality = '4K UHD';
        } else if (combined.contains('1080p')) {
          quality = combined.contains('x265') || combined.contains('hevc')
              ? '1080p HEVC'
              : '1080p FHD';
        } else if (combined.contains('720p')) {
          quality = combined.contains('x265') || combined.contains('hevc')
              ? '720p HEVC'
              : '720p HD';
        } else if (combined.contains('480p')) {
          quality = '480p SD';
        }

        // Extract Size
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

      // 9. TV SERIES EPISODES RESOLUTION
      List<VegaSeason> seasons = [];
      final bool isSeriesCandidate = movie.category.toLowerCase().contains('series') ||
          movie.category.toLowerCase().contains('tv') ||
          movie.title.toLowerCase().contains('season') ||
          qualityLinks.any((q) => q.downloadUrl.contains('nexdrive'));

      if (isSeriesCandidate && qualityLinks.isNotEmpty) {
        seasons = await _extractSeriesEpisodes(qualityLinks);
      }

      // 10. GO SERVER STREAM RESOLUTION (Fast Direct Playable Extraction)
      String? directStreamUrl;
      Map<String, String>? streamQualities;
      Map<String, String>? streamHeaders;

      try {
        final goResult = await BackendExtractorService.extract(movie.url);
        if (goResult.success && goResult.hasDirectStream) {
          directStreamUrl = goResult.extractedMp4Url;
          streamQualities = goResult.qualities;
          streamHeaders = goResult.headers;
          if (seasons.isEmpty && goResult.hasSeasons) {
            seasons = goResult.seasons!;
          }
        }
      } catch (e) {
        debugPrint("Go server extraction note: $e");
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
        directStreamUrl: directStreamUrl,
        streamQualities: streamQualities,
        streamHeaders: streamHeaders ?? {'Referer': '$_activeBaseUrl/'},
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

    // Find best Nexdrive or Cloud link to inspect
    final candidate = qualityLinks.firstWhere(
      (q) => q.downloadUrl.contains('nexdrive'),
      orElse: () => qualityLinks.first,
    );

    try {
      final nexHtml = await _fetchHtml(candidate.downloadUrl, timeoutSec: 6);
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
            text.toLowerCase().contains('resumable')) {
          // Extract episode title & number
          String epNum = '$epCounter';
          final numMatch = RegExp(r'(?:EP|Episode)\s*[-_]?\s*(\d+)', caseSensitive: false).firstMatch(text);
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
      debugPrint("Series episodes extraction note: $e");
    }

    return seasons;
  }

  /// Climbs back up preceding elements to find headings (h3, h4, h5, p, strong)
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

  /// Resolves an individual episode playable URL or token to direct playable stream
  Future<String?> resolveEpisodeStream(VegaEpisode episode) async {
    try {
      if (episode.playableUrl.isNotEmpty && episode.playableUrl.startsWith('http')) {
        // 1. Try Go backend extraction
        try {
          final res = await BackendExtractorService.extract(episode.playableUrl);
          if (res.success && res.hasDirectStream) {
            return res.extractedMp4Url;
          }
        } catch (_) {}

        // 2. Return URL directly
        return episode.playableUrl;
      }
    } catch (e) {
      debugPrint("resolveEpisodeStream error: $e");
    }
    return null;
  }

  // ── 5. SAVE MOVIE TO CLOUDFLARE DATABASE ──────────────────────────────────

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

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/vegamovies_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import 'plugin_service.dart';

/// Central Core Service for VegaMovies Scraping, Search, Detail & Link Resolution
class VegaMoviesService {
  static final VegaMoviesService instance = VegaMoviesService._internal();
  VegaMoviesService._internal();

  static const String pluginId = 'in.stream.vegamovies';
  static const String defaultBaseUrl = 'https://vegamoviess.io';

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Referer': 'https://vegamoviess.io/',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  /// Check whether VegaMovies plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => p.id == pluginId && p.isInstalled);
  }

  // ── 1. MOVIE CATALOG & LISTING ─────────────────────────────────────────────

  /// Fetches movies list with pagination and category filtering
  Future<List<VegaMovieItem>> fetchMovies({
    int page = 1,
    String category = 'All',
  }) async {
    String endpointUrl;

    switch (category.toLowerCase()) {
      case 'bollywood':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/bollywood-movies/'
            : '$defaultBaseUrl/bollywood-movies/page/$page/';
        break;
      case 'hollywood':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/hollywood-movies/'
            : '$defaultBaseUrl/hollywood-movies/page/$page/';
        break;
      case 'dual audio':
      case 'dual-audio':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/dual-audio-hindi-english-movies/'
            : '$defaultBaseUrl/dual-audio-hindi-english-movies/page/$page/';
        break;
      case 'web series':
      case 'tv shows':
      case 'series':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/tv-shows/'
            : '$defaultBaseUrl/tv-shows/page/$page/';
        break;
      case 'south hindi':
      case 'south':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/dual-audio-hindi-english-movies/south-indian-dubbed-movies-download/'
            : '$defaultBaseUrl/dual-audio-hindi-english-movies/south-indian-dubbed-movies-download/page/$page/';
        break;
      case '1080p fhd':
      case '1080p':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/bollywood-movies/1080p-bollywood-movies-dvdrip-brrip/'
            : '$defaultBaseUrl/bollywood-movies/1080p-bollywood-movies-dvdrip-brrip/page/$page/';
        break;
      case '300mb movies':
      case '300mb':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/dual-audio-hindi-english-movies/dual-audio-hindi-english-movies-300mb/'
            : '$defaultBaseUrl/dual-audio-hindi-english-movies/dual-audio-hindi-english-movies-300mb/page/$page/';
        break;
      case 'action':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/action/'
            : '$defaultBaseUrl/action/page/$page/';
        break;
      case 'adventure':
        endpointUrl = page == 1
            ? '$defaultBaseUrl/adventure/'
            : '$defaultBaseUrl/adventure/page/$page/';
        break;
      default:
        endpointUrl = page == 1
            ? '$defaultBaseUrl/'
            : '$defaultBaseUrl/page/$page/';
        break;
    }

    try {
      final res = await http
          .get(Uri.parse(endpointUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        return _parseMovieCards(res.body, defaultCategory: category);
      }
    } catch (e) {
      debugPrint("VegaMoviesService fetchMovies error: $e");
    }
    return [];
  }

  // ── 2. SEARCH MOVIES ───────────────────────────────────────────────────────

  /// Searches VegaMovies by title keyword
  Future<List<VegaMovieItem>> searchMovies(
    String query, {
    int page = 1,
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) return [];

    try {
      final searchUrl =
          '$defaultBaseUrl/index.php?do=search&subaction=search&story=${Uri.encodeComponent(cleanQuery)}';

      final res = await http
          .get(Uri.parse(searchUrl), headers: requestHeaders)
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        return _parseMovieCards(res.body, defaultCategory: 'Search');
      }
    } catch (e) {
      debugPrint("VegaMoviesService searchMovies error: $e");
    }
    return [];
  }

  // ── 3. PARSE HTML CARDS ───────────────────────────────────────────────────

  List<VegaMovieItem> _parseMovieCards(String htmlBody,
      {String defaultCategory = 'Movie'}) {
    final List<VegaMovieItem> items = [];
    final document = html_parser.parse(htmlBody);

    final articles = document.querySelectorAll('article.post-item, .post-item-wrap');

    for (final article in articles) {
      final linkElem = article.querySelector('a.blog-img') ??
          article.querySelector('.post-title a') ??
          article.querySelector('a[href*=".html"]');
      if (linkElem == null) continue;

      var movieUrl = linkElem.attributes['href']?.trim() ?? '';
      if (movieUrl.isEmpty) continue;
      if (!movieUrl.startsWith('http')) {
        movieUrl = '$defaultBaseUrl$movieUrl';
      }

      // Title
      var title = article.querySelector('.post-title a')?.text.trim() ??
          linkElem.attributes['title']?.trim() ??
          '';
      if (title.isEmpty) {
        title = article.querySelector('img')?.attributes['alt']?.trim() ?? 'Untitled Movie';
      }

      // Poster Image
      final imgElem = article.querySelector('img.blog-picture') ??
          article.querySelector('img');
      var poster = imgElem?.attributes['data-src'] ??
          imgElem?.attributes['src'] ??
          '';
      if (poster.isNotEmpty && !poster.startsWith('http')) {
        poster = '$defaultBaseUrl$poster';
      }

      // Date
      final dateText = article.querySelector('.date-time span')?.text.trim() ?? '';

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

  // ── 4. MOVIE DETAIL & QUALITY LINKS SCRAPING ──────────────────────────────

  /// Fetches rich movie detail page: synopsis, IMDb score, screenshots, download/streaming links
  Future<VegaMovieDetail?> fetchMovieDetail(VegaMovieItem movie) async {
    try {
      final res = await http
          .get(Uri.parse(movie.url), headers: requestHeaders)
          .timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return null;

      final document = html_parser.parse(res.body);
      final entryContent = document.querySelector('.entry-content') ??
          document.querySelector('#main-content');

      if (entryContent == null) {
        return VegaMovieDetail(movie: movie);
      }

      final text = entryContent.text;

      // 1. IMDb Rating
      String imdb = '';
      final imdbMatch = RegExp(r'IMDb Rating:?[\s\-]*([0-9.]+)(?:/[0-9.]+)?', caseSensitive: false)
          .firstMatch(text);
      if (imdbMatch != null) {
        imdb = imdbMatch.group(1) ?? '';
      }

      // 2. Release Year
      String year = '';
      final yearMatch = RegExp(r'Release Year:?\s*(\d{4})', caseSensitive: false)
          .firstMatch(text);
      if (yearMatch != null) {
        year = yearMatch.group(1) ?? '';
      } else {
        final titleYear = RegExp(r'\b(19\d\d|20\d\d)\b').firstMatch(movie.title);
        if (titleYear != null) year = titleYear.group(1) ?? '';
      }

      // 3. Language
      String lang = 'Hindi / Dual Audio';
      final langMatch = RegExp(r'Language:?\s*([^\n\r]+)', caseSensitive: false)
          .firstMatch(text);
      if (langMatch != null) {
        lang = langMatch.group(1)?.replaceAll(RegExp(r'👉|•'), '').trim() ?? lang;
      }

      // 4. Runtime
      String runtime = '';
      final runtimeMatch = RegExp(r'Runtime\s*:?\s*([^\n\r]+)', caseSensitive: false)
          .firstMatch(text);
      if (runtimeMatch != null) {
        runtime = runtimeMatch.group(1)?.replaceAll(RegExp(r'👉|•'), '').trim() ?? '';
      }

      // 5. Genres
      List<String> genres = [];
      final genreMatch = RegExp(r'Genres?:?\s*([^\n\r]+)', caseSensitive: false)
          .firstMatch(text);
      if (genreMatch != null) {
        genres = (genreMatch.group(1) ?? '')
            .split(',')
            .map((g) => g.replaceAll(RegExp(r'👉|•'), '').trim())
            .where((g) => g.isNotEmpty)
            .toList();
      }

      // 6. Synopsis / Plot
      String synopsis = '';
      final synopsisHeader = document.querySelector('h3:has(span:contains("SYNOPSIS")), h3:has(span:contains("Plot"))');
      if (synopsisHeader != null) {
        final nextP = synopsisHeader.nextElementSibling;
        if (nextP != null && nextP.localName == 'p') {
          synopsis = nextP.text.trim();
        }
      }
      if (synopsis.isEmpty) {
        final plotMatch = RegExp(r'(?:SYNOPSIS/PLOT:|Plot:)\s*([^\n\r]+(?:\n[^\n\r]+)?)', caseSensitive: false)
            .firstMatch(text);
        if (plotMatch != null) {
          synopsis = plotMatch.group(1)?.trim() ?? '';
        }
      }

      // 7. Screenshots
      final List<String> screenshots = [];
      final ssImgs = document.querySelectorAll('.container img, .entry-content img[src*="screenshot"]');
      for (final img in ssImgs) {
        var src = img.attributes['data-src'] ?? img.attributes['src'] ?? '';
        if (src.isNotEmpty && !src.contains('emoji') && !src.contains('logo')) {
          if (!src.startsWith('http')) src = '$defaultBaseUrl$src';
          if (!screenshots.contains(src)) {
            screenshots.add(src);
          }
        }
      }

      // 8. Download / Streaming Links per Quality
      final List<VegaMovieQualityLink> qualityLinks = [];
      final downloadDiv = document.querySelector('.download-links-div') ?? entryContent;

      final linkButtons = downloadDiv.querySelectorAll('a.btn, a[href*="nexdrive"], a[href*="hubcloud"], a[href*="drive"], a:has(button.dwd-button)');

      for (final a in linkButtons) {
        final href = a.attributes['href']?.trim() ?? '';
        if (href.isEmpty || href.startsWith('#') || href.contains('telegram') || href.contains('apk')) {
          continue;
        }

        final btnText = a.text.trim();
        var quality = 'HD';
        var size = '';

        // Extract quality from preceding heading or button text
        var prevElem = a.parent?.previousElementSibling;
        if (prevElem != null && (prevElem.localName == 'h3' || prevElem.localName == 'h4' || prevElem.localName == 'h5')) {
          quality = prevElem.text.trim();
        } else if (btnText.contains('480p')) {
          quality = '480p SD';
        } else if (btnText.contains('720p')) {
          quality = btnText.contains('x265') ? '720p HEVC' : '720p HD';
        } else if (btnText.contains('1080p')) {
          quality = btnText.contains('x265') ? '1080p HEVC' : '1080p FHD';
        } else if (btnText.contains('4K') || btnText.contains('2160p')) {
          quality = '4K UHD';
        }

        final sizeMatch = RegExp(r'\[([0-9.]+\s*[MG]B)\]', caseSensitive: false).firstMatch(btnText);
        if (sizeMatch != null) {
          size = sizeMatch.group(1) ?? '';
        }

        qualityLinks.add(VegaMovieQualityLink(
          quality: quality.replaceAll('⚡', '').trim(),
          size: size,
          downloadUrl: href,
          buttonText: btnText.isNotEmpty ? btnText : "Download ($quality)",
        ));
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
      );
    } catch (e) {
      debugPrint("VegaMoviesService fetchMovieDetail error: $e");
      return VegaMovieDetail(movie: movie);
    }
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
        thumbnailUrl: movie.posterUrl,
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
}

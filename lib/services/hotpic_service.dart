import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../../models/hotpic_model.dart';
import '../../models/link_model.dart';
import '../../models/album_model.dart';
import '../../providers/album_provider.dart';
import '../../providers/link_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/in_app_notification.dart';
import 'backend_extractor_service.dart';
import 'domain_resolver_service.dart';
import 'extractors/models/extraction_result.dart';
import 'plugin_service.dart';
import '../utils/string_utils.dart';

/// Central Service for HotPic.cc Album & Media Scraping, Systematic Extraction & Stream Resolution
class HotPicService {
  static final HotPicService instance = HotPicService._internal();
  HotPicService._internal();

  static const String pluginId = 'com.community.hotpic';
  static const String defaultBaseUrl = 'https://hotpic2.cc';

  static const Map<String, String> requestHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Referer': 'https://hotpic2.cc/',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  String get activeBaseUrl => DomainResolverService.activeWebDomain.isNotEmpty
      ? DomainResolverService.activeWebDomain
      : defaultBaseUrl;

  /// Check whether HotPic plugin is installed in PluginService
  bool isInstalled() {
    return PluginService.instance.installedPlugins
        .any((p) => p.id == pluginId && p.isInstalled);
  }

  // ── 1. ALBUM LISTING & CATALOG ─────────────────────────────────────────────

  /// Fetches albums list with pagination and category filtering
  Future<List<HotPicAlbumItem>> fetchAlbums({
    int page = 1,
    String category = 'All Albums',
    String? customPath,
  }) async {
    String endpointUrl;

    if (customPath != null && customPath.isNotEmpty) {
      endpointUrl = customPath.startsWith('http')
          ? customPath
          : '$activeBaseUrl$customPath';
      if (page > 1 && !endpointUrl.contains('/$page') && !endpointUrl.contains('?page=')) {
        if (customPath.contains('/user/')) {
          endpointUrl = '$endpointUrl?page=$page';
        } else {
          endpointUrl = '$endpointUrl/$page';
        }
      }
    } else {
      switch (category.toLowerCase()) {
        case 'trending':
        case 'popular':
        case 'trending pornpics':
          endpointUrl = '$activeBaseUrl/filter/dpd/$page';
          break;
        case 'week trending':
          endpointUrl = '$activeBaseUrl/filter/wpd/$page';
          break;
        case 'most viewed':
        case 'most views':
        case 'most viewed pornpics':
          endpointUrl = '$activeBaseUrl/filter/dvd/$page';
          break;
        case 'new':
        case 'new pornpics':
        case 'latest':
          endpointUrl = '$activeBaseUrl/nsfw/$page';
          break;
        case 'desi':
          endpointUrl = '$activeBaseUrl/t/Desi/$page';
          break;
        case 'indian':
          endpointUrl = '$activeBaseUrl/t/Indian/$page';
          break;
        case 'bhabhi':
          endpointUrl = '$activeBaseUrl/t/Bhabhi/$page';
          break;
        case 'cartoons':
        case 'cartoon':
        case 'anime':
        case 'hentai':
        case 'ai':
        case 'ai / cartoons':
          endpointUrl = '$activeBaseUrl/t/Cartoons/$page';
          break;
        case 'gay':
          endpointUrl = '$activeBaseUrl/nsfw-gay/$page';
          break;
        case 'shemale':
          endpointUrl = '$activeBaseUrl/nsfw-shemale/$page';
          break;
        case 'videos':
        case 'videos only':
          endpointUrl = '$activeBaseUrl/videos/$page';
          break;
        case 'photos':
        case 'photo':
        case 'pornpics':
        case 'images':
        case 'image':
        case 'pics':
          endpointUrl = '$activeBaseUrl/t/Photos/$page';
          break;
        case 'all albums':
        default:
          endpointUrl = '$activeBaseUrl/nsfw/$page';
          break;
      }
    }

    try {
      final uri = Uri.parse(endpointUrl);
      final pathWithQuery = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
      final html = await _fetchHtmlWithFallback(pathWithQuery, preferredUrl: endpointUrl);
      if (html != null) {
        return _parseAlbumListHtml(html);
      }
    } catch (e) {
      debugPrint("HotPic fetchAlbums error: $e");
    }
    return [];
  }

  // Caches discovered "View More" & pagination URLs per search query
  final Map<String, String> _cachedSearchViewMorePaths = {};
  final Map<String, String> _cachedSearchPagePaths = {};

  /// Searches HotPic albums by keyword with automatic "View More" + HTML pagination discovery
  Future<List<HotPicAlbumItem>> searchAlbums(String query, {int page = 1}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return fetchAlbums(page: page);

    final normKey = trimmed.toLowerCase();
    final cleanQuery = trimmed
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .map(Uri.encodeComponent)
        .join('+');
    if (cleanQuery.isEmpty) return fetchAlbums(page: page);

    try {
      if (page <= 1) {
        _cachedSearchViewMorePaths.remove(normKey);
        _cachedSearchPagePaths.removeWhere((k, _) => k.startsWith('$normKey:'));

        final initialPath = '/search/$cleanQuery';
        String? html = await _fetchHtmlWithFallback(
          initialPath,
          preferredUrl: '$activeBaseUrl$initialPath',
        );
        if (html == null || html.isEmpty) {
          final fallbackPath = '/search/$cleanQuery/1';
          html = await _fetchHtmlWithFallback(
            fallbackPath,
            preferredUrl: '$activeBaseUrl$fallbackPath',
          );
        }
        if (html == null || html.isEmpty) return [];

        final List<HotPicAlbumItem> combined = [];
        final Set<String> seenIds = {};
        void addAllUnique(List<HotPicAlbumItem> items) {
          for (final it in items) {
            if (!seenIds.contains(it.id)) {
              seenIds.add(it.id);
              combined.add(it);
            }
          }
        }

        addAllUnique(_parseAlbumListHtml(html));

        // Discover "View More" link on search results page and follow it for full paginated results
        final viewMorePath = _extractViewMoreSearchPath(html);
        if (viewMorePath != null && viewMorePath.isNotEmpty) {
          _cachedSearchViewMorePaths[normKey] = viewMorePath;
          final vmHtml = await _fetchHtmlWithFallback(
            viewMorePath,
            preferredUrl: '$activeBaseUrl$viewMorePath',
          );
          if (vmHtml != null && vmHtml.isNotEmpty) {
            addAllUnique(_parseAlbumListHtml(vmHtml));
            final nextFromVm = _extractNextPagePath(vmHtml, 2);
            if (nextFromVm != null && nextFromVm.isNotEmpty) {
              _cachedSearchPagePaths['$normKey:2'] = nextFromVm;
            }
          }
        }

        if (!_cachedSearchPagePaths.containsKey('$normKey:2')) {
          final nextFromInitial = _extractNextPagePath(html, 2);
          if (nextFromInitial != null && nextFromInitial.isNotEmpty) {
            _cachedSearchPagePaths['$normKey:2'] = nextFromInitial;
          }
        }

        return combined;
      } else {
        String? targetPath = _cachedSearchPagePaths['$normKey:$page'];
        if (targetPath == null || targetPath.isEmpty) {
          final vmBase = _cachedSearchViewMorePaths[normKey];
          if (vmBase != null && vmBase.isNotEmpty) {
            targetPath = _buildPaginatedPath(vmBase, page);
          } else {
            targetPath = '/search/$cleanQuery/$page';
          }
        }

        final html = await _fetchHtmlWithFallback(
          targetPath,
          preferredUrl: '$activeBaseUrl$targetPath',
        );
        if (html == null || html.isEmpty) return [];

        final nextPath = _extractNextPagePath(html, page + 1);
        if (nextPath != null && nextPath.isNotEmpty) {
          _cachedSearchPagePaths['$normKey:${page + 1}'] = nextPath;
        }

        return _parseAlbumListHtml(html);
      }
    } catch (e) {
      debugPrint("HotPic searchAlbums error: $e");
    }
    return [];
  }

  /// Extracts the "View More" href from HotPic's initial search preview page
  String? _extractViewMoreSearchPath(String html) {
    final anchorRegex = RegExp(
      r"""<a\s+[^>]*href=["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>""",
      caseSensitive: false,
    );
    for (final m in anchorRegex.allMatches(html)) {
      final rawHref = (m.group(1) ?? '').trim();
      final innerText = _sanitizeHtml(m.group(2) ?? '').toLowerCase();
      if (rawHref.isEmpty || rawHref == '#' || rawHref.startsWith('javascript:')) {
        continue;
      }
      final isViewMoreText = innerText.contains('view more') ||
          innerText.contains('see more') ||
          innerText.contains('more albums') ||
          innerText.contains('view all');
      final isSearchSubPath = rawHref.contains('/search/albums') ||
          rawHref.contains('/search-albums') ||
          rawHref.contains('/search/photos') ||
          (isViewMoreText &&
              (rawHref.contains('/search') ||
                  rawHref.contains('/t/') ||
                  rawHref.contains('/albums') ||
                  rawHref.contains('page=')));
      if (isViewMoreText || isSearchSubPath) {
        return _toRelativePath(rawHref);
      }
    }
    return null;
  }

  /// Extracts the exact href for [nextPage] from HTML pagination links
  String? _extractNextPagePath(String html, int nextPage) {
    final anchorRegex = RegExp(
      r"""<a\s+([^>]*?)href=["']([^"']+)["']([^>]*)>([\s\S]*?)<\/a>""",
      caseSensitive: false,
    );
    String? fallbackNextHref;
    for (final m in anchorRegex.allMatches(html)) {
      final attrs = '${m.group(1) ?? ''} ${m.group(3) ?? ''}'.toLowerCase();
      final rawHref = (m.group(2) ?? '').trim();
      final text = _sanitizeHtml(m.group(4) ?? '').trim().toLowerCase();
      if (rawHref.isEmpty || rawHref == '#' || rawHref.startsWith('javascript:')) {
        continue;
      }
      if (text == '$nextPage') {
        return _toRelativePath(rawHref);
      }
      final isPaginationHref = rawHref.contains('/$nextPage') ||
          rawHref.contains('page=$nextPage');
      if (isPaginationHref &&
          (attrs.contains('page') ||
              attrs.contains('next') ||
              text.contains('next') ||
              text == '›' ||
              text == '»')) {
        return _toRelativePath(rawHref);
      }
      if (fallbackNextHref == null &&
          (attrs.contains('rel="next"') ||
              attrs.contains("rel='next'") ||
              text == 'next' ||
              text == 'next ›' ||
              text == '›' ||
              text == '»')) {
        fallbackNextHref = _toRelativePath(rawHref);
      }
    }
    return fallbackNextHref;
  }

  String _toRelativePath(String href) {
    if (href.startsWith('http://') || href.startsWith('https://')) {
      final uri = Uri.tryParse(href);
      if (uri != null) {
        return uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
      }
    }
    return href.startsWith('/') ? href : '/$href';
  }

  String _buildPaginatedPath(String basePath, int page) {
    final uri = Uri.tryParse(basePath);
    if (uri != null && uri.queryParameters.containsKey('page')) {
      final qp = Map<String, String>.from(uri.queryParameters);
      qp['page'] = '$page';
      return uri.replace(queryParameters: qp).toString();
    }
    final clean = basePath.endsWith('/')
        ? basePath.substring(0, basePath.length - 1)
        : basePath;
    if (RegExp(r'/\d+$').hasMatch(clean)) {
      return clean.replaceFirst(RegExp(r'/\d+$'), '/$page');
    }
    return '$clean/$page';
  }

  /// Fetches HTML from activeBaseUrl first, falling back to known mirrors if needed
  Future<String?> _fetchHtmlWithFallback(
    String path, {
    String? preferredUrl,
  }) async {
    final Set<String> candidates = {};
    if (preferredUrl != null && preferredUrl.isNotEmpty) {
      candidates.add(preferredUrl);
    } else {
      candidates.add('$activeBaseUrl$path');
    }

    for (final host in DomainResolverService.knownHotPicWebHosts) {
      if (host.toLowerCase() == 'hotpic.cc') continue;
      final candidate = 'https://$host$path';
      if (!candidates.contains(candidate)) {
        candidates.add(candidate);
      }
    }

    for (final candidateUrl in candidates) {
      try {
        final response = await http
            .get(Uri.parse(candidateUrl), headers: requestHeaders)
            .timeout(const Duration(seconds: 14));

        if (response.statusCode == 200 && response.body.isNotEmpty) {
          final candUri = Uri.tryParse(candidateUrl);
          if (candUri != null && !activeBaseUrl.contains(candUri.host)) {
            DomainResolverService.saveDiscoveredDomain(
              DomainResolverService.activeCdnDomain,
              webDomain: 'https://${candUri.host}',
            );
          }
          return response.body;
        }
        debugPrint(
          "HotPic request returned code ${response.statusCode} for $candidateUrl",
        );
      } catch (e) {
        debugPrint("HotPic candidate failed: $candidateUrl ($e)");
      }
    }
    return null;
  }

  /// Fetches all videos uploaded by a specific user/creator
  Future<List<HotPicAlbumItem>> fetchUserVideos(String username, {int page = 1}) async {
    final cleanUser = username.trim();
    if (cleanUser.isEmpty) return [];
    final path = page <= 1 ? '/user/$cleanUser' : '/user/$cleanUser?page=$page';
    final items = await fetchAlbums(customPath: path, page: 1);
    return items.map((item) {
      if (item.uploader.isEmpty || item.uploader == 'HotPic Creator') {
        return HotPicAlbumItem(
          id: item.id,
          title: item.title,
          url: item.url,
          coverUrl: item.coverUrl,
          videoUrl: item.videoUrl,
          hasVideo: item.hasVideo,
          photosCount: item.photosCount,
          videosCount: item.videosCount,
          likes: item.likes,
          views: item.views,
          uploader: cleanUser,
          date: item.date,
          tags: item.tags,
        );
      }
      return item;
    }).toList();
  }

  /// Groups a flat list of HotPic videos into User/Creator folders
  List<HotPicUserFolder> groupVideosIntoUserFolders(List<HotPicAlbumItem> videos) {
    final Map<String, List<HotPicAlbumItem>> map = {};
    for (final v in videos) {
      String uploader = v.uploader.trim();
      if (uploader.isEmpty || uploader == 'HotPic' || uploader == 'HotPic Creator') {
        final m = RegExp(r'/videos/([^/]+)/').firstMatch(v.videoUrl);
        if (m != null) {
          uploader = m.group(1) ?? '';
        }
      }
      if (uploader.isEmpty) uploader = 'HotPic Creator';
      map.putIfAbsent(uploader, () => []).add(v);
    }

    final List<HotPicUserFolder> folders = [];
    map.forEach((uploader, list) {
      String cover = '';
      for (final item in list) {
        if (item.coverUrl.isNotEmpty && !item.coverUrl.endsWith('.svg')) {
          cover = item.coverUrl;
          break;
        }
      }
      if (cover.isEmpty && list.isNotEmpty) {
        cover = list.first.coverUrl;
      }

      folders.add(HotPicUserFolder(
        username: uploader,
        coverUrl: cover,
        videoCount: list.length,
        latestTitle: list.isNotEmpty ? list.first.title : '',
        videos: list,
      ));
    });

    folders.sort((a, b) => b.videoCount.compareTo(a.videoCount));
    return folders;
  }

  // ── 2. ALBUM DETAIL & MEDIA EXTRACTION ─────────────────────────────────────

  /// Deeply extracts album detail including all direct image and video URLs with multi-domain resiliency
  Future<HotPicAlbumDetail?> fetchAlbumDetail(String albumUrlOrId) async {
    String cleanUrl = albumUrlOrId.trim();
    if (cleanUrl.isEmpty) return null;

    // 1. Normalize path
    String path = cleanUrl;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      final uri = Uri.tryParse(path);
      if (uri != null) {
        path = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
      }
    }

    if (!path.startsWith('/')) {
      if (path.contains('video/')) {
        final id = path.replaceAll('/video/', '').replaceAll('video/', '').replaceAll('/', '');
        path = '/video/$id';
      } else {
        final id = path.replaceAll('/album/', '').replaceAll('album/', '').replaceAll('/', '');
        path = '/album/$id';
      }
    } else if (!path.startsWith('/album/') && !path.startsWith('/video/') && !path.startsWith('/i/')) {
      final id = path.replaceAll('/', '');
      path = '/album/$id';
    }

    // 2. Build candidate URLs to try: active domain first, then working fallback web domains
    final Set<String> candidates = {};
    candidates.add('$activeBaseUrl$path');

    for (final host in DomainResolverService.knownHotPicWebHosts) {
      if (host.toLowerCase() == 'hotpic.cc') continue; // Skip blocked ISP sinkhole domain
      if (!activeBaseUrl.contains(host)) {
        candidates.add('https://$host$path');
      }
    }

    // 3. Resilient fetching across candidates with 25s timeout
    for (final candidateUrl in candidates) {
      try {
        final response = await http
            .get(Uri.parse(candidateUrl), headers: requestHeaders)
            .timeout(const Duration(seconds: 25));

        if (response.statusCode == 200 && response.body.isNotEmpty) {
          final detail = _parseAlbumDetailHtml(candidateUrl, response.body);
          if (detail != null) {
            // If another candidate succeeded, update the active web domain
            final candUri = Uri.tryParse(candidateUrl);
            if (candUri != null && !activeBaseUrl.contains(candUri.host)) {
              DomainResolverService.saveDiscoveredDomain(
                DomainResolverService.activeCdnDomain,
                webDomain: 'https://${candUri.host}',
              );
            }
            return detail;
          }
        } else {
          debugPrint("HotPic candidate returned code ${response.statusCode}: $candidateUrl");
        }
      } catch (e) {
        debugPrint("HotPic fetchAlbumDetail candidate attempt failed: $candidateUrl ($e)");
      }
    }

    return null;
  }

  // ── 3. HTML PARSING HELPERS ───────────────────────────────────────────────

  /// Parses the album card listings from HTML
  List<HotPicAlbumItem> _parseAlbumListHtml(String html) {
    final List<HotPicAlbumItem> albums = [];
    final Set<String> seenIds = {};

    // 1. High-Priority: Video Feed Parsing (e.g. /videos/ feed or post_wrapper video feed)
    if (html.contains('post_wrapper') || html.contains('display_video')) {
      final postWrapperRegex = RegExp(
        r"""<div[^>]*class=["'][^"']*post_wrapper[^"']*["'][^>]*>([\s\S]*?)(?=<div[^>]*class=["'][^"']*post_wrapper|<footer|$)""",
        caseSensitive: false,
      );

      for (final match in postWrapperRegex.allMatches(html)) {
        final chunk = match.group(0) ?? '';

        final vMatch = RegExp(r"""<video\b[^>]*>""", caseSensitive: false).firstMatch(chunk);
        final vTag = vMatch?.group(0) ?? '';
        final srcM = RegExp(r"""src=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
        final jidM = RegExp(r"""data-jid=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
        final vtM = RegExp(r"""data-vt=["']([^"']+)["']""", caseSensitive: false).firstMatch(vTag);

        final streamSrc = _normalizeUrl(srcM?.group(1) ?? '');
        String jid = jidM?.group(1) ?? '';
        String title = vtM?.group(1) ?? '';

        // Extract direct WebP / JPG Thumbnail from post_thumbnail
        String coverUrl = '';
        final postImgM = RegExp(r"""<img[^>]*class=["'][^"']*post_thumbnail[^"']*["'][^>]*>""", caseSensitive: false).firstMatch(chunk);
        if (postImgM != null) {
          final imgTag = postImgM.group(0) ?? '';
          final srcMatch = RegExp(r"""\bsrc=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(imgTag);
          coverUrl = srcMatch?.group(1) ?? '';
        }
        if (coverUrl.isEmpty) {
          final posterM = RegExp(r"""poster=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
          coverUrl = posterM?.group(1) ?? '';
        }

        // Title Fallbacks
        if (title.isEmpty) {
          final titleM = RegExp(
            r"""class=["'][^"']*overlay_content[^"']*["'][^>]*>[\s\S]*?<a[^>]*>([\s\S]*?)<\/a>""",
            caseSensitive: false,
          ).firstMatch(chunk);
          if (titleM != null) title = _sanitizeHtml(titleM.group(1) ?? '');
        }
        if (title.isEmpty) {
          final altM = RegExp(r"""alt=["']([^"']+)["']""", caseSensitive: false).firstMatch(chunk);
          if (altM != null) title = _sanitizeHtml(altM.group(1) ?? '');
        }

        // Uploader
        String uploader = '';
        final userM = RegExp(
          r"""href=["'](?:https?:\/\/[^/"'\s]+)?\/(?:u|user)\/([^"'\s\/]+)["']""",
          caseSensitive: false,
        ).firstMatch(chunk);
        if (userM != null) uploader = userM.group(1) ?? '';
        if (uploader.isEmpty && streamSrc.contains('/videos/')) {
          final m = RegExp(r"""\/videos\/([^\/]+)\/""").firstMatch(streamSrc);
          if (m != null) uploader = m.group(1) ?? '';
        }

        // JID Fallbacks
        if (jid.isEmpty) {
          final idM = RegExp(
            r"""href=["'](?:https?:\/\/[^/"'\s]+)?\/video\/([^"'\s\/]+)["']""",
            caseSensitive: false,
          ).firstMatch(chunk);
          jid = idM?.group(1) ?? '';
        }
        if (jid.isEmpty && streamSrc.isNotEmpty) {
          final lastSlash = streamSrc.lastIndexOf('/');
          final lastPart = lastSlash != -1 ? streamSrc.substring(lastSlash + 1) : streamSrc;
          jid = lastPart.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
        }

        if (jid.isEmpty || seenIds.contains(jid)) continue;
        seenIds.add(jid);

        if (title.isEmpty) title = 'Video $jid';

        final viewsM = RegExp(r"""class=["'][^"']*views-count[^"']*["'][^>]*>\s*([^\s<]+)""", caseSensitive: false).firstMatch(chunk);
        final views = viewsM?.group(1)?.trim() ?? '0';

        final likesM = RegExp(r"""class=["'][^"']*likes-count[^"']*["'][^>]*>\s*([^\s<]+)""", caseSensitive: false).firstMatch(chunk);
        final likes = likesM?.group(1)?.trim() ?? '0';

        if (coverUrl.isEmpty && uploader.isNotEmpty && jid.isNotEmpty) {
          coverUrl = 'https://videos.kiwi99.space/videos/$uploader/thumb/$jid.webp';
        }

        albums.add(HotPicAlbumItem(
          id: jid,
          title: title,
          url: '$activeBaseUrl/video/$jid',
          coverUrl: _normalizeUrl(coverUrl),
          videoUrl: streamSrc,
          hasVideo: true,
          videosCount: 1,
          photosCount: 0,
          views: views,
          likes: likes,
          uploader: uploader.isNotEmpty ? uploader : 'HotPic Creator',
        ));
      }
    }

    // Exclude the "EXCLUSIVE LEAKED PORNPICS" section so locked/exclusive drops are completely excluded.
    // This ensures All Albums shows only unlocked albums from TRENDING PORNPICS, MOST VIEWED PORNPICS, and NEW PORNPICS.
    String cleanHtml = html;
    final exclusiveSectionRegex = RegExp(
      r"""(?:<!--\s*Exclusive Drops Section\s*-->|<div[^>]*class=["'][^"']*align-items-center[^"']*["'][^>]*>\s*(?:<img[^>]*>)?\s*<h2[^>]*>[^<]*EXCLUSIVE LEAKED PORNPICS[^<]*<\/h2>)[\s\S]*?(?=(?:<!--\s*Trending Albums\s*!-->|<h2[^>]*>[^<]*TRENDING PORNPICS[^<]*<\/h2>|<h2[^>]*>[^<]*MOST VIEWED PORNPICS[^<]*<\/h2>|<h2[^>]*>[^<]*NEW PORNPICS[^<]*<\/h2>|$))""",
      caseSensitive: false,
    );
    cleanHtml = cleanHtml.replaceAll(exclusiveSectionRegex, '');

    // 2. Standard Album/Media Anchor Cards
    final albumRegex = RegExp(
      r"""<a\s+[^>]*href=["'](?:https?:\/\/[^/"'\s]+)?\/((?:album|video)\/([^"'\s\/]+))["'][^>]*>([\s\S]*?)<\/a>""",
      caseSensitive: false,
    );

    for (final match in albumRegex.allMatches(cleanHtml)) {
      final albumPath = match.group(1) ?? '';
      final albumId = match.group(2) ?? '';
      final innerHtml = match.group(3) ?? '';

      // Skip share buttons or navigation links
      if (innerHtml.contains('share.svg') || innerHtml.contains('share-button')) continue;

      // Skip locked/exclusive drops or countdown timers
      if (innerHtml.contains('hp-exc-count') ||
          innerHtml.contains('LOG IN TO UNLOCK') ||
          innerHtml.contains('UNLOCKS IN') ||
          innerHtml.contains('&#128274;') ||
          innerHtml.contains('EXCLUSIVE DROP') ||
          innerHtml.contains('exCount') ||
          innerHtml.contains('data-release') ||
          innerHtml.contains('Log in to view') ||
          innerHtml.toLowerCase().contains('unlocks in')) {
        continue;
      }

      if (albumId.isEmpty || seenIds.contains(albumId)) continue;
      seenIds.add(albumId);

      final fullUrl = '$activeBaseUrl/$albumPath';

      // 1. Extract Title
      String title = '';
      final fullTag = match.group(0) ?? '';
      final titleMatch = RegExp(
        r"""(?:data-title|title)=["']([^"'\n]+)["']""",
        caseSensitive: false,
      ).firstMatch(fullTag);

      if (titleMatch != null) {
        title = _sanitizeHtml(titleMatch.group(1) ?? '');
      }

      // Check adjacent span or container for truncated title text
      if (title.isEmpty) {
        final adjacentSpan = RegExp(
          r"""<span[^>]*class=["'][^"']*text-truncate[^"']*["'][^>]*>([\s\S]*?)<\/span>""",
          caseSensitive: false,
        ).firstMatch(innerHtml);
        if (adjacentSpan != null) {
          title = _sanitizeHtml(adjacentSpan.group(1) ?? '');
        }
      }

      if (title.isEmpty) {
        final altMatch = RegExp(
          r"""alt=["']([^"'\n]+)["']""",
          caseSensitive: false,
        ).firstMatch(innerHtml);
        if (altMatch != null) {
          title = _sanitizeHtml(altMatch.group(1) ?? '');
        }
      }

      if (title.isEmpty) {
        title = 'Album $albumId';
      }

      // 2. Extract Thumbnail / Cover
      String coverUrl = '';
      final dataSrcMatch = RegExp(
        r"""data-src=["']([^"'\s]+)["']""",
        caseSensitive: false,
      ).firstMatch(innerHtml);

      if (dataSrcMatch != null) {
        coverUrl = dataSrcMatch.group(1) ?? '';
      }

      if (coverUrl.isEmpty || coverUrl.contains('default.svg') || coverUrl.contains('share.svg')) {
        final srcMatch = RegExp(
          r"""src=["']([^"'\s]+)["']""",
          caseSensitive: false,
        ).firstMatch(innerHtml);
        if (srcMatch != null) {
          final s = srcMatch.group(1) ?? '';
          if (!s.contains('default.svg') && !s.contains('share.svg') && !s.contains('.svg')) {
            coverUrl = s;
          }
        }
      }

      coverUrl = _normalizeUrl(coverUrl);

      // 3. Has Video flag
      final hasVideo = innerHtml.contains('m-play.svg') ||
          innerHtml.contains('play_circle.svg') ||
          innerHtml.contains('<video') ||
          albumPath.startsWith('video');

      // 4. Extract Card Stats (Search local chunk around the card)
      final startPos = (match.start - 100).clamp(0, cleanHtml.length);
      final endPos = (match.end + 1200).clamp(match.end, cleanHtml.length);
      final cardChunk = cleanHtml.substring(startPos, endPos);

      // Skip locked/exclusive drops or countdown timers in cardChunk
      if (cardChunk.contains('hp-exc-count') ||
          cardChunk.contains('LOG IN TO UNLOCK') ||
          cardChunk.contains('UNLOCKS IN') ||
          cardChunk.contains('EXCLUSIVE DROP') ||
          cardChunk.contains('exCount')) {
        continue;
      }

      // Video Stream URL if present
      String cardVideoUrl = '';
      final cardVideoMatch = RegExp(
        r"""<video[^>]*src=["']([^"'\s]+)["']""",
        caseSensitive: false,
      ).firstMatch(cardChunk);
      if (cardVideoMatch != null) {
        cardVideoUrl = _normalizeUrl(cardVideoMatch.group(1) ?? '');
      }

      // Likes
      final likesMatch = RegExp(
        'id=["\']${RegExp.escape(albumId)}_vote["\']>\\s*([^\\s<]+)',
        caseSensitive: false,
      ).firstMatch(cardChunk);
      final likes = likesMatch?.group(1)?.trim() ?? '0';

      // Views
      final viewsMatch = RegExp(
        r"""views\.svg[^>]*>[\s\S]*?<span[^>]*>\s*([^\s<]+)""",
        caseSensitive: false,
      ).firstMatch(cardChunk);
      final views = viewsMatch?.group(1)?.trim() ?? '0';

      // Photos Count
      final photosMatch = RegExp(
        r"""(?:photos(?:_total)?|photo|image|images)\.svg[^>]*>[\s\S]*?(\d+)""",
        caseSensitive: false,
      ).firstMatch(cardChunk) ??
      RegExp(
        r"""(\d+)\s*(?:photos?|images?|pics?)""",
        caseSensitive: false,
      ).firstMatch(cardChunk);
      final photosCount = int.tryParse(photosMatch?.group(1)?.trim() ?? '') ?? 0;

      // Videos Count
      final videosMatch = RegExp(
        r"""(?:play(?:_circle)?|m-play|video|videos)\.svg[^>]*>[\s\S]*?(\d+)""",
        caseSensitive: false,
      ).firstMatch(cardChunk) ??
      RegExp(
        r"""(\d+)\s*(?:videos?|vids?)""",
        caseSensitive: false,
      ).firstMatch(cardChunk);
      final videosCount =
          int.tryParse(videosMatch?.group(1)?.trim() ?? '') ?? (hasVideo ? 1 : 0);

      // Date
      final dateMatch = RegExp(
        r"""date\.svg[^>]*>[\s\S]*?([0-9]{2,4}-[0-9]{2}-[0-9]{2})""",
        caseSensitive: false,
      ).firstMatch(cardChunk);
      final date = dateMatch?.group(1)?.trim() ?? '';

      // Uploader
      final uploaderMatch = RegExp(
        r"""href=["']\/(?:u|user)\/([^"'\s]+)["']""",
        caseSensitive: false,
      ).firstMatch(cardChunk);
      final uploader = uploaderMatch?.group(1)?.trim() ?? '';

      // Tags
      final List<String> tags = [];
      final tagMatches = RegExp(
        r"""href=["']\/(?:t|tag)\/([^"'\s]+)["']""",
        caseSensitive: false,
      ).allMatches(cardChunk);
      for (final tm in tagMatches) {
        final t = tm.group(1)?.trim() ?? '';
        if (t.isNotEmpty && !tags.contains(t)) {
          tags.add(t);
        }
      }

      albums.add(HotPicAlbumItem(
        id: albumId,
        title: title,
        url: fullUrl,
        coverUrl: coverUrl,
        videoUrl: cardVideoUrl,
        hasVideo: hasVideo || videosCount > 0,
        photosCount: photosCount,
        videosCount: videosCount,
        likes: likes,
        views: views,
        uploader: uploader,
        date: date,
        tags: tags,
      ));
    }

    // 3. Fallback Video Element Extraction if still empty
    if (albums.isEmpty) {
      final videoTags = RegExp(
        r"""<video\b[^>]*>""",
        caseSensitive: false,
      ).allMatches(html);

      for (final vm in videoTags) {
        final vTag = vm.group(0) ?? '';
        final srcM = RegExp(r"""src=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
        final jidM = RegExp(r"""data-jid=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
        final vtM = RegExp(r"""data-vt=["']([^"']+)["']""", caseSensitive: false).firstMatch(vTag);

        final streamSrc = _normalizeUrl(srcM?.group(1) ?? '');
        final jid = jidM?.group(1) ?? '';
        final vTitle = _sanitizeHtml(vtM?.group(1) ?? 'HotPic Video');

        if (streamSrc.isEmpty) continue;
        final uniqueId = jid.isNotEmpty ? jid : 'vid_${albums.length}';
        if (seenIds.contains(uniqueId)) continue;
        seenIds.add(uniqueId);

        // Extract uploader from stream URL: /videos/<uploader>/<jid>.mp4
        final uploaderMatch = RegExp(r"""\/videos\/([^\/]+)\/""").firstMatch(streamSrc);
        final uploader = uploaderMatch?.group(1) ?? '';

        String posterUrl = '';
        if (uploader.isNotEmpty && jid.isNotEmpty) {
          posterUrl = 'https://videos.kiwi99.space/videos/$uploader/thumb/$jid.webp';
        } else if (streamSrc.contains('/videos/')) {
          final lastSlash = streamSrc.lastIndexOf('/');
          if (lastSlash != -1) {
            final dir = streamSrc.substring(0, lastSlash);
            final fileName = streamSrc.substring(lastSlash + 1);
            final baseName = fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
            posterUrl = '$dir/thumb/$baseName.webp';
          }
        }
        if (posterUrl.isEmpty) {
          posterUrl = streamSrc;
        }

        albums.add(HotPicAlbumItem(
          id: uniqueId,
          title: vTitle,
          url: '$activeBaseUrl/video/$uniqueId',
          coverUrl: posterUrl,
          videoUrl: streamSrc,
          hasVideo: true,
          videosCount: 1,
          photosCount: 0,
          views: '1K+',
          uploader: uploader.isNotEmpty ? uploader : 'HotPic Creator',
        ));
      }
    }

    return albums;
  }

  /// Parses an Album detail page using JSON-LD schema with DOM fallback
  HotPicAlbumDetail? _parseAlbumDetailHtml(String albumUrl, String html) {
    final uri = Uri.parse(albumUrl);
    final albumId = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';

    String albumTitle = '';
    String uploader = '';
    String datePublished = '';
    String description = '';
    final List<HotPicMediaItem> items = [];
    final Set<String> seenMediaUrls = {};

    // Extract Title from h1 or title tag early
    final h1Match = RegExp(r"""<h1[^>]*>([\s\S]*?)<\/h1>""", caseSensitive: false).firstMatch(html);
    if (h1Match != null) {
      albumTitle = _sanitizeHtml(h1Match.group(1) ?? '');
    }
    if (albumTitle.isEmpty) {
      final titleTag = RegExp(r"""<title>([^<]+)<\/title>""", caseSensitive: false).firstMatch(html);
      if (titleTag != null) {
        albumTitle = _sanitizeHtml(titleTag.group(1)!.replaceAll(RegExp(r'\s*-\s*HotPic.*', caseSensitive: false), ''));
      }
    }

    // Extract Uploader early
    final uploaderMatch = RegExp(r"""href=["']\/(?:u|user)\/([^"'\s]+)["']""", caseSensitive: false).firstMatch(html);
    if (uploaderMatch != null) {
      uploader = uploaderMatch.group(1)?.trim() ?? '';
    }

    // ── Primary Source A: Video Feed / post_wrapper on /video/ pages ───────────
    if (html.contains('post_wrapper')) {
      final postWrapperRegex = RegExp(
        r"""<div[^>]*class=["'][^"']*post_wrapper[^"']*["'][^>]*>([\s\S]*?)(?=<div[^>]*class=["'][^"']*post_wrapper|<footer|$)""",
        caseSensitive: false,
      );

      for (final match in postWrapperRegex.allMatches(html)) {
        final chunk = match.group(0) ?? '';

        final vMatch = RegExp(r"""<video\b[^>]*>""", caseSensitive: false).firstMatch(chunk);
        final vTag = vMatch?.group(0) ?? '';
        final srcM = RegExp(r"""src=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
        final jidM = RegExp(r"""data-jid=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
        final vtM = RegExp(r"""data-vt=["']([^"']+)["']""", caseSensitive: false).firstMatch(vTag);

        final streamSrc = _normalizeUrl(srcM?.group(1) ?? '');
        String jid = jidM?.group(1) ?? '';
        String title = vtM?.group(1) ?? '';

        if (streamSrc.isEmpty || seenMediaUrls.contains(streamSrc)) continue;
        seenMediaUrls.add(streamSrc);

        // Extract Thumbnail from post_thumbnail
        String posterUrl = '';
        final postImgM = RegExp(r"""<img[^>]*class=["'][^"']*post_thumbnail[^"']*["'][^>]*>""", caseSensitive: false).firstMatch(chunk);
        if (postImgM != null) {
          final imgTag = postImgM.group(0) ?? '';
          final srcMatch = RegExp(r"""\bsrc=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(imgTag);
          posterUrl = srcMatch?.group(1) ?? '';
        }
        if (posterUrl.isEmpty) {
          final posterM = RegExp(r"""poster=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
          posterUrl = posterM?.group(1) ?? '';
        }

        // Title Fallbacks
        if (title.isEmpty) {
          final titleM = RegExp(
            r"""class=["'][^"']*overlay_content[^"']*["'][^>]*>[\s\S]*?<a[^>]*>([\s\S]*?)<\/a>""",
            caseSensitive: false,
          ).firstMatch(chunk);
          if (titleM != null) title = _sanitizeHtml(titleM.group(1) ?? '');
        }
        if (title.isEmpty) {
          final altM = RegExp(r"""alt=["']([^"']+)["']""", caseSensitive: false).firstMatch(chunk);
          if (altM != null) title = _sanitizeHtml(altM.group(1) ?? '');
        }

        // Uploader
        final userM = RegExp(
          r"""href=["'](?:https?:\/\/[^/"'\s]+)?\/(?:u|user)\/([^"'\s\/]+)["']""",
          caseSensitive: false,
        ).firstMatch(chunk);
        final itemUploader = userM?.group(1) ?? '';
        if (uploader.isEmpty && itemUploader.isNotEmpty) uploader = itemUploader;
        if (uploader.isEmpty && streamSrc.contains('/videos/')) {
          final m = RegExp(r"""\/videos\/([^\/]+)\/""").firstMatch(streamSrc);
          if (m != null) uploader = m.group(1) ?? '';
        }

        if (jid.isEmpty) {
          final lastSlash = streamSrc.lastIndexOf('/');
          final lastPart = lastSlash != -1 ? streamSrc.substring(lastSlash + 1) : streamSrc;
          jid = lastPart.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
        }

        if (title.isEmpty) {
          title = 'Video ${items.length + 1}';
        }

        if (albumTitle.isEmpty) {
          albumTitle = title;
        }

        items.add(HotPicMediaItem(
          id: 'vid_${albumId}_${items.length}',
          title: title,
          isVideo: true,
          contentUrl: streamSrc,
          thumbnailUrl: _normalizeUrl(posterUrl),
          albumId: albumId,
          pageUrl: albumUrl,
        ));
      }
    }

    // ── Primary Source B: HotPic media tile containers ─────────────
    final List<RegExpMatch> tileMatches = [];
    if (html.contains('data-mod-img')) {
      final modImgRegex = RegExp(
        r"""<div[^>]*data-mod-img=["']([^"']+)["'][^>]*>([\s\S]*?)<\/div>\s*(?=(?:<div[^>]*data-mod-img|<\/div>\s*<\/div>|<div[^>]*class=["'][^"']*row\s+comments|<div[^>]*id=["']commentsSection|<footer|$))""",
        caseSensitive: false,
      );
      tileMatches.addAll(modImgRegex.allMatches(html));
    }
    if (tileMatches.isEmpty) {
      final tileRegex = RegExp(
        r"""<div[^>]*class=["'][^"']*(?:col-[^"']*hotplay|hotplay[^"']*col-)[^"']*["'][^>]*>([\s\S]*?)<\/div>\s*(?=(?:<div[^>]*class=["'][^"']*(?:col-[^"']*hotplay|hotplay[^"']*col-)|<div[^>]*class=["'][^"']*row\s+comments|<div[^>]*id=["']commentsSection|<footer|$))""",
        caseSensitive: false,
      );
      tileMatches.addAll(tileRegex.allMatches(html));
    }
    if (tileMatches.isEmpty) {
      final tileRegex = RegExp(
        r"""<div[^>]*class=["'][^"']*hotplay[^"']*["'][^>]*>([\s\S]*?)<\/div>\s*(?=(?:<div[^>]*class=["'][^"']*hotplay|<div[^>]*class=["'][^"']*row\s+comments|<div[^>]*id=["']commentsSection|<footer|$))""",
        caseSensitive: false,
      );
      tileMatches.addAll(tileRegex.allMatches(html));
    }

    if (tileMatches.isNotEmpty) {
      for (final match in tileMatches) {
        final chunk = match.group(0) ?? '';
        final modImgM = RegExp(r"""data-mod-img=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(chunk);
        final modImg = modImgM?.group(1)?.trim() ?? (match.groupCount >= 1 ? match.group(1)?.trim() ?? '' : '');

        // Check if tile has video
        final vMatch = RegExp(r"""<video\b[^>]*>([\s\S]*?<\/video>)?|<video\b[^>]*\/>""", caseSensitive: false).firstMatch(chunk);
        if (vMatch != null) {
          final vChunk = vMatch.group(0) ?? '';
          final srcM = RegExp(r"""src=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vChunk);
          final posterM = RegExp(r"""poster=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vChunk);
          final vtM = RegExp(r"""data-vt=["']([^"']+)["']""", caseSensitive: false).firstMatch(vChunk);
          final altM = RegExp(r"""alt=["']([^"']+)["']""", caseSensitive: false).firstMatch(vChunk);

          var streamSrc = _normalizeUrl(srcM?.group(1) ?? '');
          if (streamSrc.isEmpty || streamSrc.contains('default.svg')) {
            final sourceM = RegExp(r"""<source\b[^>]*src=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vChunk);
            streamSrc = _normalizeUrl(sourceM?.group(1) ?? '');
          }

          String posterUrl = _normalizeUrl(posterM?.group(1) ?? '');

          // If streamSrc was placeholder/empty, reconstruct from modImg if it ends with .mp4
          if ((streamSrc.isEmpty || streamSrc.contains('default.svg')) && modImg.toLowerCase().endsWith('.mp4')) {
            if (posterUrl.isNotEmpty) {
              final lastSlash = posterUrl.lastIndexOf('/');
              if (lastSlash != -1) {
                final baseDir = posterUrl.substring(0, lastSlash).replaceAll('/thumb', '');
                streamSrc = _normalizeUrl('$baseDir/$modImg');
              }
            }
          }

          if (posterUrl.isEmpty || posterUrl.contains('default.svg')) {
            posterUrl = DomainResolverService.buildHotPicThumbnailUrl(streamSrc);
          }

          if (streamSrc.isNotEmpty && !streamSrc.contains('default.svg')) {
            String title = vtM?.group(1) ?? altM?.group(1) ?? '';
            if (title.isEmpty) {
              final aTitleM = RegExp(r"""title=["']([^"'\n]+)["']""").firstMatch(chunk);
              title = aTitleM?.group(1) ?? '';
            }
            if (title.isEmpty) {
              title = 'Video ${items.where((i) => i.isVideo).length + 1}';
            }

            if (!seenMediaUrls.contains(streamSrc)) {
              seenMediaUrls.add(streamSrc);
              items.add(HotPicMediaItem(
                id: 'vid_${albumId}_${items.length}',
                title: _sanitizeHtml(title),
                isVideo: true,
                contentUrl: streamSrc,
                thumbnailUrl: posterUrl,
                albumId: albumId,
                pageUrl: albumUrl,
              ));
            }
            continue; // Proceed to next tile
          }
        }

        // Check if tile has photo
        final imgM = RegExp(r"""<img\b[^>]*>""", caseSensitive: false).firstMatch(chunk);
        if (imgM != null) {
          final imgTag = imgM.group(0) ?? '';
          final dataSrcM = RegExp(r"""(?:data-src|data-original|data-lazy)=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(imgTag);
          final srcM = RegExp(r"""\bsrc=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(imgTag);

          var thumbUrl = _normalizeUrl(dataSrcM?.group(1) ?? '');
          if (thumbUrl.isEmpty || thumbUrl.contains('default.svg') || thumbUrl.contains('.svg')) {
            final raw = srcM?.group(1) ?? '';
            if (!raw.contains('.svg') && !raw.contains('/assets/img/icons/')) {
              thumbUrl = _normalizeUrl(raw);
            }
          }

          if (thumbUrl.isNotEmpty &&
              !thumbUrl.contains('default.svg') &&
              !thumbUrl.contains('share.svg') &&
              !thumbUrl.contains('/assets/img/icons/')) {

            // Reconstruct full image URL without breaking extensions!
            String fullImgUrl;
            if (modImg.isNotEmpty && RegExp(r'\.(?:jpe?g|webp|png|gif)$', caseSensitive: false).hasMatch(modImg)) {
              final lastSlash = thumbUrl.lastIndexOf('/');
              final baseDir = lastSlash != -1 ? thumbUrl.substring(0, lastSlash).replaceAll('/thumb', '') : thumbUrl;
              fullImgUrl = '$baseDir/$modImg';
            } else {
              fullImgUrl = thumbUrl.replaceAll('/thumb/', '/');
            }

            String title = '';
            final aTitleM = RegExp(r"""title=["']([^"'\n]+)["']""").firstMatch(chunk);
            title = aTitleM?.group(1) ?? '';
            if (title.isEmpty) {
              final altM = RegExp(r"""alt=["']([^"'\n]+)["']""").firstMatch(imgTag);
              title = altM?.group(1) ?? '';
            }
            if (title.isEmpty) {
              title = 'Photo ${items.where((i) => !i.isVideo).length + 1}';
            }

            if (!seenMediaUrls.contains(fullImgUrl) && !seenMediaUrls.contains(thumbUrl)) {
              seenMediaUrls.add(fullImgUrl);
              seenMediaUrls.add(thumbUrl);
              items.add(HotPicMediaItem(
                id: 'img_${albumId}_${items.length}',
                title: _sanitizeHtml(title),
                isVideo: false,
                contentUrl: fullImgUrl,
                thumbnailUrl: thumbUrl,
                albumId: albumId,
                pageUrl: albumUrl,
              ));
            }
          }
        }
      }
    }

    // ── Secondary Source C: Fallback to all video and img tags if items is still empty ───
    if (items.isEmpty) {
      // 1. All Video Elements
      final videoRegex = RegExp(
        r"""<video\b[^>]*>[\s\S]*?<\/video>|<video\b[^>]*\/>|<video\b[^>]*>""",
        caseSensitive: false,
      );
      for (final vm in videoRegex.allMatches(html)) {
        final vTag = vm.group(0) ?? '';
        final srcM = RegExp(r"""src=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
        final posterM = RegExp(r"""poster=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
        final vtM = RegExp(r"""data-vt=["']([^"']+)["']""", caseSensitive: false).firstMatch(vTag);
        final altM = RegExp(r"""alt=["']([^"']+)["']""", caseSensitive: false).firstMatch(vTag);

        var streamUrl = _normalizeUrl(srcM?.group(1) ?? '');
        if (streamUrl.isEmpty) {
          final sM = RegExp(r"""<source\b[^>]*src=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
          streamUrl = _normalizeUrl(sM?.group(1) ?? '');
        }

        if (streamUrl.isNotEmpty && !streamUrl.contains('default.svg')) {
          var posterUrl = _normalizeUrl(posterM?.group(1) ?? '');
          if (posterUrl.isEmpty || posterUrl.contains('default.svg')) {
            posterUrl = DomainResolverService.buildHotPicThumbnailUrl(streamUrl);
          }

          String itemTitle = vtM?.group(1) ?? altM?.group(1) ?? '';
          if (itemTitle.isEmpty) {
            itemTitle = 'Video ${items.where((it) => it.isVideo).length + 1}';
          }

          if (!seenMediaUrls.contains(streamUrl)) {
            seenMediaUrls.add(streamUrl);
            items.add(HotPicMediaItem(
              id: 'vid_${albumId}_${items.length}',
              title: _sanitizeHtml(itemTitle),
              isVideo: true,
              contentUrl: streamUrl,
              thumbnailUrl: posterUrl,
              albumId: albumId,
              pageUrl: albumUrl,
            ));
          }
        }
      }

      // 2. All Photo Elements (data-src, data-original, or direct uploads src)
      final imgRegex = RegExp(
        r"""(?:data-src|data-original|data-lazy|src)=["'](https?:\/\/[^"'\s]+\/uploads\/[^"'\s]+\.(?:jpe?g|webp|png))["']""",
        caseSensitive: false,
      );
      for (final im in imgRegex.allMatches(html)) {
        final thumbUrl = _normalizeUrl(im.group(1) ?? '');
        if (thumbUrl.isEmpty ||
            thumbUrl.contains('default.svg') ||
            thumbUrl.contains('share.svg') ||
            thumbUrl.contains('/assets/img/icons/')) {
          continue;
        }

        final fullImgUrl = thumbUrl.replaceAll('/thumb/', '/');
        if (!seenMediaUrls.contains(fullImgUrl) && !seenMediaUrls.contains(thumbUrl)) {
          seenMediaUrls.add(fullImgUrl);
          seenMediaUrls.add(thumbUrl);
          items.add(HotPicMediaItem(
            id: 'img_${albumId}_${items.length}',
            title: 'Photo ${items.where((it) => !it.isVideo).length + 1}',
            isVideo: false,
            contentUrl: fullImgUrl,
            thumbnailUrl: thumbUrl,
            albumId: albumId,
            pageUrl: albumUrl,
          ));
        }
      }
    }

    // ── Secondary Source D: Schema.org Collection JSON-LD Fallback ───────────
    if (items.isEmpty) {
      final ldJsonRegex = RegExp(
        r"""<script[^>]*type=["']application\/ld\+json["'][^>]*>\s*([\[\{][\s\S]*?[\]\}])\s*<\/script>""",
        caseSensitive: false,
      );
      final ldMatch = ldJsonRegex.firstMatch(html);

      if (ldMatch != null) {
        try {
          final rawJson = ldMatch.group(1) ?? '{}';
          final dynamic parsed = jsonDecode(rawJson);
          final List dataList = parsed is List ? parsed : [parsed];

          for (final data in dataList) {
            if (data is! Map) continue;

            if (albumTitle.isEmpty) {
              albumTitle = _sanitizeHtml(
                data['name']?.toString() ?? data['headline']?.toString() ?? '',
              );
            }
            if (description.isEmpty) description = data['description']?.toString() ?? '';
            if (datePublished.isEmpty) datePublished = data['datePublished']?.toString() ?? '';

            final authorObj = data['author'];
            if (uploader.isEmpty) {
              if (authorObj is Map) {
                uploader = authorObj['name']?.toString() ?? '';
              } else if (authorObj is String) {
                uploader = authorObj;
              }
            }

            // Video Objects
            final rawVideo = data['video'];
            final List videoList = rawVideo is List
                ? rawVideo
                : (rawVideo is Map ? [rawVideo] : []);

            for (int i = 0; i < videoList.length; i++) {
              final v = videoList[i];
              if (v is Map) {
                final contentUrl = _normalizeUrl(v['contentUrl']?.toString() ?? v['embedUrl']?.toString() ?? '');
                var thumbUrl = _normalizeUrl(v['thumbnailUrl']?.toString() ?? '');
                final name = v['name']?.toString() ?? 'Video ${i + 1}';

                if (contentUrl.isNotEmpty && !seenMediaUrls.contains(contentUrl)) {
                  seenMediaUrls.add(contentUrl);
                  if (thumbUrl.isEmpty || thumbUrl.contains('hotpic2.cc') || RegExp(r'HPT\d+\.').hasMatch(thumbUrl)) {
                    thumbUrl = DomainResolverService.buildHotPicThumbnailUrl(contentUrl);
                  }
                  items.add(HotPicMediaItem(
                    id: 'vid_${albumId}_${items.length}',
                    title: name,
                    isVideo: true,
                    contentUrl: contentUrl,
                    thumbnailUrl: thumbUrl.isNotEmpty ? thumbUrl : contentUrl,
                    albumId: albumId,
                    pageUrl: albumUrl,
                  ));
                }
              }
            }

            // Image Objects
            final rawImage = data['image'];
            final List imageList = rawImage is List
                ? rawImage
                : (rawImage is Map ? [rawImage] : []);

            for (int i = 0; i < imageList.length; i++) {
              final img = imageList[i];
              if (img is Map) {
                final contentUrl = _normalizeUrl(img['contentUrl']?.toString() ?? img['url']?.toString() ?? '');
                var thumbUrl = _normalizeUrl(img['thumbnailUrl']?.toString() ?? '');
                final name = img['name']?.toString() ?? 'Photo ${i + 1}';

                if (contentUrl.isNotEmpty && !seenMediaUrls.contains(contentUrl)) {
                  seenMediaUrls.add(contentUrl);
                  if (thumbUrl.isEmpty || thumbUrl.contains('hotpic2.cc') || RegExp(r'HPT\d+\.').hasMatch(thumbUrl)) {
                    thumbUrl = DomainResolverService.buildHotPicThumbnailUrl(contentUrl);
                  }
                  items.add(HotPicMediaItem(
                    id: 'img_${albumId}_${items.length}',
                    title: name,
                    isVideo: false,
                    contentUrl: contentUrl,
                    thumbnailUrl: thumbUrl.isNotEmpty ? thumbUrl : contentUrl,
                    albumId: albumId,
                    pageUrl: albumUrl,
                  ));
                }
              }
            }
          }
        } catch (e) {
          debugPrint("Error parsing JSON-LD in album detail: $e");
        }
      }
    }

    // ── Exclusive Drops Check: ONLY if zero items were extracted from the album ──
    if (items.isEmpty) {
      final bool isLocked = html.contains('id="exCount"') ||
          html.contains('data-release=') ||
          html.contains('Log in to view') ||
          (html.contains('EXCLUSIVE DROP') && html.contains('&#128274;'));

      if (isLocked) {
        debugPrint("HotPic album $albumId is a locked exclusive drop");

        String coverUrl = '';
        final bgMatch = RegExp(r"""background:\s*url\(['"]([^'"]+)['"]\)""").firstMatch(html);
        if (bgMatch != null) {
          coverUrl = _normalizeUrl(bgMatch.group(1)!);
        }
        if (coverUrl.isEmpty) {
          final imgM = RegExp(r"""<img[^>]*src=["']([^"'\s]+)["']""").firstMatch(html);
          if (imgM != null && !imgM.group(1)!.contains('.svg')) {
            coverUrl = _normalizeUrl(imgM.group(1)!);
          }
        }

        final releaseM = RegExp(r"""data-release=["'](\d+)["']""").firstMatch(html);
        final int? releaseTimestamp = releaseM != null ? int.tryParse(releaseM.group(1)!) : null;

        final albumItem = HotPicAlbumItem(
          id: albumId,
          title: albumTitle.isNotEmpty ? albumTitle : 'Exclusive Drop',
          url: albumUrl,
          coverUrl: coverUrl,
          uploader: uploader.isNotEmpty ? uploader : 'HotPic Exclusive',
          isLocked: true,
          lockReason: 'Exclusive Drop (Requires HotPic Membership or Unlocks via Countdown)',
          releaseTimestamp: releaseTimestamp,
        );

        return HotPicAlbumDetail(
          album: albumItem,
          items: const [],
          description: description,
        );
      }
    }

    // Extract Title from h1 if JSON-LD title is empty
    if (albumTitle.isEmpty) {
      final h1Match = RegExp(r"""<h1[^>]*>([\s\S]*?)<\/h1>""", caseSensitive: false).firstMatch(html);
      if (h1Match != null) {
        albumTitle = _sanitizeHtml(h1Match.group(1) ?? '');
      }
    }

    if (albumTitle.isEmpty && items.isNotEmpty) {
      albumTitle = items.first.title;
    }

    // Extract Tags
    final List<String> tags = [];
    final tagMatches = RegExp(r"""href=["']\/(?:t|tag)\/([^"'\s]+)["']""", caseSensitive: false).allMatches(html);
    for (final tm in tagMatches) {
      final t = tm.group(1)?.trim() ?? '';
      if (t.isNotEmpty && !tags.contains(t)) {
        tags.add(t);
      }
    }

    // Extract Views
    final viewsMatch = RegExp(r"""views\.svg[^>]*>[\s\S]*?<span[^>]*>\s*([^\s<]+)""", caseSensitive: false).firstMatch(html);
    final views = viewsMatch?.group(1)?.trim() ?? '0';

    // Extract Likes
    final likesMatch = RegExp(
      'id=["\']${RegExp.escape(albumId)}_vote["\']>\\s*([^\\s<]+)',
      caseSensitive: false,
    ).firstMatch(html);
    final likes = likesMatch?.group(1)?.trim() ?? '0';

    // Extract Uploader if not found
    if (uploader.isEmpty) {
      final uploaderMatch = RegExp(r"""href=["']\/(?:u|user)\/([^"'\s]+)["']""", caseSensitive: false).firstMatch(html);
      uploader = uploaderMatch?.group(1)?.trim() ?? '';
    }
    if (uploader.isEmpty) {
      uploader = 'HotPic Creator';
    }

    String coverUrl = '';
    for (final it in items) {
      if (it.thumbnailUrl.isNotEmpty && !it.thumbnailUrl.contains('default.svg')) {
        coverUrl = it.thumbnailUrl;
        break;
      }
    }
    if (coverUrl.isEmpty) {
      for (final it in items) {
        if (!it.isVideo && it.contentUrl.isNotEmpty) {
          coverUrl = it.contentUrl;
          break;
        }
      }
    }

    String mainVideoUrl = '';
    final videoItems = items.where((i) => i.isVideo);
    if (videoItems.isNotEmpty) {
      mainVideoUrl = videoItems.first.contentUrl;
    }

    final albumItem = HotPicAlbumItem(
      id: albumId,
      title: albumTitle.isNotEmpty ? albumTitle : 'HotPic Album',
      url: albumUrl,
      coverUrl: coverUrl,
      videoUrl: mainVideoUrl,
      hasVideo: items.any((i) => i.isVideo),
      photosCount: items.where((i) => !i.isVideo).length,
      videosCount: items.where((i) => i.isVideo).length,
      likes: likes,
      views: views,
      uploader: uploader,
      date: datePublished,
      tags: tags,
    );

    return HotPicAlbumDetail(
      album: albumItem,
      items: items,
      tags: tags,
      description: description,
    );
  }

  // ── 4. IMPORT ALBUM DIRECTLY INTO IN-APP USER ALBUM ────────────────────────

  /// Imports an entire HotPic album directly into the user's In-App Private Album Library
  Future<bool> importAlbumIntoApp(
    BuildContext context,
    HotPicAlbumDetail detail, {
    AlbumModel? targetAlbum,
  }) async {
    try {
      final authProv = context.read<AuthProvider>();
      final albumProv = context.read<AlbumProvider>();
      final linkProv = context.read<LinkProvider>();
      final user = authProv.userModel;

      final rawTitle = detail.album.title.trim().isNotEmpty
          ? detail.album.title
          : 'HotPic Album';
      final cleanAlbumTitle = StringUtils.cleanMediaTitle(rawTitle);

      // Resolve a crisp non-mp4 cover URL
      String resolvedCover = detail.album.coverUrl.trim();
      if (resolvedCover.isEmpty || resolvedCover.toLowerCase().endsWith('.mp4')) {
        for (final it in detail.items) {
          final t = it.thumbnailUrl.trim();
          if (t.isNotEmpty && !t.toLowerCase().endsWith('.mp4')) {
            resolvedCover = t;
            break;
          }
        }
      }
      if (resolvedCover.startsWith('/')) {
        resolvedCover = 'https://videos.kiwi99.space$resolvedCover';
      }

      AlbumModel destinationAlbum;

      if (targetAlbum != null) {
        destinationAlbum = targetAlbum;
      } else {
        // Reuse existing private album with the same title if already saved
        final existing = albumProv.userAlbums.where((a) =>
            !a.isPublic &&
            a.title.trim().toLowerCase() == cleanAlbumTitle.toLowerCase()).firstOrNull;
        if (existing != null) {
          destinationAlbum = existing;
        } else {
          final created = await albumProv.createAlbum(
            title: cleanAlbumTitle,
            description: "Private HotPic Collection • ${detail.items.length} items",
            userId: user.uid,
            userName: user.displayName.isNotEmpty ? user.displayName : 'Me',
            userAvatar: user.photoUrl,
            isPublic: false,
            coverUrl: resolvedCover,
          );
          destinationAlbum = created;
        }
      }

      // Convert items into LinkModel entries (skipping duplicates already in album/library)
      int addedCount = 0;
      int videoIndex = 0;
      int photoIndex = 0;
      final List<String> addedLinkIds = [];
      final List<LinkModel> addedLinks = [];

      for (final item in detail.items) {
        final itemUrl = item.contentUrl.isNotEmpty ? item.contentUrl : detail.album.url;
        final existingLink = linkProv.allRawLinks
            .where((l) => l.albumId == destinationAlbum.id && l.originalUrl == itemUrl)
            .firstOrNull;
        if (existingLink != null) {
          if (!addedLinkIds.contains(existingLink.id)) {
            addedLinkIds.add(existingLink.id);
            addedLinks.add(existingLink);
          }
          continue;
        }

        String itemTitle;
        final rawItemTitle = item.title.trim();
        final isNumericOnlyTitle = rawItemTitle.isEmpty ||
            RegExp(r'^[\d\s_\-]+$').hasMatch(rawItemTitle);
        if (!isNumericOnlyTitle) {
          itemTitle = StringUtils.cleanMediaTitle(rawItemTitle);
        } else if (item.isVideo) {
          videoIndex++;
          itemTitle = detail.videoCount > 1
              ? "$cleanAlbumTitle • Video $videoIndex"
              : cleanAlbumTitle;
        } else {
          photoIndex++;
          itemTitle = detail.imageCount > 1
              ? "$cleanAlbumTitle • Photo $photoIndex"
              : cleanAlbumTitle;
        }

        final newLink = LinkModel(
          id: 'hp_${detail.album.id}_${item.id}_${DateTime.now().millisecondsSinceEpoch}_$addedCount',
          userId: user.uid,
          userName: detail.album.uploader.isNotEmpty ? detail.album.uploader : 'HotPic',
          title: itemTitle,
          originalUrl: itemUrl,
          extractedMp4Url: item.isVideo ? item.contentUrl : null,
          thumbnailUrl: item.thumbnailUrl.isNotEmpty ? item.thumbnailUrl : resolvedCover,
          category: 'HotPic / $cleanAlbumTitle',
          albumId: destinationAlbum.id,
          albumName: destinationAlbum.title,
          createdAt: DateTime.now(),
          isPublic: false, // Strictly Private
          isImage: !item.isVideo,
        );

        await linkProv.addLink(newLink);
        addedLinkIds.add(newLink.id);
        addedLinks.add(newLink);
        addedCount++;
      }

      // Persist updated linkIds & cache links on destinationAlbum so AlbumDetailScreen always shows all items
      if (addedLinkIds.isNotEmpty) {
        final mergedLinkIds = <String>{
          ...destinationAlbum.linkIds,
          ...addedLinkIds,
        }.toList();
        final updatedAlbum = destinationAlbum.copyWith(
          linkIds: mergedLinkIds,
          coverUrl: destinationAlbum.coverUrl.isNotEmpty
              ? destinationAlbum.coverUrl
              : resolvedCover,
        );
        await albumProv.updateAlbum(updatedAlbum);
        albumProv.cacheAlbumLinks(destinationAlbum.id, addedLinks);
      }

      if (context.mounted) {
        InAppNotification.show(
          context,
          title: "Album Saved 🔒",
          message: addedCount > 0
              ? "Saved '$cleanAlbumTitle' ($addedCount items) to Private Albums"
              : "'$cleanAlbumTitle' is already up to date in Private Albums",
          type: NotificationType.success,
        );
      }
      return true;
    } catch (e) {
      debugPrint("Import album error: $e");
      if (context.mounted) {
        InAppNotification.show(
          context,
          title: "Save Failed",
          message: e.toString(),
          type: NotificationType.error,
        );
      }
      return false;
    }
  }

  /// Directly saves a HotPic album (or standalone video post) as a Private Album in 1 tap
  Future<bool> saveAlbumDirectly(
    BuildContext context,
    HotPicAlbumItem album,
  ) async {
    try {
      if (album.url.isNotEmpty && !album.url.toLowerCase().endsWith('.mp4')) {
        final detail = await fetchAlbumDetail(album.url);
        if (detail != null && detail.items.isNotEmpty && context.mounted) {
          return await importAlbumIntoApp(context, detail);
        }
      }
      if (!context.mounted) return false;
      final fallbackItem = HotPicMediaItem(
        id: album.id,
        title: album.title,
        contentUrl: album.videoUrl.isNotEmpty ? album.videoUrl : album.url,
        thumbnailUrl: album.coverUrl,
        isVideo: album.hasVideo || album.videoUrl.isNotEmpty,
      );
      final detail = HotPicAlbumDetail(
        album: album,
        items: [fallbackItem],
      );
      return await importAlbumIntoApp(context, detail);
    } catch (e) {
      debugPrint("saveAlbumDirectly error: $e");
      return false;
    }
  }

  final Map<String, ({DateTime fetchedAt, List<LinkModel> items})> _recCache = {};

  /// Fetches recommended playable HotPic videos formatted as LinkModel for YouTube recommendation feed.
  /// Uses in-memory cache + parallel fetches (/videos/ feed + optional creator videos) for instant results.
  Future<List<LinkModel>> fetchRecommendedVideos({
    int limit = 24,
    String category = 'Videos',
    String? uploader,
    String? title,
    String? excludeId,
    String? excludeUrl,
  }) async {
    try {
      final cleanUploader = (uploader ?? '').trim();
      final hasRealUploader = cleanUploader.isNotEmpty &&
          cleanUploader.toLowerCase() != 'hotpic' &&
          cleanUploader.toLowerCase() != 'hotpic studio' &&
          cleanUploader.toLowerCase() != 'hotpic_system';

      final cacheKey = '${hasRealUploader ? cleanUploader.toLowerCase() : 'global'}_${category.toLowerCase()}';
      final cached = _recCache[cacheKey];
      List<LinkModel> pool;

      if (cached != null &&
          DateTime.now().difference(cached.fetchedAt) < const Duration(minutes: 5) &&
          cached.items.isNotEmpty) {
        pool = cached.items;
      } else {
        final cleanCat = category.trim();
        final futures = <Future<List<HotPicAlbumItem>>>[
          if (cleanCat.isNotEmpty && cleanCat.toLowerCase() != 'videos' && cleanCat.toLowerCase() != 'all')
            fetchAlbums(page: 1, category: cleanCat),
          fetchAlbums(page: 1, category: 'Videos'),
          fetchAlbums(page: 2, category: 'Videos'),
          if (hasRealUploader) fetchUserVideos(cleanUploader, page: 1),
        ];

        final results = await Future.wait(futures);
        final combined = <HotPicAlbumItem>[];
        for (final batch in results) {
          combined.addAll(batch);
        }

        final seenKeys = <String>{};
        final List<LinkModel> items = [];

        for (final a in combined) {
          if (a.isLocked) continue;
          final directMp4 = a.videoUrl.trim();
          final pageUrl = a.url.trim();
          final playableUrl = directMp4.isNotEmpty ? directMp4 : pageUrl;
          if (playableUrl.isEmpty) continue;

          final itemId = 'hotpic_${a.id}';
          if (seenKeys.contains(itemId) || seenKeys.contains(playableUrl)) {
            continue;
          }
          seenKeys.add(itemId);
          seenKeys.add(playableUrl);

          String thumb = a.coverUrl.trim();
          if (thumb.startsWith('/')) {
            thumb = 'https://videos.kiwi99.space$thumb';
          }
          if (thumb.isEmpty || thumb.endsWith('.mp4')) {
            final uploaderMatch = RegExp(r'/videos/([^/]+)/').firstMatch(
              thumb.isNotEmpty ? thumb : playableUrl,
            );
            final up = uploaderMatch?.group(1) ?? a.uploader;
            final srcForId = thumb.endsWith('.mp4') ? thumb : playableUrl;
            final lastSlash = srcForId.lastIndexOf('/');
            final fileName = lastSlash != -1 ? srcForId.substring(lastSlash + 1) : srcForId;
            final jid = fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
            if (up.isNotEmpty && jid.isNotEmpty) {
              thumb = 'https://videos.kiwi99.space/videos/$up/thumb/$jid.webp';
            }
          }

          String resolvedTitle = _sanitizeHtml(a.title).trim();
          if (resolvedTitle.isEmpty ||
              RegExp(r'^Video\s+[a-zA-Z0-9_-]+$', caseSensitive: false).hasMatch(resolvedTitle)) {
            resolvedTitle = a.uploader.isNotEmpty
                ? '${a.uploader} • Video'
                : 'HotPic Video';
          }

          final resolvedUploader = a.uploader.isNotEmpty ? a.uploader : 'HotPic Studio';

          items.add(LinkModel(
            id: itemId,
            userId: 'hotpic_system',
            userName: resolvedUploader,
            title: resolvedTitle,
            originalUrl: pageUrl.isNotEmpty ? pageUrl : directMp4,
            extractedMp4Url: directMp4.isNotEmpty ? directMp4 : null,
            thumbnailUrl: thumb,
            category: cleanCat.isNotEmpty ? 'HotPic / $cleanCat' : 'HotPic / $resolvedUploader',
            createdAt: DateTime.now(),
            isImage: false,
          ));
        }

        if (items.isNotEmpty) {
          _recCache[cacheKey] = (fetchedAt: DateTime.now(), items: items);
        }
        pool = items;
      }

      return pool
          .where((item) {
            if (excludeId != null && excludeId.isNotEmpty && item.id == excludeId) {
              return false;
            }
            if (excludeUrl != null &&
                excludeUrl.isNotEmpty &&
                (item.originalUrl == excludeUrl || item.extractedMp4Url == excludeUrl)) {
              return false;
            }
            return true;
          })
          .take(limit)
          .toList();
    } catch (e) {
      debugPrint("HotPic fetchRecommendedVideos error: $e");
      return [];
    }
  }

  /// Fast client-side and Go Server extractor for HotPic video pages or direct video URLs
  Future<ExtractionResult?> extractSingleVideo(String rawUrl) async {
    final clean = rawUrl.trim();
    if (clean.isEmpty) return null;

    // ── FAST-PATH 0: Direct Playable Media Stream (.mp4 / /videos/ / /uploads/) -> 0ms INSTANT
    final lower = clean.toLowerCase();
    if (lower.endsWith('.mp4') || lower.contains('.mp4?') || clean.startsWith('/videos/') || clean.startsWith('/uploads/')) {
      final streamUrl = DomainResolverService.buildHotPicFullUrl(clean);
      final uploaderMatch = RegExp(r'/videos/([^/]+)/').firstMatch(streamUrl);
      final uploader = uploaderMatch?.group(1) ?? 'HotPic';
      final fileName = streamUrl.split('/').last.split('?').first;
      final jid = fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
      final thumb = uploader != 'HotPic' && jid.isNotEmpty
          ? 'https://videos.kiwi99.space/videos/$uploader/thumb/$jid.webp'
          : DomainResolverService.buildHotPicThumbnailUrl(streamUrl);

      return ExtractionResult(
        success: true,
        extractedMp4Url: streamUrl,
        title: '$uploader - $jid',
        thumbnailUrl: thumb,
        category: '18+ / Adult',
        headers: const {
          'Referer': 'https://hotpic2.cc/',
          'Origin': 'https://hotpic2.cc',
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        },
        message: 'HotPic stream ready in 0ms ⚡',
      );
    }

    // ── PRIORITY 1: High-Speed Local In-Memory HTML Extraction (< 1s, direct device scraping, zero cloud delay)
    try {
      final headers = {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': 'https://hotpic2.cc/',
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      };
      final uri = Uri.parse(clean);
      final response =
          await http.get(uri, headers: headers).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final html = response.body;

        // Extract video tag
        final vMatch =
            RegExp(r"""<video\b[^>]*>""", caseSensitive: false).firstMatch(html);
        String streamSrc = '';
        String jid = '';
        String title = '';
        String poster = '';

        if (vMatch != null) {
          final vTag = vMatch.group(0) ?? '';
          final srcM =
              RegExp(r"""src=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
          final jidM =
              RegExp(r"""data-jid=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);
          final vtM =
              RegExp(r"""data-vt=["']([^"']+)["']""", caseSensitive: false).firstMatch(vTag);
          final posterM =
              RegExp(r"""poster=["']([^"'\s]+)["']""", caseSensitive: false).firstMatch(vTag);

          streamSrc = _normalizeUrl(srcM?.group(1) ?? '');
          jid = jidM?.group(1) ?? '';
          title = _sanitizeHtml(vtM?.group(1) ?? '');
          poster = _normalizeUrl(posterM?.group(1) ?? '');
        }

        if (poster.isEmpty) {
          final postImgM = RegExp(
            r"""<img[^>]*class=["'][^"']*post_thumbnail[^"']*["'][^>]*src=["']([^"'\s]+)["']""",
            caseSensitive: false,
          ).firstMatch(html);
          if (postImgM != null) {
            poster = _normalizeUrl(postImgM.group(1) ?? '');
          }
        }

        if (title.isEmpty) {
          final overlayM = RegExp(
            r"""class=["'][^"']*overlay_content[^"']*["'][^>]*>[\s\S]*?<a[^>]*>([\s\S]*?)<\/a>""",
            caseSensitive: false,
          ).firstMatch(html);
          if (overlayM != null) {
            title = _sanitizeHtml(overlayM.group(1) ?? '');
          }
        }

        if (title.isEmpty) {
          final titleTagM = RegExp(r"""<title[^>]*>(.*?)<\/title>""", caseSensitive: false)
              .firstMatch(html);
          if (titleTagM != null) {
            title = _sanitizeHtml(titleTagM.group(1) ?? '')
                .replaceAll(RegExp(r'\s*[-|–]\s*HotPic.*$', caseSensitive: false), '');
          }
        }

        // Fallback: direct media URL in page
        if (streamSrc.isEmpty) {
          final directM = RegExp(
            r"""https?:\/\/[^\s"'<>]+\.(?:mp4|m3u8)(?:\?[^\s"'<>]*)?""",
            caseSensitive: false,
          ).firstMatch(html);
          if (directM != null) {
            streamSrc = directM.group(0) ?? '';
          }
        }

        if (streamSrc.isNotEmpty) {
          streamSrc = _normalizeUrl(streamSrc);

          final uploaderMatch = RegExp(r'/videos/([^/]+)/').firstMatch(streamSrc);
          final uploader = uploaderMatch?.group(1) ?? '';

          if (jid.isEmpty) {
            final lastSlash = streamSrc.lastIndexOf('/');
            final fileName =
                lastSlash != -1 ? streamSrc.substring(lastSlash + 1) : streamSrc;
            jid = fileName.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
          }

          if (poster.isEmpty && uploader.isNotEmpty && jid.isNotEmpty) {
            poster = 'https://videos.kiwi99.space/videos/$uploader/thumb/$jid.webp';
          }

          if (title.isEmpty) {
            title = uploader.isNotEmpty ? '$uploader - $jid' : 'HotPic Video $jid';
          }

          return ExtractionResult(
            success: true,
            extractedMp4Url: streamSrc,
            title: title,
            thumbnailUrl: poster.isNotEmpty ? poster : streamSrc,
            category: '18+ / Adult',
            headers: const {
              'Referer': 'https://hotpic2.cc/',
              'Origin': 'https://hotpic2.cc',
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            },
            message: 'HotPic video extracted in 0.5s ⚡',
          );
        }
      }
    } catch (e) {
      debugPrint("extractSingleVideo local extraction fallback: $e");
    }

    // ── PRIORITY 2: Go Backend Extractor Fallback (Quick 2.5s timeout)
    try {
      final backendRes = await BackendExtractorService.extract(clean)
          .timeout(const Duration(milliseconds: 2500));
      if (backendRes.success &&
          backendRes.extractedMp4Url != null &&
          backendRes.extractedMp4Url!.isNotEmpty) {
        return backendRes.copyWith(
          category: backendRes.category?.isNotEmpty == true ? backendRes.category : '18+ / Adult',
          headers: {
            'Referer': 'https://hotpic2.cc/',
            'Origin': 'https://hotpic2.cc',
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            if (backendRes.headers != null) ...backendRes.headers!,
          },
          message: 'HotPic video extracted via Go Engine ⚡',
        );
      }
    } catch (e) {
      debugPrint("HotPic Go backend extraction error: $e");
    }

    return null;
  }

  // ── 5. UTILITY & NORMALIZATION ─────────────────────────────────────────────

  String _normalizeUrl(String url) {
    String u = url.trim();
    if (u.isEmpty) return '';
    if (u.startsWith('//')) return 'https:$u';
    // Creator video feeds (/videos/...) are hosted directly on videos.kiwi99.space
    if (u.startsWith('/videos/')) return 'https://videos.kiwi99.space$u';
    // Album uploads (/uploads/...) are hosted on activeCdnDomain
    if (u.startsWith('/uploads/')) return '${DomainResolverService.activeCdnDomain}$u';
    if (u.startsWith('http://') || u.startsWith('https://')) {
      final lower = u.toLowerCase();
      if (lower.contains('hotpic') && lower.contains('/videos/')) {
        final vIdx = u.indexOf('/videos/');
        if (vIdx != -1) return 'https://videos.kiwi99.space${u.substring(vIdx)}';
      }
      if (lower.contains('hotpic') && lower.contains('/uploads/')) {
        final uIdx = u.indexOf('/uploads/');
        if (uIdx != -1) return '${DomainResolverService.activeCdnDomain}${u.substring(uIdx)}';
      }
      return u;
    }
    if (u.startsWith('/')) return '$activeBaseUrl$u';
    return u;
  }

  String _sanitizeHtml(String text) {
    if (text.isEmpty) return '';
    return text
        .replaceAll(RegExp(r'&lt;iframe[\s\S]*?&gt;', caseSensitive: false), '')
        .replaceAll(RegExp(r'<iframe[\s\S]*?<\/iframe>', caseSensitive: false), '')
        .replaceAll(RegExp(r'&lt;[^&]*&gt;', caseSensitive: false), '')
        .replaceAll(RegExp(r'<[^>]*>', caseSensitive: false), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'<[^>]*>', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

}

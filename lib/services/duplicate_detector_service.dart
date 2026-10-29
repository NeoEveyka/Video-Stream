import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../models/album_model.dart';
import '../models/existing_video_match.dart';
import '../models/link_model.dart';
import '../providers/album_provider.dart';
import '../providers/link_provider.dart';
import 'cloudflare_db_service.dart';

class DuplicateDetectorService {

  /// Normalize any video URL into a canonical comparison key.
  /// Handles YouTube (watch, shorts, embed, youtu.be), Pornhub (viewkey), XVideos (ID),
  /// Dailymotion, Vimeo, IndianSexStories, and strips tracking/referral parameters.
  static String normalizeUrl(String rawUrl) {
    if (rawUrl.trim().isEmpty) return '';
    try {
      String clean = rawUrl.trim();

      // Extract raw link if contained in string
      final urlMatch = RegExp(r'https?://[^\s]+', caseSensitive: false).firstMatch(clean);
      if (urlMatch != null) {
        clean = urlMatch.group(0)!;
      }

      clean = clean.split('#').first.replaceAll(RegExp(r'/+$'), '').toLowerCase();

      final uri = Uri.parse(clean);
      final host = uri.host.replaceFirst(RegExp(r'^(?:www\.|m\.)'), '');
      String path = uri.path.replaceAll(RegExp(r'/+$'), '');

      // 1. YouTube normalization
      if (host.contains('youtube') || host.contains('youtu.be')) {
        final ytId = YoutubePlayer.convertUrlToId(rawUrl);
        if (ytId != null && ytId.isNotEmpty) {
          return 'yt_$ytId';
        }
        final v = uri.queryParameters['v'];
        if (v != null && v.isNotEmpty) {
          return 'yt_$v';
        }
        final shortsMatch = RegExp(r'/(?:shorts|embed|v|live)/([a-zA-Z0-9_-]+)').firstMatch(path);
        if (shortsMatch != null) {
          return 'yt_${shortsMatch.group(1)}';
        }
        if (host.contains('youtu.be')) {
          final id = path.replaceFirst('/', '');
          if (id.isNotEmpty) return 'yt_$id';
        }
      }

      // 2. Pornhub normalization
      if (host.contains('pornhub')) {
        final vk = uri.queryParameters['viewkey'];
        if (vk != null && vk.isNotEmpty) {
          return 'ph_$vk';
        }
      }

      // 2b. PimpBunny normalization
      if (host.contains('pimpbunny')) {
        final m = RegExp(r'/videos/([^/]+)').firstMatch(path);
        if (m != null) return 'pb_${m.group(1)}';
      }

      // 2c. xHamster normalization
      if (host.contains('xhamster') || host.contains('xhwide')) {
        final m = RegExp(r'/videos/([^/]+)').firstMatch(path);
        if (m != null) return 'xh_${m.group(1)}';
      }

      // 3. XVideos normalization
      if (host.contains('xvideos')) {
        final xvMatch = RegExp(r'video(\d+)').firstMatch(path);
        if (xvMatch != null) return 'xv_${xvMatch.group(1)}';
      }

      // 4. Dailymotion normalization
      if (host.contains('dailymotion') || host.contains('dai.ly')) {
        if (host.contains('dai.ly')) {
          final id = path.replaceFirst('/', '');
          if (id.isNotEmpty) return 'dm_$id';
        }
        final dmMatch = RegExp(r'/video/([a-zA-Z0-9]+)').firstMatch(path);
        if (dmMatch != null) return 'dm_${dmMatch.group(1)}';
      }

      // 5. Vimeo normalization
      if (host.contains('vimeo')) {
        final vimMatch = RegExp(r'/(\d+)').firstMatch(path);
        if (vimMatch != null) return 'vimeo_${vimMatch.group(1)}';
      }

      // 6. IndianSexStories normalization
      if (host.contains('indiansexstories')) {
        final segments = path.split('/').where((s) => s.isNotEmpty).toList();
        final slug = segments.isNotEmpty ? segments.last : path;
        return 'iss_$slug';
      }

      // 6b. PimpBunny normalization
      if (host.contains('pimpbunny')) {
        final segments = path.split('/').where((s) => s.isNotEmpty).toList();
        final slug = segments.isNotEmpty ? segments.last : path;
        return 'pb_$slug';
      }

      // 7. Generic URL normalization: strip common dynamic tracking parameters
      final allowedParams = <String, String>{};
      uri.queryParameters.forEach((key, value) {
        final kLower = key.toLowerCase();
        if (!kLower.startsWith('utm_') &&
            kLower != 'ref' &&
            kLower != 'fbclid' &&
            kLower != 'igshid' &&
            kLower != 'feature' &&
            kLower != 's' &&
            kLower != 't' &&
            kLower != 'si' &&
            kLower != 'origin' &&
            kLower != 'timestamp') {
          allowedParams[key] = value;
        }
      });

      final sortedQuery = allowedParams.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final queryString = sortedQuery.map((e) => '${e.key}=${e.value}').join('&');

      return '$host$path${queryString.isNotEmpty ? '?$queryString' : ''}';
    } catch (_) {
      return rawUrl.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
    }
  }

  /// Deep duplicate analysis: Searches across in-memory links, all albums/folders,
  /// and database to see if this video already exists.
  /// If found, resolves the complete folder breadcrumb hierarchy.
  static Future<ExistingVideoMatch?> detectDuplicate(
    BuildContext context,
    String rawUrl, {
    String? mp4Url,
    List<LinkModel>? extraLinks,
    bool checkRemoteDatabase = true,
    bool checkRemoteFirestore = true,
  }) async {
    final shouldCheckRemote = checkRemoteDatabase && checkRemoteFirestore;
    final cleanInputUrl = normalizeUrl(rawUrl);
    final cleanInputMp4 = mp4Url != null ? normalizeUrl(mp4Url) : '';

    if (cleanInputUrl.isEmpty && cleanInputMp4.isEmpty) return null;

    final linkProvider = Provider.of<LinkProvider>(context, listen: false);
    final albumProvider = Provider.of<AlbumProvider>(context, listen: false);

    bool matches(LinkModel link) {
      final orig = normalizeUrl(link.originalUrl);
      final mp4 = normalizeUrl(link.extractedMp4Url ?? '');

      if (cleanInputUrl.isNotEmpty) {
        if (orig == cleanInputUrl) return true;
        if (mp4.isNotEmpty && mp4 == cleanInputUrl) return true;
        if (link.originalUrl.trim().toLowerCase() == rawUrl.trim().toLowerCase()) return true;
      }
      if (cleanInputMp4.isNotEmpty) {
        if (mp4 == cleanInputMp4) return true;
        if (orig.isNotEmpty && orig == cleanInputMp4) return true;
      }
      return false;
    }

    LinkModel? foundLink;

    // 1. Check extra links provided (e.g. current dialog links)
    if (extraLinks != null) {
      for (final l in extraLinks) {
        if (matches(l)) {
          foundLink = l;
          break;
        }
      }
    }

    // 2. Check all LinkProvider streams (public, uploaded, saved, history)
    if (foundLink == null) {
      for (final l in linkProvider.allRawLinks) {
        if (matches(l)) {
          foundLink = l;
          break;
        }
      }
    }

    // 3. Check all cached album links in AlbumProvider
    if (foundLink == null) {
      for (final album in albumProvider.accessibleAlbums) {
        final cachedLinks = albumProvider.getCachedLinks(album.id);
        if (cachedLinks != null) {
          for (final l in cachedLinks) {
            if (matches(l)) {
              foundLink = l;
              break;
            }
          }
        }
        if (foundLink != null) break;
      }
    }

    // 4. Remote database query fallback if not found in memory
    if (foundLink == null && shouldCheckRemote) {
      try {
        final remoteMatches = await CloudflareDbService.instance.findLinksByUrl(rawUrl);
        if (remoteMatches.isNotEmpty) {
          for (final l in remoteMatches) {
            if (matches(l)) {
              foundLink = l;
              break;
            }
          }
        }
      } catch (_) {}
    }

    if (foundLink == null) return null;

    // ── Folder / Subfolder Hierarchy Resolution ──
    AlbumModel? targetAlbum;

    // A. Check if link explicitly contains albumId
    if (foundLink.albumId != null && foundLink.albumId!.isNotEmpty) {
      targetAlbum = albumProvider.getAlbumById(foundLink.albumId!);
    }

    // B. If not on link, search all accessible albums for link.id in album.linkIds
    if (targetAlbum == null) {
      for (final a in albumProvider.accessibleAlbums) {
        if (a.linkIds.contains(foundLink.id)) {
          targetAlbum = a;
          break;
        }
      }
    }

    // C. Resolve folder breadcrumbs ancestor chain (from root to target)
    final List<AlbumModel> breadcrumbs = [];
    if (targetAlbum != null) {
      breadcrumbs.add(targetAlbum);
      String? currentParentId = targetAlbum.parentAlbumId;
      final Set<String> visited = {targetAlbum.id};

      while (currentParentId != null && currentParentId.trim().isNotEmpty) {
        if (visited.contains(currentParentId)) break; // prevent cyclic
        visited.add(currentParentId);

        final parent = albumProvider.getAlbumById(currentParentId);
        if (parent != null) {
          breadcrumbs.insert(0, parent); // Prepend to build root -> leaf
          currentParentId = parent.parentAlbumId;
        } else {
          break;
        }
      }
    }

    final bool isDirect = targetAlbum == null;
    final String locationDisplay = isDirect
        ? "Direct Upload (Main Library)"
        : breadcrumbs.map((a) => a.title).join('  ›  ');

    return ExistingVideoMatch(
      link: foundLink,
      album: targetAlbum,
      folderBreadcrumbs: breadcrumbs,
      isDirectUpload: isDirect,
      locationDisplay: locationDisplay,
    );
  }
}

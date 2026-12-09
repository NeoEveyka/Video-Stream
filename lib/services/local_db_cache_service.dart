import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/link_model.dart';
import '../models/album_model.dart';

/// Ultra-Fast 0ms Local Storage Cache Engine for Public Feed, User Links & Albums
class LocalDbCacheService {
  static final LocalDbCacheService instance = LocalDbCacheService._internal();
  LocalDbCacheService._internal();

  static Directory? _cacheDir;
  final Map<String, List<LinkModel>> _memoryLinksCache = {};
  final Map<String, List<AlbumModel>> _memoryAlbumsCache = {};

  static Future<Directory> _getCacheDirectory() async {
    if (_cacheDir != null) return _cacheDir!;
    final appDocDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDocDir.path, 'LinkStream_Db_Cache'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _cacheDir = dir;
    return dir;
  }

  /// Warm up cache on app startup
  Future<void> prewarm() async {
    try {
      await loadLinks('public');
      await loadAlbums('public');
      await loadAlbums('user');
    } catch (_) {}
  }

  // ── Links Cache ─────────────────────────────────────────────────────────────

  Future<List<LinkModel>> loadLinks(String key) async {
    if (_memoryLinksCache.containsKey(key) && _memoryLinksCache[key]!.isNotEmpty) {
      return _memoryLinksCache[key]!;
    }
    try {
      final dir = await _getCacheDirectory();
      final file = File(p.join(dir.path, 'links_$key.json'));
      if (await file.exists()) {
        final content = await file.readAsString();
        final List<dynamic> jsonList = jsonDecode(content);
        var list = jsonList
            .map((item) => LinkModel.fromMap(
                  Map<String, dynamic>.from(item),
                  item['id']?.toString() ?? '',
                ))
            .where((l) => !LinkModel.isTempId(l.id) && (key != 'public' || l.isPublic))
            .toList();
        _memoryLinksCache[key] = list;
        return list;
      }
    } catch (e) {
      debugPrint("Load cached links error ($key): $e");
    }
    return [];
  }

  Future<void> saveLinks(String key, List<LinkModel> links) async {
    final toSave = links
        .where((l) => !LinkModel.isTempId(l.id) && (key != 'public' || l.isPublic))
        .toList();
    _memoryLinksCache[key] = toSave;
    try {
      final dir = await _getCacheDirectory();
      final file = File(p.join(dir.path, 'links_$key.json'));
      final jsonList = toSave.map((l) => l.toMap()).toList();
      await file.writeAsString(jsonEncode(jsonList));
    } catch (e) {
      debugPrint("Save cached links error ($key): $e");
    }
  }

  /// Completely removes a link from all memory cache lists and persistent JSON files on disk
  Future<void> removeLinkFromAllCaches(String linkId) async {
    await removeLinksFromAllCaches({linkId});
  }

  /// Completely removes multiple links from all memory cache lists and persistent JSON files on disk in one pass
  Future<void> removeLinksFromAllCaches(Set<String> linkIds) async {
    if (linkIds.isEmpty) return;
    for (final key in _memoryLinksCache.keys) {
      _memoryLinksCache[key]?.removeWhere((l) => linkIds.contains(l.id));
    }
    try {
      final dir = await _getCacheDirectory();
      final entities = dir.listSync();
      for (final entity in entities) {
        if (entity is File && entity.path.contains('links_') && entity.path.endsWith('.json')) {
          try {
            final content = await entity.readAsString();
            final List<dynamic> jsonList = jsonDecode(content);
            final initialLen = jsonList.length;
            jsonList.removeWhere((item) => item is Map && linkIds.contains(item['id']?.toString()));
            if (jsonList.length != initialLen) {
              await entity.writeAsString(jsonEncode(jsonList));
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint("removeLinksFromAllCaches error: $e");
    }
  }

  List<LinkModel>? getMemoryLinks(String key) => _memoryLinksCache[key];

  // ── Albums Cache ────────────────────────────────────────────────────────────

  Future<List<AlbumModel>> loadAlbums(String key) async {
    if (_memoryAlbumsCache.containsKey(key) && _memoryAlbumsCache[key]!.isNotEmpty) {
      return _memoryAlbumsCache[key]!;
    }
    try {
      final dir = await _getCacheDirectory();
      final file = File(p.join(dir.path, 'albums_$key.json'));
      if (await file.exists()) {
        final content = await file.readAsString();
        final List<dynamic> jsonList = jsonDecode(content);
        final list = jsonList
            .map((item) => AlbumModel.fromMap(
                  Map<String, dynamic>.from(item),
                  item['id']?.toString() ?? '',
                ))
            .toList();
        _memoryAlbumsCache[key] = list;
        return list;
      }
    } catch (e) {
      debugPrint("Load cached albums error ($key): $e");
    }
    return [];
  }

  Future<void> saveAlbums(String key, List<AlbumModel> albums) async {
    _memoryAlbumsCache[key] = albums;
    try {
      final dir = await _getCacheDirectory();
      final file = File(p.join(dir.path, 'albums_$key.json'));
      final jsonList = albums.map((a) => a.toMap()).toList();
      await file.writeAsString(jsonEncode(jsonList));
    } catch (e) {
      debugPrint("Save cached albums error ($key): $e");
    }
  }

  List<AlbumModel>? getMemoryAlbums(String key) => _memoryAlbumsCache[key];

  /// Completely removes an album from all memory cache lists and persistent JSON files on disk
  Future<void> removeAlbumFromAllCaches(String albumId) async {
    for (final key in _memoryAlbumsCache.keys) {
      _memoryAlbumsCache[key]?.removeWhere((a) => a.id == albumId);
    }
    try {
      final dir = await _getCacheDirectory();
      final entities = dir.listSync();
      for (final entity in entities) {
        if (entity is File && entity.path.contains('albums_') && entity.path.endsWith('.json')) {
          try {
            final content = await entity.readAsString();
            final List<dynamic> jsonList = jsonDecode(content);
            final initialLen = jsonList.length;
            jsonList.removeWhere((item) => item is Map && item['id']?.toString() == albumId);
            if (jsonList.length != initialLen) {
              await entity.writeAsString(jsonEncode(jsonList));
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint("removeAlbumFromAllCaches error: $e");
    }
  }
}

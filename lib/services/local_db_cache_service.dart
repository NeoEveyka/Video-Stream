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
            .toList();
        if (key == 'public') {
          list = list.where((l) =>
              l.isPublic &&
              !l.id.startsWith('url_play_') &&
              !l.id.startsWith('temp_') &&
              !l.id.startsWith('hist_') &&
              !l.id.startsWith('auto_play_') &&
              !l.id.startsWith('search_play_')).toList();
        }
        _memoryLinksCache[key] = list;
        return list;
      }
    } catch (e) {
      debugPrint("Load cached links error ($key): $e");
    }
    return [];
  }

  Future<void> saveLinks(String key, List<LinkModel> links) async {
    final toSave = (key == 'public')
        ? links.where((l) =>
            l.isPublic &&
            !l.id.startsWith('url_play_') &&
            !l.id.startsWith('temp_') &&
            !l.id.startsWith('hist_') &&
            !l.id.startsWith('auto_play_') &&
            !l.id.startsWith('search_play_')).toList()
        : links;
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
}

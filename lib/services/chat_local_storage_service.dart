import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/blocked_user_model.dart';
import '../models/direct_chat_message_model.dart';
import '../models/direct_connection_model.dart';
import 'chat_encryption_service.dart';
import 'chat_privacy_service.dart';

class ChatLocalStorageService {
  static const MethodChannel _mediaScannerChannel =
      MethodChannel('video.play.in.link_saver/media_scanner');

  static Directory? _cachedBaseMediaDir;
  static Future<Directory> get _baseMediaDir async {
    if (_cachedBaseMediaDir != null) return _cachedBaseMediaDir!;
    final appDocDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDocDir.path, 'LinkStream_Chat_Media'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _cachedBaseMediaDir = dir;
    return dir;
  }

  /// Fast synchronous check for locally cached media file by filename & type
  static String? getFastCachedFilePath(String filename, DirectMessageType type) {
    if (_cachedBaseMediaDir == null) return null;
    final subFolder = type == DirectMessageType.video
        ? 'videos'
        : (type == DirectMessageType.audio ? 'audio' : 'images');
    final filePath = p.join(_cachedBaseMediaDir!.path, subFolder, filename);
    if (File(filePath).existsSync()) {
      return filePath;
    }
    return null;
  }

  static Future<Directory> get _messagesCacheDir async {
    final appDocDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDocDir.path, 'LinkStream_Chat_Cache'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  /// Trigger Android MediaScanner so file appears instantly in Phone Gallery
  static void scanFileForGallery(String path) {
    if (!Platform.isAndroid) return;
    try {
      _mediaScannerChannel
          .invokeMethod('scanFile', {'path': path})
          .catchError((_) => null);
    } catch (_) {}
  }

  /// Save media item directly to public Android Gallery (Pictures / Movies)
  static Future<String?> saveFileToPublicGallery({
    required Uint8List bytes,
    required String fileName,
    required DirectMessageType type,
  }) async {
    final isVideo = type == DirectMessageType.video;
    final candidateDirs = isVideo
        ? [
            "/storage/emulated/0/Movies/LinkStream",
            "/storage/emulated/0/DCIM/LinkStream",
            "/storage/emulated/0/Download",
          ]
        : [
            "/storage/emulated/0/Pictures/LinkStream",
            "/storage/emulated/0/DCIM/LinkStream",
            "/storage/emulated/0/Download",
          ];

    for (final dirPath in candidateDirs) {
      try {
        final dir = Directory(dirPath);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        final filePath = p.join(dirPath, fileName);
        final file = File(filePath);
        await file.writeAsBytes(bytes);

        scanFileForGallery(filePath);
        return filePath;
      } catch (_) {}
    }
    return null;
  }

  /// Get Local File Path for a Media Item
  static Future<File?> getLocalMediaFile(String? localFilePath) async {
    if (localFilePath == null || localFilePath.isEmpty) return null;
    final file = File(localFilePath);
    if (await file.exists()) {
      return file;
    }
    return null;
  }

  /// Save Image/Video/Audio bytes locally to phone storage & conditionally export to gallery based on user setting
  static Future<String> saveMediaLocally({
    required Uint8List bytes,
    required String extension, // e.g. '.jpg', '.mp4', '.m4a'
    required DirectMessageType type,
    String? preferredName,
    bool? autoSaveToGallery,
  }) async {
    final baseDir = await _baseMediaDir;
    final subFolder = type == DirectMessageType.video
        ? 'videos'
        : (type == DirectMessageType.audio ? 'audio' : 'images');

    final targetDir = Directory(p.join(baseDir.path, subFolder));
    if (!targetDir.existsSync()) {
      targetDir.createSync(recursive: true);
    }

    final filename = preferredName ??
        "${type.name}_${DateTime.now().millisecondsSinceEpoch}$extension";
    final file = File(p.join(targetDir.path, filename));
    if (!await file.exists() || await file.length() != bytes.length) {
      await file.writeAsBytes(bytes);
    }

    // Auto-save copy to public phone gallery ONLY if enabled in settings
    final bool shouldSave = autoSaveToGallery ?? ChatPrivacyService.instance.autoSaveToGallery;
    if (shouldSave && (type == DirectMessageType.image || type == DirectMessageType.video)) {
      unawaited(saveFileToPublicGallery(
        bytes: bytes,
        fileName: filename,
        type: type,
      ));
    }

    return file.path;
  }

  /// Download media from Cloudflare R2 and save permanently to local phone storage with deterministic caching
  static Future<String?> downloadAndCacheMedia({
    required String mediaUrl,
    required DirectMessageType type,
    required String connectionId,
    bool isEncrypted = false,
  }) async {
    try {
      final ext = type == DirectMessageType.video
          ? '.mp4'
          : (type == DirectMessageType.audio ? '.m4a' : '.jpg');

      final baseDir = await _baseMediaDir;
      final subFolder = type == DirectMessageType.video
          ? 'videos'
          : (type == DirectMessageType.audio ? 'audio' : 'images');

      final targetDir = Directory(p.join(baseDir.path, subFolder));
      if (!targetDir.existsSync()) {
        targetDir.createSync(recursive: true);
      }

      // Generate deterministic filename from mediaUrl to avoid redundant downloads & ensure permanent persistence
      String deterministicName;
      try {
        final uri = Uri.parse(mediaUrl);
        final segment = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
        if (segment.isNotEmpty && segment.length >= 6) {
          deterministicName = segment.endsWith(ext) ? segment : '$segment$ext';
        } else {
          deterministicName = "${type.name}_${mediaUrl.hashCode.abs()}$ext";
        }
      } catch (_) {
        deterministicName = "${type.name}_${mediaUrl.hashCode.abs()}$ext";
      }

      // 1. Instant cache hit check: If file already exists locally and is non-empty, return it immediately
      final existingFile = File(p.join(targetDir.path, deterministicName));
      if (await existingFile.exists() && await existingFile.length() > 0) {
        return existingFile.path;
      }

      // 2. Fetch from cloud and store permanently in phone local storage
      final response = await http.get(Uri.parse(mediaUrl)).timeout(const Duration(seconds: 25));
      if (response.statusCode == 200) {
        Uint8List data = response.bodyBytes;

        if (isEncrypted) {
          data = ChatEncryptionService.decryptBytes(data, connectionId);
        }

        return await saveMediaLocally(
          bytes: data,
          extension: ext,
          type: type,
          preferredName: deterministicName,
        );
      }
    } catch (e) {
      debugPrint("Download media to local cache error: $e");
    }
    return null;
  }

  static final Map<String, Future<void>> _writeQueues = {};

  /// Save messages list for a chat to local phone JSON storage with atomic write and deduplication
  static Future<void> cacheMessagesLocally({
    required String chatId,
    required List<DirectChatMessageModel> messages,
  }) async {
    final canon = DirectConnectionModel.canonicalize(chatId);
    final previousWrite = _writeQueues[canon] ?? Future.value();
    final completer = Completer<void>();
    _writeQueues[canon] = completer.future;

    try {
      await previousWrite;
    } catch (_) {}

    File? tmpFile;
    try {
      final cacheDir = await _messagesCacheDir;
      final file = File(p.join(cacheDir.path, 'chat_$canon.json'));
      tmpFile = File(p.join(cacheDir.path, 'chat_${canon}_${DateTime.now().microsecondsSinceEpoch}.tmp'));

      // Deduplicate messages by id preserving the most updated instance
      final Map<String, DirectChatMessageModel> uniqueMap = {};

      // Preserve existing messages on disk so background isolate writes (e.g. quick replies) are never lost
      if (await file.exists()) {
        try {
          final content = await file.readAsString();
          if (content.trim().isNotEmpty) {
            final List<dynamic> diskList = jsonDecode(content);
            for (final item in diskList) {
              final m = DirectChatMessageModel.fromMap(
                Map<String, dynamic>.from(item),
                item['id'] ?? '',
              );
              if (m.id.isNotEmpty) {
                uniqueMap[m.id] = m;
              }
            }
          }
        } catch (_) {}
      }

      // Overlay incoming messages with permanent tick preservation
      for (final m in messages) {
        if (m.id.isNotEmpty) {
          final existingOnDisk = uniqueMap[m.id];
          if (existingOnDisk != null) {
            // Never downgrade status: sending (0) < sent (1) < delivered (2) < read (3)
            final bestStatus = m.status.index > existingOnDisk.status.index
                ? m.status
                : existingOnDisk.status;
            final mergedExtra = Map<String, dynamic>.from(existingOnDisk.extraData ?? {});
            if (m.extraData != null) {
              mergedExtra.addAll(m.extraData!);
            }
            if (existingOnDisk.extraData?['firstOpenedAt'] != null) {
              mergedExtra['firstOpenedAt'] = existingOnDisk.extraData!['firstOpenedAt'];
            }
            if (existingOnDisk.extraData?['timerExpiresAt'] != null) {
              mergedExtra['timerExpiresAt'] = existingOnDisk.extraData!['timerExpiresAt'];
            }
            if (existingOnDisk.extraData?['isConsumed'] == true) {
              mergedExtra['isConsumed'] = true;
            }
            uniqueMap[m.id] = m.copyWith(
              status: bestStatus,
              deliveredAt: m.deliveredAt ?? existingOnDisk.deliveredAt,
              readAt: m.readAt ?? existingOnDisk.readAt,
              localFilePath: (m.localFilePath != null && m.localFilePath!.isNotEmpty)
                  ? m.localFilePath
                  : existingOnDisk.localFilePath,
              extraData: mergedExtra,
            );
          } else {
            uniqueMap[m.id] = m;
          }
        }
      }

      final sorted = uniqueMap.values.where((m) => !m.isExpired).toList();
      sorted.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      final jsonList = sorted.map((m) => m.toMap()).toList();
      final jsonString = jsonEncode(jsonList);

      // Safe atomic write: write to unique temp file first then rename or directly overwrite
      await tmpFile.writeAsString(jsonString, flush: true);
      if (await tmpFile.exists()) {
        try {
          await tmpFile.rename(file.path);
        } catch (_) {
          // Fallback if atomic rename is locked: overwrite directly
          await file.writeAsString(jsonString, flush: true);
          try { await tmpFile.delete(); } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint("Cache messages locally error: $e");
      // Direct write fallback
      try {
        final cacheDir = await _messagesCacheDir;
        final file = File(p.join(cacheDir.path, 'chat_$canon.json'));
        final jsonList = messages.map((m) => m.toMap()).toList();
        await file.writeAsString(jsonEncode(jsonList), flush: true);
      } catch (innerErr) {
        debugPrint("Cache messages locally fallback error: $innerErr");
      }
    } finally {
      try {
        if (tmpFile != null && await tmpFile.exists()) {
          await tmpFile.delete();
        }
      } catch (_) {}
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  /// Load cached messages for a chat from local phone JSON storage (Permanent retention until user deletes)
  static Future<List<DirectChatMessageModel>> loadLocalCachedMessages(String chatId) async {
    try {
      final canon = DirectConnectionModel.canonicalize(chatId);
      final pendingWrite = _writeQueues[canon];
      if (pendingWrite != null) {
        try {
          await pendingWrite;
        } catch (_) {}
      }
      final cacheDir = await _messagesCacheDir;
      final file = File(p.join(cacheDir.path, 'chat_$canon.json'));
      final altFile = (chatId != canon && chatId.isNotEmpty)
          ? File(p.join(cacheDir.path, 'chat_$chatId.json'))
          : null;
      final targetFile = (await file.exists()) ? file : ((altFile != null && await altFile.exists()) ? altFile : null);
      if (targetFile != null) {
        final content = await targetFile.readAsString();
        if (content.trim().isEmpty) return [];
        final List<dynamic> list = jsonDecode(content);
        final Map<String, DirectChatMessageModel> uniqueMap = {};
        for (final item in list) {
          final m = DirectChatMessageModel.fromMap(
            Map<String, dynamic>.from(item),
            item['id'] ?? '',
          );
          if (m.id.isNotEmpty) {
            uniqueMap[m.id] = m;
          }
        }

        final validMsgs = <DirectChatMessageModel>[];
        bool hadExpired = false;
        for (final m in uniqueMap.values) {
          if (m.isExpired) {
            hadExpired = true;
          } else {
            validMsgs.add(m);
          }
        }
        validMsgs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
        if (hadExpired) {
          unawaited(cacheMessagesLocally(chatId: chatId, messages: validMsgs));
        }
        return validMsgs;
      }
    } catch (e) {
      debugPrint("Load local cached messages error: $e");
    }
    return [];
  }

  /// Save connections list to local phone JSON storage (with deduplication and safe atomic write)
  static Future<void> cacheConnectionsLocally(List<DirectConnectionModel> connections) async {
    try {
      final cacheDir = await _messagesCacheDir;
      final file = File(p.join(cacheDir.path, 'chat_connections.json'));

      // Deduplicate by canonical connectionId and filter out invalid self-connections
      final Map<String, DirectConnectionModel> uniqueMap = {};
      for (final c in connections) {
        if (c.user1Id.isNotEmpty && c.user1Id == c.user2Id) continue;
        final key = (c.user1Id.isNotEmpty && c.user2Id.isNotEmpty)
            ? DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id)
            : DirectConnectionModel.canonicalize(c.connectionId);
        if (key.isEmpty) continue;
        if (!uniqueMap.containsKey(key)) {
          uniqueMap[key] = c.copyWith(connectionId: key);
        } else {
          final existing = uniqueMap[key]!;
          final useC = (c.isConnected && !existing.isConnected) ||
              c.lastMessageTime.isAfter(existing.lastMessageTime);
          final base = useC ? c : existing;
          // Systematic: if either record was marked as read (0 unread), preserve 0 unread!
          final unread1 = (c.unreadCountUser1 == 0 || existing.unreadCountUser1 == 0)
              ? 0
              : base.unreadCountUser1;
          final unread2 = (c.unreadCountUser2 == 0 || existing.unreadCountUser2 == 0)
              ? 0
              : base.unreadCountUser2;
          uniqueMap[key] = base.copyWith(
            connectionId: key,
            unreadCountUser1: unread1,
            unreadCountUser2: unread2,
          );
        }
      }

      final sorted = uniqueMap.values.toList();
      sorted.sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));

      final jsonList = sorted.map((c) => c.toMap()).toList();
      final jsonString = jsonEncode(jsonList);

      await file.writeAsString(jsonString, flush: true);
    } catch (e) {
      debugPrint("Cache connections locally error: $e");
    }
  }

  /// Load cached connections list from local phone JSON storage (with auto-deduplication)
  static Future<List<DirectConnectionModel>> loadLocalCachedConnections() async {
    try {
      final cacheDir = await _messagesCacheDir;
      final file = File(p.join(cacheDir.path, 'chat_connections.json'));
      if (await file.exists()) {
        final content = await file.readAsString();
        final List<dynamic> list = jsonDecode(content);
        final rawList = list
            .map((item) => DirectConnectionModel.fromMap(
                  Map<String, dynamic>.from(item),
                  item['connectionId'] ?? '',
                ))
            .toList();

        // Auto-deduplicate on load and discard invalid self-connections
        final Map<String, DirectConnectionModel> uniqueMap = {};
        for (final c in rawList) {
          if (c.user1Id.isNotEmpty && c.user1Id == c.user2Id) continue;
          final key = (c.user1Id.isNotEmpty && c.user2Id.isNotEmpty)
              ? DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id)
              : DirectConnectionModel.canonicalize(c.connectionId);
          if (key.isEmpty) continue;
          if (!uniqueMap.containsKey(key)) {
            uniqueMap[key] = c.copyWith(connectionId: key);
          } else {
            final existing = uniqueMap[key]!;
            final useC = (c.isConnected && !existing.isConnected) ||
                c.lastMessageTime.isAfter(existing.lastMessageTime);
            final base = useC ? c : existing;
            // Systematic: if either record was marked as read (0 unread), preserve 0 unread!
            final unread1 = (c.unreadCountUser1 == 0 || existing.unreadCountUser1 == 0)
                ? 0
                : base.unreadCountUser1;
            final unread2 = (c.unreadCountUser2 == 0 || existing.unreadCountUser2 == 0)
                ? 0
                : base.unreadCountUser2;
            uniqueMap[key] = base.copyWith(
              connectionId: key,
              unreadCountUser1: unread1,
              unreadCountUser2: unread2,
            );
          }
        }
        final result = uniqueMap.values.toList();
        result.sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));

        // If duplicates or self-connections were found and cleaned, overwrite cache with cleaned data
        if (result.length != rawList.length) {
          final jsonClean = result.map((c) => c.toMap()).toList();
          await file.writeAsString(jsonEncode(jsonClean));
        }

        return result;
      }
    } catch (e) {
      debugPrint("Load local cached connections error: $e");
    }
    return [];
  }

  /// Clear all messages for a chat from local phone storage
  static Future<void> clearChatMessagesLocally(String chatId) async {
    try {
      final cacheDir = await _messagesCacheDir;
      final file = File(p.join(cacheDir.path, 'chat_$chatId.json'));
      if (await file.exists()) {
        await file.writeAsString('[]');
      }
    } catch (e) {
      debugPrint("Clear chat messages locally error: $e");
    }
  }

  /// Delete cached connection and its messages locally
  static Future<void> deleteConnectionLocally(String connectionId) async {
    try {
      final cacheDir = await _messagesCacheDir;
      final msgFile = File(p.join(cacheDir.path, 'chat_$connectionId.json'));
      if (await msgFile.exists()) {
        await msgFile.delete();
      }
    } catch (e) {
      debugPrint("Delete connection messages error: $e");
    }
  }

  /// Cache blocked users list to local phone JSON storage
  static Future<void> cacheBlockedUsersLocally(
      List<BlockedUserModel> blockedUsers) async {
    try {
      final cacheDir = await _messagesCacheDir;
      final file = File(p.join(cacheDir.path, 'blocked_users.json'));
      final tmpFile = File(p.join(cacheDir.path, 'blocked_users.tmp'));
      final jsonList = blockedUsers.map((b) => b.toMap()).toList();
      final jsonString = jsonEncode(jsonList);

      await tmpFile.writeAsString(jsonString, flush: true);
      if (await tmpFile.exists()) {
        if (await file.exists()) {
          await file.delete();
        }
        await tmpFile.rename(file.path);
      }
    } catch (e) {
      debugPrint("Cache blocked users locally error: $e");
    }
  }

  /// Load cached blocked users list from local phone storage
  static Future<List<BlockedUserModel>> loadLocalBlockedUsers() async {
    try {
      final cacheDir = await _messagesCacheDir;
      final file = File(p.join(cacheDir.path, 'blocked_users.json'));
      if (await file.exists()) {
        final content = await file.readAsString();
        final List<dynamic> list = jsonDecode(content);
        return list
            .map((item) => BlockedUserModel.fromMap(
                  Map<String, dynamic>.from(item),
                ))
            .toList();
      }
    } catch (e) {
      debugPrint("Load local blocked users error: $e");
    }
    return [];
  }

  /// Add a single user to blocked list locally
  static Future<void> addBlockedUserLocally(BlockedUserModel user) async {
    try {
      final current = await loadLocalBlockedUsers();
      current.removeWhere((b) => b.userId == user.userId);
      current.add(user);
      await cacheBlockedUsersLocally(current);
    } catch (e) {
      debugPrint("Add blocked user locally error: $e");
    }
  }

  /// Remove a user from blocked list locally
  static Future<void> removeBlockedUserLocally(String userId) async {
    try {
      final current = await loadLocalBlockedUsers();
      current.removeWhere((b) => b.userId == userId);
      await cacheBlockedUsersLocally(current);
    } catch (e) {
      debugPrint("Remove blocked user locally error: $e");
    }
  }
}

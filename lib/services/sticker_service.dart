import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/sticker_pack_model.dart';
import 'chat_r2_storage_service.dart';
import 'cloudflare_db_service.dart';

class StickerService {
  static final StickerService instance = StickerService._internal();
  StickerService._internal() {
    loadLocalAndSyncCloud();
  }

  static const String _stickersPrefsKey = 'cached_admin_sticker_packs_v1';
  static const String _gifsPrefsKey = 'cached_admin_gifs_v1';
  static const String _stickersSettingKey = 'app_sticker_packs';
  static const String _gifsSettingKey = 'app_gifs';

  final ValueNotifier<List<StickerPackModel>> stickerPacksNotifier =
      ValueNotifier<List<StickerPackModel>>([]);
  final ValueNotifier<List<GifItemModel>> gifsNotifier =
      ValueNotifier<List<GifItemModel>>([]);

  bool _isLoaded = false;
  bool get isLoaded => _isLoaded;

  /// Load cached data from local disk first (0ms UI), then sync fresh data from Cloudflare D1
  Future<void> loadLocalAndSyncCloud() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. Load Local Sticker Packs
      final rawStickers = prefs.getString(_stickersPrefsKey);
      if (rawStickers != null && rawStickers.isNotEmpty) {
        final List<dynamic> list = jsonDecode(rawStickers);
        stickerPacksNotifier.value = list
            .map((item) =>
                StickerPackModel.fromMap(Map<String, dynamic>.from(item)))
            .toList();
      }

      // 2. Load Local GIFs
      final rawGifs = prefs.getString(_gifsPrefsKey);
      if (rawGifs != null && rawGifs.isNotEmpty) {
        final List<dynamic> list = jsonDecode(rawGifs);
        gifsNotifier.value = list
            .map((item) => GifItemModel.fromMap(Map<String, dynamic>.from(item)))
            .toList();
      }

      _isLoaded = true;

      // 3. Sync from Cloudflare D1 Settings
      await syncFromCloud();
    } catch (e) {
      debugPrint("StickerService load error: $e");
    }
  }

  /// Sync latest sticker packs and GIFs from Cloudflare D1
  Future<void> syncFromCloud() async {
    try {
      final settings = await CloudflareDbService.instance.getAppSettings();

      // Stickers
      if (settings.containsKey(_stickersSettingKey)) {
        final raw = settings[_stickersSettingKey];
        if (raw != null && raw.isNotEmpty && raw != '[]') {
          final List<dynamic> list = jsonDecode(raw);
          final packs = list
              .map((item) =>
                  StickerPackModel.fromMap(Map<String, dynamic>.from(item)))
              .toList();
          stickerPacksNotifier.value = packs;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_stickersPrefsKey, raw);
        } else if (raw == '[]') {
          stickerPacksNotifier.value = [];
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_stickersPrefsKey, '[]');
        }
      }

      // GIFs
      if (settings.containsKey(_gifsSettingKey)) {
        final raw = settings[_gifsSettingKey];
        if (raw != null && raw.isNotEmpty && raw != '[]') {
          final List<dynamic> list = jsonDecode(raw);
          final gifs = list
              .map((item) =>
                  GifItemModel.fromMap(Map<String, dynamic>.from(item)))
              .toList();
          gifsNotifier.value = gifs;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_gifsPrefsKey, raw);
        } else if (raw == '[]') {
          gifsNotifier.value = [];
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_gifsPrefsKey, '[]');
        }
      }
    } catch (e) {
      debugPrint("StickerService syncFromCloud error: $e");
    }
  }

  // =========================================================================
  // ADMIN ACTIONS: STICKERS
  // =========================================================================

  /// Add or update a sticker pack and persist to Cloudflare D1
  Future<void> saveStickerPack(StickerPackModel pack) async {
    final current = List<StickerPackModel>.from(stickerPacksNotifier.value);
    final idx = current.indexWhere((p) => p.id == pack.id);
    if (idx >= 0) {
      current[idx] = pack;
    } else {
      current.insert(0, pack);
    }
    await _persistStickerPacks(current);
  }

  /// Delete a sticker pack and persist to Cloudflare D1
  Future<void> deleteStickerPack(String packId) async {
    final current = List<StickerPackModel>.from(stickerPacksNotifier.value)
      ..removeWhere((p) => p.id == packId);
    await _persistStickerPacks(current);
  }

  /// Add a sticker to an existing pack
  Future<void> addStickerToPack(String packId, StickerMediaModel sticker) async {
    final current = List<StickerPackModel>.from(stickerPacksNotifier.value);
    final idx = current.indexWhere((p) => p.id == packId);
    if (idx >= 0) {
      final oldPack = current[idx];
      final newStickers = List<StickerMediaModel>.from(oldPack.stickers)
        ..add(sticker);
      current[idx] = StickerPackModel(
        id: oldPack.id,
        name: oldPack.name,
        category: oldPack.category,
        iconUrl: oldPack.iconUrl.isNotEmpty ? oldPack.iconUrl : sticker.url,
        isAnimated: oldPack.isAnimated || sticker.isAnimated,
        stickers: newStickers,
        createdAt: oldPack.createdAt,
      );
      await _persistStickerPacks(current);
    }
  }

  /// Delete a sticker from a pack
  Future<void> deleteStickerFromPack(String packId, String stickerId) async {
    final current = List<StickerPackModel>.from(stickerPacksNotifier.value);
    final idx = current.indexWhere((p) => p.id == packId);
    if (idx >= 0) {
      final oldPack = current[idx];
      final newStickers = List<StickerMediaModel>.from(oldPack.stickers)
        ..removeWhere((s) => s.id == stickerId);
      current[idx] = StickerPackModel(
        id: oldPack.id,
        name: oldPack.name,
        category: oldPack.category,
        iconUrl: oldPack.iconUrl,
        isAnimated: oldPack.isAnimated,
        stickers: newStickers,
        createdAt: oldPack.createdAt,
      );
      await _persistStickerPacks(current);
    }
  }

  Future<void> _persistStickerPacks(List<StickerPackModel> packs) async {
    stickerPacksNotifier.value = packs;
    final jsonStr = jsonEncode(packs.map((p) => p.toMap()).toList());

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_stickersPrefsKey, jsonStr);

    try {
      await CloudflareDbService.instance
          .saveAppSetting(_stickersSettingKey, jsonStr);
    } catch (e) {
      debugPrint("StickerService persistStickerPacks cloud error: $e");
    }
  }

  // =========================================================================
  // ADMIN ACTIONS: GIFS
  // =========================================================================

  /// Add or update a GIF and persist to Cloudflare D1
  Future<void> saveGif(GifItemModel gif) async {
    final current = List<GifItemModel>.from(gifsNotifier.value);
    final idx = current.indexWhere((g) => g.id == gif.id);
    if (idx >= 0) {
      current[idx] = gif;
    } else {
      current.insert(0, gif);
    }
    await _persistGifs(current);
  }

  /// Delete a GIF and persist to Cloudflare D1
  Future<void> deleteGif(String gifId) async {
    final current = List<GifItemModel>.from(gifsNotifier.value)
      ..removeWhere((g) => g.id == gifId);
    await _persistGifs(current);
  }

  Future<void> _persistGifs(List<GifItemModel> gifs) async {
    gifsNotifier.value = gifs;
    final jsonStr = jsonEncode(gifs.map((g) => g.toMap()).toList());

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_gifsPrefsKey, jsonStr);

    try {
      await CloudflareDbService.instance.saveAppSetting(_gifsSettingKey, jsonStr);
    } catch (e) {
      debugPrint("StickerService persistGifs cloud error: $e");
    }
  }

  // =========================================================================
  // FILE UPLOADER TO CLOUDFLARE R2
  // =========================================================================

  /// Upload sticker or GIF file directly to Cloudflare R2 bucket
  Future<String?> uploadMediaFile({
    required Uint8List bytes,
    required String fileName,
    bool isSticker = true,
  }) async {
    try {
      final uploadRes = await ChatR2StorageService.uploadChatMedia(
        bytes: bytes,
        fileName: fileName,
        expiryDays: 3650, // 10 years permanent sticker asset
      );

      if (uploadRes.success && uploadRes.url != null) {
        return uploadRes.url;
      }
    } catch (e) {
      debugPrint("Upload sticker/gif file error: $e");
    }
    return null;
  }
}

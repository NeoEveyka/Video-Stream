import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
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
  static const String _recentStickersPrefsKey = 'chat_recent_stickers_list_v2';
  static const String _favoriteStickersPrefsKey = 'chat_favorite_stickers_list_v2';
  static const String _userCreatedStickersPrefsKey = 'chat_user_created_stickers_v2';
  static const String _stickersSettingKey = 'app_sticker_packs';
  static const String _gifsSettingKey = 'app_gifs';

  final ValueNotifier<List<StickerPackModel>> stickerPacksNotifier =
      ValueNotifier<List<StickerPackModel>>(defaultAssetStickerPacks);
  final ValueNotifier<List<GifItemModel>> gifsNotifier =
      ValueNotifier<List<GifItemModel>>([]);
  final ValueNotifier<List<StickerMediaModel>> recentStickersNotifier =
      ValueNotifier<List<StickerMediaModel>>([]);
  final ValueNotifier<List<StickerMediaModel>> favoriteStickersNotifier =
      ValueNotifier<List<StickerMediaModel>>([]);
  final ValueNotifier<List<StickerMediaModel>> userCreatedStickersNotifier =
      ValueNotifier<List<StickerMediaModel>>([]);

  /// Built-in Premium Animated Sticker Packs from local assets
  static List<StickerPackModel> get defaultAssetStickerPacks => [
        StickerPackModel(
          id: 'pack_reactions',
          name: 'Reactions',
          category: 'Reactions',
          iconUrl: 'assets/stickers/reactions/fire.webp',
          isAnimated: true,
          stickers: [
            StickerMediaModel(id: 'stk_fire', url: 'assets/stickers/reactions/fire.webp', name: 'Fire', isAnimated: true),
            StickerMediaModel(id: 'stk_mind_blown', url: 'assets/stickers/reactions/mind_blown.webp', name: 'Mind Blown', isAnimated: true),
            StickerMediaModel(id: 'stk_rofl', url: 'assets/stickers/reactions/rofl.webp', name: 'ROFL', isAnimated: true),
            StickerMediaModel(id: 'stk_star_eyes', url: 'assets/stickers/reactions/star_eyes.webp', name: 'Star Eyes', isAnimated: true),
            StickerMediaModel(id: 'stk_party_popper', url: 'assets/stickers/reactions/party_popper.webp', name: 'Party Popper', isAnimated: true),
            StickerMediaModel(id: 'stk_partying_face', url: 'assets/stickers/reactions/partying_face.webp', name: 'Partying Face', isAnimated: true),
            StickerMediaModel(id: 'stk_sunglasses', url: 'assets/stickers/reactions/sunglasses.webp', name: 'Cool Sunglasses', isAnimated: true),
            StickerMediaModel(id: 'stk_hundred_points', url: 'assets/stickers/reactions/hundred_points.webp', name: '100 Percent', isAnimated: true),
            StickerMediaModel(id: 'stk_thumbs_up', url: 'assets/stickers/reactions/thumbs_up.webp', name: 'Thumbs Up', isAnimated: true),
            StickerMediaModel(id: 'stk_clapping', url: 'assets/stickers/reactions/clapping.webp', name: 'Clapping', isAnimated: true),
            StickerMediaModel(id: 'stk_rocket', url: 'assets/stickers/reactions/rocket.webp', name: 'Rocket', isAnimated: true),
            StickerMediaModel(id: 'stk_bomb', url: 'assets/stickers/reactions/bomb.webp', name: 'Exploding Bomb', isAnimated: true),
          ],
        ),
        StickerPackModel(
          id: 'pack_love',
          name: 'Love & Hearts',
          category: 'Love',
          iconUrl: 'assets/stickers/love/red_heart.webp',
          isAnimated: true,
          stickers: [
            StickerMediaModel(id: 'stk_red_heart', url: 'assets/stickers/love/red_heart.webp', name: 'Red Heart', isAnimated: true),
            StickerMediaModel(id: 'stk_heart_on_fire', url: 'assets/stickers/love/heart_on_fire.webp', name: 'Heart on Fire', isAnimated: true),
            StickerMediaModel(id: 'stk_kissing_heart', url: 'assets/stickers/love/kissing_heart.webp', name: 'Kissing Heart', isAnimated: true),
            StickerMediaModel(id: 'stk_heart_eyes', url: 'assets/stickers/love/heart_eyes.webp', name: 'Heart Eyes', isAnimated: true),
            StickerMediaModel(id: 'stk_smiling_hearts', url: 'assets/stickers/love/smiling_hearts.webp', name: 'Smiling Hearts', isAnimated: true),
            StickerMediaModel(id: 'stk_two_hearts', url: 'assets/stickers/love/two_hearts.webp', name: 'Two Hearts', isAnimated: true),
            StickerMediaModel(id: 'stk_sparkling_heart', url: 'assets/stickers/love/sparkling_heart.webp', name: 'Sparkling Heart', isAnimated: true),
            StickerMediaModel(id: 'stk_warm_hug', url: 'assets/stickers/love/warm_hug.webp', name: 'Warm Hug', isAnimated: true),
            StickerMediaModel(id: 'stk_rose', url: 'assets/stickers/love/rose.webp', name: 'Red Rose', isAnimated: true),
            StickerMediaModel(id: 'stk_bouquet', url: 'assets/stickers/love/bouquet.webp', name: 'Flower Bouquet', isAnimated: true),
          ],
        ),
        StickerPackModel(
          id: 'pack_cute_cat',
          name: 'Cute & Pets',
          category: 'Cute',
          iconUrl: 'assets/stickers/cute_cat/cat_grinning.webp',
          isAnimated: true,
          stickers: [
            StickerMediaModel(id: 'stk_cat_grinning', url: 'assets/stickers/cute_cat/cat_grinning.webp', name: 'Cat Grinning', isAnimated: true),
            StickerMediaModel(id: 'stk_cat_heart_eyes', url: 'assets/stickers/cute_cat/cat_heart_eyes.webp', name: 'Cat Heart Eyes', isAnimated: true),
            StickerMediaModel(id: 'stk_cat_tears_joy', url: 'assets/stickers/cute_cat/cat_tears_joy.webp', name: 'Cat Tears of Joy', isAnimated: true),
            StickerMediaModel(id: 'stk_cat_kissing', url: 'assets/stickers/cute_cat/cat_kissing.webp', name: 'Cat Kissing', isAnimated: true),
            StickerMediaModel(id: 'stk_cat_shocked', url: 'assets/stickers/cute_cat/cat_shocked.webp', name: 'Cat Shocked', isAnimated: true),
            StickerMediaModel(id: 'stk_cat_crying', url: 'assets/stickers/cute_cat/cat_crying.webp', name: 'Cat Crying', isAnimated: true),
            StickerMediaModel(id: 'stk_cat_pouting', url: 'assets/stickers/cute_cat/cat_pouting.webp', name: 'Cat Pouting', isAnimated: true),
            StickerMediaModel(id: 'stk_cute_kitty', url: 'assets/stickers/cute_cat/cute_kitty.webp', name: 'Cute Kitty', isAnimated: true),
            StickerMediaModel(id: 'stk_monkey_see_no_evil', url: 'assets/stickers/cute_cat/monkey_see_no_evil.webp', name: 'See No Evil', isAnimated: true),
            StickerMediaModel(id: 'stk_monkey_hear_no_evil', url: 'assets/stickers/cute_cat/monkey_hear_no_evil.webp', name: 'Hear No Evil', isAnimated: true),
            StickerMediaModel(id: 'stk_monkey_speak_no_evil', url: 'assets/stickers/cute_cat/monkey_speak_no_evil.webp', name: 'Speak No Evil', isAnimated: true),
            StickerMediaModel(id: 'stk_unicorn', url: 'assets/stickers/cute_cat/unicorn.webp', name: 'Magical Unicorn', isAnimated: true),
          ],
        ),
        StickerPackModel(
          id: 'pack_moods',
          name: 'Moods & Vibes',
          category: 'Moods',
          iconUrl: 'assets/stickers/moods/crown.webp',
          isAnimated: true,
          stickers: [
            StickerMediaModel(id: 'stk_loudly_crying', url: 'assets/stickers/moods/loudly_crying.webp', name: 'Loudly Crying', isAnimated: true),
            StickerMediaModel(id: 'stk_melting_face', url: 'assets/stickers/moods/melting_face.webp', name: 'Melting Face', isAnimated: true),
            StickerMediaModel(id: 'stk_saluting_face', url: 'assets/stickers/moods/saluting_face.webp', name: 'Saluting Face', isAnimated: true),
            StickerMediaModel(id: 'stk_screaming', url: 'assets/stickers/moods/screaming.webp', name: 'Screaming', isAnimated: true),
            StickerMediaModel(id: 'stk_zany_face', url: 'assets/stickers/moods/zany_face.webp', name: 'Zany Face', isAnimated: true),
            StickerMediaModel(id: 'stk_shushing_face', url: 'assets/stickers/moods/shushing_face.webp', name: 'Shushing Face', isAnimated: true),
            StickerMediaModel(id: 'stk_drooling_face', url: 'assets/stickers/moods/drooling_face.webp', name: 'Drooling Face', isAnimated: true),
            StickerMediaModel(id: 'stk_smirking_face', url: 'assets/stickers/moods/smirking_face.webp', name: 'Smirking Face', isAnimated: true),
            StickerMediaModel(id: 'stk_thinking_face', url: 'assets/stickers/moods/thinking_face.webp', name: 'Thinking Face', isAnimated: true),
            StickerMediaModel(id: 'stk_money_face', url: 'assets/stickers/moods/money_face.webp', name: 'Money Face', isAnimated: true),
            StickerMediaModel(id: 'stk_crown', url: 'assets/stickers/moods/crown.webp', name: 'Golden Crown', isAnimated: true),
            StickerMediaModel(id: 'stk_trophy', url: 'assets/stickers/moods/trophy.webp', name: 'Winner Trophy', isAnimated: true),
          ],
        ),
      ];

  bool _isLoaded = false;
  bool get isLoaded => _isLoaded;

  /// Merge custom packs with default asset packs so built-in stickers are always available
  List<StickerPackModel> _mergePacks(List<StickerPackModel> customPacks) {
    final customIds = customPacks.map((p) => p.id).toSet();
    final result = <StickerPackModel>[...customPacks];
    for (final def in defaultAssetStickerPacks) {
      if (!customIds.contains(def.id)) {
        result.add(def);
      }
    }
    return result;
  }

  /// Load cached data from local disk first (0ms UI), then sync fresh data from Cloudflare D1
  Future<void> loadLocalAndSyncCloud() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. Load Local Sticker Packs
      final rawStickers = prefs.getString(_stickersPrefsKey);
      if (rawStickers != null && rawStickers.isNotEmpty) {
        final List<dynamic> list = jsonDecode(rawStickers);
        final loaded = list
            .map((item) =>
                StickerPackModel.fromMap(Map<String, dynamic>.from(item)))
            .toList();
        stickerPacksNotifier.value = _mergePacks(loaded);
      } else {
        stickerPacksNotifier.value = defaultAssetStickerPacks;
      }

      // 2. Load Local GIFs
      final rawGifs = prefs.getString(_gifsPrefsKey);
      if (rawGifs != null && rawGifs.isNotEmpty) {
        final List<dynamic> list = jsonDecode(rawGifs);
        gifsNotifier.value = list
            .map((item) => GifItemModel.fromMap(Map<String, dynamic>.from(item)))
            .toList();
      }

      // 3. Load Recent Stickers
      try {
        final rawRecent = prefs.getString(_recentStickersPrefsKey);
        if (rawRecent != null && rawRecent.isNotEmpty) {
          final List<dynamic> list = jsonDecode(rawRecent);
          recentStickersNotifier.value = list
              .map((item) =>
                  StickerMediaModel.fromMap(Map<String, dynamic>.from(item)))
              .toList();
        }
      } catch (_) {}

      // 4. Load Favorite Stickers
      try {
        final rawFav = prefs.getString(_favoriteStickersPrefsKey);
        if (rawFav != null && rawFav.isNotEmpty) {
          final List<dynamic> list = jsonDecode(rawFav);
          favoriteStickersNotifier.value = list
              .map((item) =>
                  StickerMediaModel.fromMap(Map<String, dynamic>.from(item)))
              .toList();
        }
      } catch (_) {}

      // 4.1 Load User's Private Created Stickers from phone storage
      try {
        final rawUserStickers = prefs.getString(_userCreatedStickersPrefsKey);
        if (rawUserStickers != null && rawUserStickers.isNotEmpty) {
          final List<dynamic> list = jsonDecode(rawUserStickers);
          final loaded = list
              .map((item) =>
                  StickerMediaModel.fromMap(Map<String, dynamic>.from(item)))
              .where((s) => s.url.isNotEmpty && (File(s.url).existsSync() || s.url.startsWith('http')))
              .toList();
          userCreatedStickersNotifier.value = loaded;
        }
      } catch (_) {}

      _isLoaded = true;

      // 5. Sync from Cloudflare D1 Settings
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
          stickerPacksNotifier.value = _mergePacks(packs);

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_stickersPrefsKey, raw);
        } else if (raw == '[]') {
          stickerPacksNotifier.value = defaultAssetStickerPacks;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_stickersPrefsKey, '[]');
        }
      } else {
        if (stickerPacksNotifier.value.isEmpty) {
          stickerPacksNotifier.value = defaultAssetStickerPacks;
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

  // =========================================================================
  // USER STICKERS: FAVORITES & RECENTS (WhatsApp style)
  // =========================================================================

  /// Check if a sticker is in user's favorites
  bool isFavoriteSticker(String stickerId, [String? url]) {
    return favoriteStickersNotifier.value.any(
      (s) => s.id == stickerId || (url != null && url.isNotEmpty && s.url == url),
    );
  }

  /// Toggle favorite status of a sticker
  Future<bool> toggleFavoriteSticker(StickerMediaModel sticker) async {
    final list = List<StickerMediaModel>.from(favoriteStickersNotifier.value);
    final existsIdx = list.indexWhere(
        (s) => s.id == sticker.id || (sticker.url.isNotEmpty && s.url == sticker.url));
    bool isFav;
    if (existsIdx >= 0) {
      list.removeAt(existsIdx);
      isFav = false;
    } else {
      list.insert(0, sticker);
      isFav = true;
    }
    favoriteStickersNotifier.value = list;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _favoriteStickersPrefsKey,
        jsonEncode(list.map((s) => s.toMap()).toList()),
      );
    } catch (e) {
      debugPrint("Error saving favorite stickers: $e");
    }
    return isFav;
  }

  /// Record a sticker in recent history whenever sent
  Future<void> addRecentSticker(StickerMediaModel sticker) async {
    final list = List<StickerMediaModel>.from(recentStickersNotifier.value);
    list.removeWhere(
        (s) => s.id == sticker.id || (sticker.url.isNotEmpty && s.url == sticker.url));
    list.insert(0, sticker);
    if (list.length > 50) {
      list.removeRange(50, list.length);
    }
    recentStickersNotifier.value = list;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _recentStickersPrefsKey,
        jsonEncode(list.map((s) => s.toMap()).toList()),
      );
    } catch (e) {
      debugPrint("Error saving recent stickers: $e");
    }
  }

  /// Remove a sticker from favorites
  Future<void> removeFavoriteSticker(String stickerId) async {
    final list = List<StickerMediaModel>.from(favoriteStickersNotifier.value);
    list.removeWhere((s) => s.id == stickerId);
    favoriteStickersNotifier.value = list;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _favoriteStickersPrefsKey,
        jsonEncode(list.map((s) => s.toMap()).toList()),
      );
    } catch (e) {
      debugPrint("Error removing favorite sticker: $e");
    }
  }

  /// Clear all recent stickers
  Future<void> clearRecentStickers() async {
    recentStickersNotifier.value = [];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_recentStickersPrefsKey);
    } catch (_) {}
  }

  // =========================================================================
  // USER'S PRIVATE CREATED STICKERS (Saved in Phone Storage)
  // =========================================================================

  /// Save a user-created custom sticker privately on the device storage
  Future<StickerMediaModel> saveUserCreatedSticker(
    File sourceFile, {
    String name = 'My Sticker',
  }) async {
    final appDir = await getApplicationDocumentsDirectory();
    final userStickerDir = Directory('${appDir.path}/user_stickers');
    if (!await userStickerDir.exists()) {
      await userStickerDir.create(recursive: true);
    }

    final ext = sourceFile.path.split('.').last;
    final id = 'user_stk_${DateTime.now().millisecondsSinceEpoch}';
    final savedPath = '${userStickerDir.path}/$id.$ext';

    // Copy to private app storage
    await sourceFile.copy(savedPath);

    final newSticker = StickerMediaModel(
      id: id,
      url: savedPath,
      name: name,
      isAnimated: false,
      width: 512,
      height: 512,
    );

    final current = List<StickerMediaModel>.from(userCreatedStickersNotifier.value);
    current.insert(0, newSticker);
    userCreatedStickersNotifier.value = current;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _userCreatedStickersPrefsKey,
        jsonEncode(current.map((s) => s.toMap()).toList()),
      );
    } catch (e) {
      debugPrint("Error persisting user created sticker: $e");
    }

    // Also add to recents
    await addRecentSticker(newSticker);

    return newSticker;
  }

  /// Delete a private custom sticker from phone storage
  Future<void> deleteUserCreatedSticker(String stickerId) async {
    final current = List<StickerMediaModel>.from(userCreatedStickersNotifier.value);
    final idx = current.indexWhere((s) => s.id == stickerId);
    if (idx >= 0) {
      final stk = current.removeAt(idx);
      userCreatedStickersNotifier.value = current;
      try {
        final f = File(stk.url);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _userCreatedStickersPrefsKey,
          jsonEncode(current.map((s) => s.toMap()).toList()),
        );
      } catch (_) {}
    }
  }
}

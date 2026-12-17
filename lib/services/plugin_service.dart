import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/plugin_model.dart';
import '../models/link_model.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../services/watch_history_service.dart';
import '../services/cloudflare_db_service.dart';
import '../services/extractors/models/extraction_result.dart';
import '../views/player/video_player_screen.dart';
import 'domain_resolver_service.dart';
import 'hotpic_service.dart';
import 'vegamovies_service.dart';
import 'gaiaflix_service.dart';
import 'kamababa_service.dart';
import 'study_course_service.dart';
import 'hd_movies_service.dart';
import '../models/hd_media_model.dart';
import '../views/hd_movies/widgets/hd_episode_quality_sheet.dart';
import 'framextv_service.dart';
import 'pornhub_service.dart';
import 'xhamster_service.dart';
import 'pimpbunny_service.dart';
import 'desi49_service.dart';
import 'mydesi_service.dart';
import '../models/framextv_model.dart';
import 'wowmovie_service.dart';
import '../models/wowmovie_model.dart';
import 'tikporn_service.dart';

/// Central Core Service for Dynamic Community Plugins & Extensible Git Repositories
class PluginService {
  static final PluginService instance = PluginService._internal();
  final http.Client _httpClient;

  PluginService._internal() : _httpClient = http.Client() {
    _installedPlugins.addAll([
      hdhub4uOfficialPlugin.copyWith(isInstalled: true, isEnabled: true),
      framextvOfficialPlugin.copyWith(isInstalled: true, isEnabled: true),
    ]);
  }

  @visibleForTesting
  PluginService.forTesting({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  static const String officialRepoUrl =
      'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/repo.json';

  static const String _installedPluginsKey = 'heyev_installed_plugins_v1';
  static const String _repositoriesKey = 'heyev_plugin_repositories_v1';
  static const String _initialSetupKey = 'heyev_plugins_initialized_v1';
  static const String _adminVerifiedKey = 'heyev_admin_verified_plugins_v1';
  static const String _adminFeaturedKey = 'heyev_admin_featured_plugins_v1';
  static const String _adminBlacklistedKey = 'heyev_admin_blacklisted_plugins_v1';

  final List<PluginModel> _installedPlugins = [];
  final List<PluginRepositoryModel> _loadedRepositories = [];
  final List<String> _repositoryUrls = [officialRepoUrl];
  final Set<String> _verifiedPluginIds = {};
  final Set<String> _featuredPluginIds = {};
  final Set<String> _blacklistedPluginIds = {'com.community.auntymaza'};
  final List<PluginModel> _adminCustomPlugins = [];
  bool _isInitialized = false;

  List<PluginModel> get installedPlugins {
    final list = List<PluginModel>.from(_installedPlugins)
      ..removeWhere((p) => p.id.toLowerCase().contains('auntymaza') || p.name.toLowerCase().contains('auntymaza'));
    if (!list.any((p) => p.id == 'in.stream.hdhub4u' || p.isHdhub)) {
      list.insert(0, hdhub4uOfficialPlugin.copyWith(isInstalled: true, isEnabled: true));
    }
    if (!list.any((p) => p.id == 'in.stream.framextv' || p.isFrameXTV)) {
      list.insert(1.clamp(0, list.length), framextvOfficialPlugin.copyWith(isInstalled: true, isEnabled: true));
    }
    return List.unmodifiable(list);
  }
  List<PluginRepositoryModel> get loadedRepositories => List.unmodifiable(_loadedRepositories);
  List<String> get repositoryUrls => List.unmodifiable(_repositoryUrls);
  Set<String> get verifiedPluginIds => Set.unmodifiable(_verifiedPluginIds);
  Set<String> get featuredPluginIds => Set.unmodifiable(_featuredPluginIds);
  Set<String> get blacklistedPluginIds => Set.unmodifiable(_blacklistedPluginIds);
  List<PluginModel> get adminCustomPlugins => List.unmodifiable(_adminCustomPlugins);

  // ── Initialization & Local Storage ────────────────────────────────────────

  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. Load saved repository URLs
      final savedRepos = prefs.getStringList(_repositoriesKey);
      if (savedRepos != null && savedRepos.isNotEmpty) {
        _repositoryUrls.clear();
        _repositoryUrls.addAll(savedRepos);
        if (!_repositoryUrls.contains(officialRepoUrl)) {
          _repositoryUrls.insert(0, officialRepoUrl);
        }
      }

      // 2. Load installed plugins
      final installedJson = prefs.getString(_installedPluginsKey);
      if (installedJson != null && installedJson.isNotEmpty) {
        final List<dynamic> list = jsonDecode(installedJson);
        _installedPlugins.clear();
        for (final item in list) {
          if (item is Map) {
            _installedPlugins.add(PluginModel.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }

      // 3. Seed pre-bundled default plugins on first install
      final isFirstTime = !(prefs.getBool(_initialSetupKey) ?? false);
      if (isFirstTime && _installedPlugins.isEmpty) {
        _seedDefaultPlugins();
        await _saveInstalledPlugins();
        await prefs.setBool(_initialSetupKey, true);
      }

      // 3b. GUARANTEE: Core default plugins (FrameXTV & HDHub4u) are ALWAYS installed & enabled
      bool coreNeedsSave = false;
      final hdhubIdx = _installedPlugins.indexWhere((p) => p.id == 'in.stream.hdhub4u' || p.isHdhub);
      if (hdhubIdx == -1) {
        _installedPlugins.insert(0, hdhub4uOfficialPlugin.copyWith(isInstalled: true, isEnabled: true));
        coreNeedsSave = true;
      } else if (!_installedPlugins[hdhubIdx].isInstalled || !_installedPlugins[hdhubIdx].isEnabled) {
        _installedPlugins[hdhubIdx] = _installedPlugins[hdhubIdx].copyWith(isInstalled: true, isEnabled: true);
        coreNeedsSave = true;
      }

      final framexIdx = _installedPlugins.indexWhere((p) => p.id == 'in.stream.framextv' || p.isFrameXTV);
      if (framexIdx == -1) {
        _installedPlugins.insert(0, framextvOfficialPlugin.copyWith(isInstalled: true, isEnabled: true));
        coreNeedsSave = true;
      } else if (!_installedPlugins[framexIdx].isInstalled || !_installedPlugins[framexIdx].isEnabled) {
        _installedPlugins[framexIdx] = _installedPlugins[framexIdx].copyWith(isInstalled: true, isEnabled: true);
        coreNeedsSave = true;
      }

      // Always purge WowMovie plugin (removed from plugins)
      if (_installedPlugins.any((p) =>
          p.id == 'in.stream.wowmovie' ||
          p.isWowMovie ||
          p.name.toLowerCase().contains('wowmovie'))) {
        _installedPlugins.removeWhere((p) =>
            p.id == 'in.stream.wowmovie' ||
            p.isWowMovie ||
            p.name.toLowerCase().contains('wowmovie'));
        coreNeedsSave = true;
      }

      // Ensure AuntyMaza is purged and Desi49 is not installed by default
      if (_installedPlugins.any((p) => p.id.toLowerCase().contains('auntymaza') || p.name.toLowerCase().contains('auntymaza'))) {
        _installedPlugins.removeWhere((p) => p.id.toLowerCase().contains('auntymaza') || p.name.toLowerCase().contains('auntymaza'));
        coreNeedsSave = true;
      }
      final adultDefaultCleaned = prefs.getBool('adult_default_plugins_cleaned_v1') ?? false;
      if (!adultDefaultCleaned) {
        _installedPlugins.removeWhere((p) => p.isDesi49);
        await prefs.setBool('adult_default_plugins_cleaned_v1', true);
        coreNeedsSave = true;
      }

      if (coreNeedsSave) {
        await _saveInstalledPlugins();
      }

      // 4. Load local admin cached flags
      final savedVerified = prefs.getStringList(_adminVerifiedKey);
      _verifiedPluginIds.addAll(savedVerified ?? ['in.stream.hdhub4u', 'in.stream.livetv.india', 'in.stream.framextv', 'com.community.dailymotion', 'org.community.archiveorg']);
      final savedFeatured = prefs.getStringList(_adminFeaturedKey);
      _featuredPluginIds.addAll(savedFeatured ?? ['in.stream.hdhub4u', 'in.stream.framextv', 'in.stream.livetv.india']);
      final savedBlacklisted = prefs.getStringList(_adminBlacklistedKey);
      if (savedBlacklisted != null) _blacklistedPluginIds.addAll(savedBlacklisted);

      _isInitialized = true;

      // 5. Background refresh repositories from GitHub & Cloudflare D1
      refreshRepositories();
      syncWithCloudflareAdmin();
    } catch (e) {
      debugPrint("PluginService init error: $e");
    }
  }

  static const PluginModel livetvOfficialPlugin = PluginModel(
    id: 'in.stream.livetv.india',
    name: 'Live TV India (IPTV)',
    version: '1.0.1',
    description: 'Watch 100+ Live Indian TV channels including News, Entertainment, Music & Sports.',
    author: 'IPTV Org / Community',
    type: PluginType.iptv,
    iconUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/assets/iptv.png',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/livetv_india_provider.json',
    sourceUrl: 'https://github.com/NeoEveyka/HeyEV-Plugins',
    supportedDomains: ['iptv-org.github.io'],
    isEnabled: true,
    isInstalled: true,
    config: {
      'playlistUrls': [
        'https://iptv-org.github.io/iptv/countries/in.m3u',
        'https://raw.githubusercontent.com/iptv-org/iptv/master/streams/in.m3u',
        'https://iptv-org.github.io/iptv/languages/hin.m3u',
        'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/livetv_channels.m3u',
      ],
    },
  );

  static const PluginModel hdhub4uOfficialPlugin = PluginModel(
    id: 'in.stream.hdhub4u',
    name: 'HDHub4u Movies & Series',
    version: '1.0.2',
    description: 'Streams latest Bollywood, Hollywood & South Hindi Dubbed movies & web series.',
    author: 'Stream Community',
    type: PluginType.moviesScraper,
    iconUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/assets/hdhub.png',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/hdhub4u_provider.json',
    sourceUrl: 'https://github.com/NeoEveyka/HeyEV-Plugins',
    supportedDomains: ['hdhub4u.cl', 'hdhub4u.eco', 'hdhub4u.tv', 'hdhub4u.bi', 'hdhub4u.ms', 'hdhub4u.mom', 'hubcloud.club'],
    isEnabled: true,
    isInstalled: true,
    isVerified: true,
    isFeatured: true,
    config: {
      'fallbackMirrors': [
        'https://new1.hdhub4u.free',
        'https://new6.hdhub4u.cl',
        'https://hdhub4u.bi',
        'https://hdhub4u.tv',
        'https://hdhub4u.mom',
        'https://hdhub4u.ms',
        'https://4khdhub.one',
      ],
      'categories': [
        'All',
        'Bollywood',
        'Hollywood',
        'Web Series',
        'Hindi Dubbed',
        '4K UHD',
        'South Hindi',
      ],
    },
  );

  static const PluginModel dailymotionOfficialPlugin = PluginModel(
    id: 'com.community.dailymotion',
    name: 'Dailymotion Extractor',
    version: '1.0.0',
    description:
        'Resolves Dailymotion video URLs to high-speed playable HLS/MP4 streams.',
    author: 'Open Community',
    type: PluginType.videoExtractor,
    iconUrl: 'https://static1.dmcdn.net/images/neon/favicons/favicon-32x32.png',
    downloadUrl:
        'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/dailymotion_provider.json',
    sourceUrl: 'https://github.com/NeoEveyka/HeyEV-Plugins',
    supportedDomains: ['dailymotion.com', 'dai.ly'],
    isEnabled: true,
    isInstalled: true,
    config: {
      'extractType': 'api',
      'metadataEndpoint':
          'https://api.dailymotion.com/video/{id}?fields=id,title,thumbnail_720_url,duration',
      'streamEndpoint':
          'https://www.dailymotion.com/player/metadata/video/{id}',
    },
  );

  static const PluginModel archiveorgOfficialPlugin = PluginModel(
    id: 'org.community.archiveorg',
    name: 'Internet Archive Media',
    version: '1.0.0',
    description:
        'Browse, search and stream classic public domain movies and media from Archive.org.',
    author: 'Archive.org Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://archive.org/images/glogo.png',
    downloadUrl:
        'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/archiveorg_provider.json',
    sourceUrl: 'https://github.com/NeoEveyka/HeyEV-Plugins',
    supportedDomains: ['archive.org'],
    isEnabled: true,
    isInstalled: true,
    config: {
      'baseUrl': 'https://archive.org',
      'catalogEndpoint':
          'https://archive.org/advancedsearch.php?q=mediatype%3Amovies&fl%5B%5D=identifier,title,description,downloads&sort%5B%5D=downloads+desc&rows=30&page={page}&output=json',
      'searchEndpoint':
          'https://archive.org/advancedsearch.php?q=mediatype%3Amovies+AND+{query}&fl%5B%5D=identifier,title,description,downloads&sort%5B%5D=downloads+desc&rows=30&page={page}&output=json',
      'streamTemplate': 'https://archive.org/download/{id}/{id}.mp4',
      'thumbnailTemplate': 'https://archive.org/services/img/{id}',
    },
  );

  void _seedDefaultPlugins() {
    _installedPlugins.addAll([
      hdhub4uOfficialPlugin.copyWith(
        isInstalled: true,
        isEnabled: true,
      ),
      livetvOfficialPlugin.copyWith(isInstalled: true, isEnabled: true),
      dailymotionOfficialPlugin.copyWith(
        isInstalled: true,
        isEnabled: true,
      ),
      archiveorgOfficialPlugin.copyWith(
        isInstalled: true,
        isEnabled: true,
      ),
      framextvOfficialPlugin.copyWith(
        isInstalled: true,
        isEnabled: true,
      ),
    ]);
  }

  static const PluginModel hotpicOfficialPlugin = PluginModel(
    id: 'com.community.hotpic',
    name: 'HotPic Albums & Streams',
    version: '1.0.0',
    description: 'Browse, search, extract and stream full photo and video albums from HotPic with high-res media player.',
    author: 'HotPic Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://hotpic2.cc/assets/img/logo/hotpic-logo-new.svg',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/hotpic_provider.json',
    sourceUrl: 'https://hotpic2.cc',
    supportedDomains: [
      'hotpic2.cc',
      'hotpic.cc',
      'hotpic1.cc',
      'hotpic.me',
      'kiwi99.space',
      'kiwi100.space',
      'kiwi101.space',
      'kiwi102.space'
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://hotpic2.cc',
      'category': '18+ Adult',
      'is18Plus': true,
      'isAdult': true,
      'catalogEndpoint': 'https://hotpic2.cc/nsfw/{page}',
      'searchEndpoint': 'https://hotpic2.cc/search/{query}/{page}',
      'categories': [
        'All Albums',
        'Trending',
        'Week Trending',
        'Most Viewed',
        'Desi',
        'Indian',
        'Bhabhi',
        'Videos Only',
        'Cartoons',
        'Photos',
      ],
    },
  );

  static const PluginModel vegamoviesOfficialPlugin = PluginModel(
    id: 'in.stream.vegamovies',
    name: 'VegaMovies HD & 4K',
    version: '1.1.0',
    description: 'Stream and download Bollywood, Hollywood Dual Audio, South Indian Hindi Dubbed movies & Web Series.',
    author: 'VegaMovies Community',
    type: PluginType.moviesScraper,
    iconUrl: 'https://vegamoviess.actor/templates/vegamovies/images/v-l-200x197.png',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/vegamovies_provider.json',
    sourceUrl: 'https://vegamoviess.actor',
    supportedDomains: [
      'vegamoviess.actor',
      'nexdrive.you',
      'nexdrive.bet',
      'fast-dl.one',
      'vgmlinks.live',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://vegamoviess.actor',
      'catalogEndpoint': 'https://vegamoviess.actor/page/{page}/',
      'searchEndpoint': 'https://vegamoviess.actor/?s={query}',
      'categories': [
        'All',
        'Bollywood',
        'Dual Audio',
        'Hollywood',
        'Web Series',
        'South Hindi',
        '1080p FHD',
        '720p HD',
        'Telugu',
        'Tamil',
        'Action',
        'Comedy',
        'Horror',
        'Drama',
        'Thriller',
        'Animation',
        '300MB Movies',
      ],
    },
  );

  static const PluginModel gaiaflixOfficialPlugin = PluginModel(
    id: 'in.stream.gaiaflix',
    name: 'GaiaFlix Movies & Sports',
    version: '1.0.0',
    description: 'Explore popular movies, television series, anime, cartoons and live sports on GaiaFlix.',
    author: 'GaiaFlix Community',
    type: PluginType.moviesScraper,
    iconUrl: 'https://gaiaflix.live/assets/gaiaflix-favicon.png',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/gaiaflix_provider.json',
    sourceUrl: 'https://gaiaflix.live',
    supportedDomains: [
      'gaiaflix.live',
      'vidstuck.xyz',
      'vidnest.fun',
      'bintvjson.lovable.app',
      'bintv-sources.pages.dev',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://gaiaflix.live',
      'categories': [
        'Trending',
        'Movies',
        'Series',
        'Anime',
        'Cartoons',
        'Sports',
      ],
    },
  );

  static const PluginModel wowmovieOfficialPlugin = PluginModel(
    id: 'in.stream.wowmovie',
    name: 'WowMovie Cinema & Series',
    version: '1.0.0',
    description: 'High-speed streaming for latest Bollywood, Indian Web Series, South Indian & Hollywood movies.',
    author: 'WowMovie Team',
    type: PluginType.moviesScraper,
    iconUrl: 'https://www.wowmovie.in/favicon.ico',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/wowmovie_provider.json',
    sourceUrl: 'https://www.wowmovie.in',
    supportedDomains: [
      'wowmovie.in',
      'www.wowmovie.in',
      'wowmovie.online',
      'www.wowmovie.online',
      'ultrashow.club',
      'nxsha.space',
      'rozgarlelo.modiplay.xyz',
      'vidout.pages.dev',
      'fmov.my',
      'bingr.one',
      'vidbolt.xyz',
      'vidrift.net',
    ],
    isEnabled: true,
    isInstalled: true,
    isVerified: true,
    isFeatured: true,
    config: {
      'categories': [
        'All',
        'Top 10',
        'Indian Movies',
        'Indian Web Series',
        'Bollywood',
        'South Indian',
        'Hollywood',
        'Anime',
        'Top Rated',
      ],
    },
  );

  static const PluginModel framextvOfficialPlugin = PluginModel(
    id: 'in.stream.framextv',
    name: 'FrameXTV HD Cinema',
    version: '1.0.0',
    description: 'Stream latest Hollywood, Bollywood, TV Series & Anime for free with FrameXTV embed player.',
    author: 'FrameXTV Community',
    type: PluginType.moviesScraper,
    iconUrl: 'https://framextv.xyz/favicon.svg',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/framextv_provider.json',
    sourceUrl: 'https://framextv.cc',
    supportedDomains: [
      'framextv.cc',
      'framextv.xyz',
      'framextv.org',
      'framextv.tech',
    ],
    isEnabled: true,
    isInstalled: true,
    isVerified: true,
    isFeatured: true,
    config: {
      'baseUrl': 'https://framextv.cc',
      'categories': [
        'Trending',
        'Movies',
        'TV Series',
        'Anime',
        'Hindi Dubbed',
        'Action',
        'Sci-Fi',
      ],
    },
  );

  static const PluginModel kamababaOfficialPlugin = PluginModel(
    id: 'com.community.kamababa',
    name: 'KamaBaba Desi Streams & MMS',
    version: '1.1.0',
    description: 'Stream latest Desi MMS, Viral Videos, Hardcore and trending adult clips directly in HD.',
    author: 'KamaBaba Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://www.mykamababa.com/wp-content/uploads/2020/07/kamababa_logo_50px.png',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/kamababa_provider.json',
    sourceUrl: 'https://www.mykamababa.com',
    supportedDomains: [
      'mykamababa.com',
      'www.mykamababa.com',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://www.mykamababa.com',
      'category': '18+ Adult',
      'is18Plus': true,
      'isAdult': true,
      'catalogEndpoint': 'https://www.mykamababa.com/page/{page}/?filter={filter}',
      'searchEndpoint': 'https://www.mykamababa.com/page/{page}/?s={query}',
      'categories': [
        'All',
        'Desi',
        'Bhabhi',
        'Aunty',
        'Bangla XXX',
        'Hardcore',
        'HD Sex',
        'Actress',
        'Indian Sex',
        'Hindi Sexy Videos',
        'Anal',
        'Blowjob',
        'Maid',
        'Lesbian',
        'Outdoor',
        'Nude Girls',
        'Bathroom',
        'Gay',
        'Groupsex',
        'Desi Hidden Sex',
        'Indian',
      ],
    },
  );

  static const PluginModel desi49OfficialPlugin = PluginModel(
    id: 'com.community.desi49',
    name: 'Desi49 Free Indian Adult Videos',
    version: '1.0.0',
    description: 'Stream trending Desi MMS, Exclusive Indian Adult Web Series, Bhabhi, Aunty and viral hot clips in HD.',
    author: 'Desi49 Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://desi49.nl/wp-content/uploads/2026/04/Desihub.png',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/desi49_provider.json',
    sourceUrl: 'https://www.desi49.nl',
    supportedDomains: [
      'desi49.nl',
      'www.desi49.nl',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://www.desi49.nl',
      'category': '18+ Adult',
      'is18Plus': true,
      'isAdult': true,
      'catalogEndpoint': 'https://www.desi49.nl/page/{page}/',
      'searchEndpoint': 'https://www.desi49.nl/page/{page}/?s={query}',
      'categories': [
        'All',
        'Latest Videos',
        'Indian',
        'Desi',
        'Bhabhi',
        'Aunty',
        'MMS',
        'Exclusive',
        'Hardcore',
        'Blowjob',
        'Threesome',
        'Celebrity',
        'Public',
        'Viral',
        'Others',
      ],
    },
  );

  static const PluginModel mydesiOfficialPlugin = PluginModel(
    id: 'com.community.mydesi',
    name: 'Mydesi 18+ Indian Adult Streams',
    version: '1.0.0',
    description: 'Stream trending Desi MMS, Indian Adult Web Series, Bhabhi, Aunty and viral hot clips from Mydesi network in HD.',
    author: 'Mydesi Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://p4455.com/wp-content/uploads/2026/01/mydesi-logo.png',
    downloadUrl: '',
    sourceUrl: 'https://p4455.com',
    supportedDomains: [
      'mydesi.net',
      'www.mydesi.net',
      'p4455.com',
      'www.p4455.com',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://p4455.com',
      'category': '18+ Adult',
      'is18Plus': true,
      'isAdult': true,
      'catalogEndpoint': 'https://p4455.com/page/{page}/',
      'searchEndpoint': 'https://p4455.com/page/{page}/?s={query}',
      'categories': [
        'All',
        'Latest Videos',
        'Indian',
        'Desi',
        'Bhabhi',
        'Aunty',
        'MMS',
        'Exclusive',
        'Hardcore',
        'Blowjob',
        'Threesome',
        'Celebrity',
        'Public',
        'Viral',
        'Others',
      ],
    },
  );

  static const PluginModel pornhubOfficialPlugin = PluginModel(
    id: 'com.community.pornhub',
    name: 'Pornhub HD Videos',
    version: '1.0.0',
    description: 'Stream high-definition videos, trending clips, and explore channels directly from Pornhub with high-speed playback.',
    author: 'Pornhub Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://ci.phncdn.com/www-static/favicon.ico',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/pornhub_provider.json',
    sourceUrl: 'https://de.pornhub.org',
    supportedDomains: [
      'pornhub.org',
      'www.pornhub.org',
      'de.pornhub.org',
      'www.de.pornhub.org',
      'pornhub.com',
      'www.pornhub.com',
      'pornhubpremium.com',
      'phncdn.com',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://de.pornhub.org',
      'category': '18+ Adult',
      'is18Plus': true,
      'isAdult': true,
      'catalogEndpoint': 'https://www.pornhub.org/video?page={page}',
      'searchEndpoint': 'https://www.pornhub.org/video/search?search={query}&page={page}',
      'categories': [
        'All',
        'Trending',
        'Most Viewed',
        'Top Rated',
        'Indian',
        'Desi',
        'HD',
        'Amateur',
        'Verified Amateurs',
        'POV',
        'Blowjob',
        'Lesbian',
        'MILF',
        'Teen',
        'Threesome',
        'Anal',
        'Mature',
        'Japanese',
      ],
    },
  );

  static const PluginModel xhamsterOfficialPlugin = PluginModel(
    id: 'com.community.xhamster',
    name: 'xHamster 4K Streams',
    version: '1.0.0',
    description: 'Stream 4K Ultra HD videos, trending clips, and categories from xHamster with instant playback & mirror racing.',
    author: 'xHamster Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://static-assets-xh.xhcdn.com/v3/favicon.ico',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/xhamster_provider.json',
    sourceUrl: 'https://xhamster.com',
    supportedDomains: [
      'xhamster.com',
      'www.xhamster.com',
      'xhwide.com',
      'www.xhwide.com',
      'xhopen.com',
      'www.xhopen.com',
      'xhamster2.desi',
      'xhamster.gold',
      'xhamster.pet',
      'xhcdn.com',
      'xhpingcdn.com',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://xhwide.com',
      'category': '18+ Adult',
      'is18Plus': true,
      'isAdult': true,
      'catalogEndpoint': 'https://xhwide.com/best/{page}',
      'searchEndpoint': 'https://xhwide.com/search/{query}/{page}',
      'categories': [
        'All',
        'Best',
        'Trending',
        'Indian',
        'Desi',
        '4K',
        'HD',
        'Amateur',
        'POV',
        'Blowjob',
        'Lesbian',
        'MILF',
        'Teen',
        'Threesome',
        'Anal',
        'Mature',
        'Japanese',
        'Hardcore',
      ],
    },
  );

  static const PluginModel pimpbunnyOfficialPlugin = PluginModel(
    id: 'com.community.pimpbunny',
    name: 'PimpBunny HD Streams',
    version: '1.0.0',
    description: 'Stream Ultra HD adult videos, trending clips, model channels and exclusive content from PimpBunny with high-speed direct playback.',
    author: 'PimpBunny Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://pimpbunny.com/static/v2/images/favicon/favicon-32x32.png',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/pimpbunny_provider.json',
    sourceUrl: 'https://pimpbunny.com',
    supportedDomains: [
      'pimpbunny.com',
      'www.pimpbunny.com',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://pimpbunny.com',
      'category': '18+ Adult',
      'is18Plus': true,
      'isAdult': true,
      'catalogEndpoint': 'https://pimpbunny.com/videos/{page}',
      'searchEndpoint': 'https://pimpbunny.com/search/{query}/{page}',
      'categories': [
        'All',
        'Trending',
        'Most Viewed',
        'Best Rated',
        'Exclusive',
        '4K',
        'BBC',
        'MILF',
        'Big Boobs',
        'Blowjob',
        'Anal',
        'Lesbian',
        'Threesome',
        'Deep Throat',
        'Cosplay',
        'Asian',
        'PAWG',
        'Double Penetration',
        'Fetish',
        'Striptease',
        'Seduction',
        'Masturbation',
        'Sex',
        'Bunnies',
      ],
    },
  );

  static const PluginModel tikpornOfficialPlugin = PluginModel(
    id: 'com.community.tikporn',
    name: 'TikPorn 18+ Reels',
    version: '1.0.0',
    description: 'TikTok-style short vertical adult reels from TikPorn. Vertical scroll feed, extracted video URLs, profile grid, and smooth playback.',
    author: 'TikPorn Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://tik.porn/favicon.ico',
    downloadUrl: '',
    sourceUrl: 'https://tik.porn',
    supportedDomains: [
      'tik.porn',
      'www.tik.porn',
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://tik.porn',
      'category': '18+ Adult',
      'is18Plus': true,
      'isAdult': true,
      'catalogEndpoint': 'https://tik.porn/{page}',
      'searchEndpoint': 'https://tik.porn/search/{query}/{page}',
      'categories': [
        'All',
        'Latest',
        'Trending',
        'Indian',
        'Desi',
        'Amateur',
        'POV',
        'MILF',
        'Teen',
        'Hardcore',
      ],
    },
  );

  static const PluginModel pwStudyOfficialPlugin = PluginModel(
    id: 'in.stream.pwstudy',
    name: 'PW Study Courses & Batches',
    version: '1.0.0',
    description: 'Explore and stream PhysicsWallah live batches, subjects, video lectures, notes & study materials with 24h study key.',
    author: 'PW Community',
    type: PluginType.websiteScraper,
    iconUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/assets/pw_study.png',
    downloadUrl: 'https://raw.githubusercontent.com/NeoEveyka/HeyEV-Plugins/main/plugins/pwstudy_provider.json',
    sourceUrl: 'https://pwthor.live',
    supportedDomains: [
      'pwthor.live',
      'physicswallah.live',
      'pw.live',
      'penpencil.co',
      'proxy.streamvideo.co.in'
    ],
    isEnabled: true,
    isInstalled: false,
    config: {
      'baseUrl': 'https://pwthor.live',
      'categories': [
        'All',
        'JEE',
        'NEET',
        'Class 12',
        'Class 11',
        'Class 10',
        'Foundation',
        'Upskilling',
      ],
    },
  );

  Future<void> _saveInstalledPlugins() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = _installedPlugins.map((p) => p.toJson()).toList();
      await prefs.setString(_installedPluginsKey, jsonEncode(jsonList));
    } catch (e) {
      debugPrint("Error saving installed plugins: $e");
    }
  }

  Future<void> _saveRepositories() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_repositoriesKey, _repositoryUrls);
    } catch (e) {
      debugPrint("Error saving repository URLs: $e");
    }
  }

  // ── Public Repository Management ──────────────────────────────────────────

  /// Fetches repo.json from all configured Git repositories
  Future<List<PluginRepositoryModel>> refreshRepositories() async {
    final results = await Future.wait(
      _repositoryUrls.map((repoUrl) async {
        try {
          final res = await _httpClient
              .get(Uri.parse(repoUrl))
              .timeout(const Duration(seconds: 8));
          if (res.statusCode == 200) {
            final data = jsonDecode(res.body);
            if (data is Map) {
              final repo = PluginRepositoryModel.fromJson(
                Map<String, dynamic>.from(data),
                sourceUrl: repoUrl,
              );
              // Purge any AuntyMaza references from remote plugins
              final sanitizedPlugins = repo.plugins
                  .where((p) =>
                      !p.id.toLowerCase().contains('auntymaza') &&
                      !p.name.toLowerCase().contains('auntymaza'))
                  .toList();
              return repo.copyWith(plugins: sanitizedPlugins);
            }
          }
        } catch (e) {
          debugPrint("Failed to fetch repository from $repoUrl: $e");
        }
        return null;
      }),
    );

    final List<PluginRepositoryModel> updated =
        results.whereType<PluginRepositoryModel>().toList();

    _loadedRepositories.clear();
    _loadedRepositories.addAll(updated);
    return _loadedRepositories;
  }

  /// Adds a new public GitHub or custom git repository URL
  Future<bool> addRepository(String url) async {
    final clean = url.trim();
    if (clean.isEmpty) return false;
    if (_repositoryUrls.contains(clean)) return true;

    // Validate by attempting to fetch
    try {
      final res = await _httpClient
          .get(Uri.parse(clean))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map && (data.containsKey('plugins') || data.containsKey('repositoryName'))) {
          _repositoryUrls.add(clean);
          await _saveRepositories();
          await refreshRepositories();
          return true;
        }
      }
    } catch (e) {
      debugPrint("Validation error for new repository: $e");
    }
    return false;
  }

  Future<void> removeRepository(String url) async {
    _repositoryUrls.remove(url);
    _loadedRepositories.removeWhere((r) => r.repositoryUrl == url);
    await _saveRepositories();
  }

  /// Returns all available plugins from all loaded repositories
  List<PluginModel> getAvailablePlugins() {
    final Map<String, PluginModel> map = {};
    for (final repo in _loadedRepositories) {
      for (final p in repo.plugins) {
        if (p.id.toLowerCase().contains('auntymaza') || p.name.toLowerCase().contains('auntymaza')) {
          continue;
        }
        // Match with local installed status
        final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == p.id);
        if (installedIndex != -1) {
          final installed = _installedPlugins[installedIndex];
          map[p.id] = p.copyWith(
            isInstalled: true,
            isEnabled: installed.isEnabled,
            installedAt: installed.installedAt,
          );
        } else {
          map[p.id] = p.copyWith(isInstalled: false);
        }
      }
    }

    // Also include any locally installed plugin not present in remote repos
    for (final ip in _installedPlugins) {
      if (ip.id.toLowerCase().contains('auntymaza') || ip.name.toLowerCase().contains('auntymaza')) {
        continue;
      }
      if (!map.containsKey(ip.id)) {
        map[ip.id] = ip;
      }
    }

    // Ensure official HotPic plugin is always present in catalog/store
    if (!map.containsKey('com.community.hotpic')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'com.community.hotpic');
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['com.community.hotpic'] = hotpicOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official VegaMovies plugin is always present in catalog/store
    if (!map.containsKey('in.stream.vegamovies')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'in.stream.vegamovies');
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['in.stream.vegamovies'] = vegamoviesOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official KamaBaba plugin is always present in catalog/store
    if (!map.containsKey('com.community.kamababa')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'com.community.kamababa' || ip.id.contains('kamababa'));
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['com.community.kamababa'] = kamababaOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official Desi49 plugin is always present in catalog/store
    if (!map.containsKey('com.community.desi49')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'com.community.desi49' || ip.id.contains('desi49'));
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['com.community.desi49'] = desi49OfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official Mydesi plugin is always present in catalog/store
    if (!map.containsKey('com.community.mydesi')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'com.community.mydesi' || ip.id.contains('mydesi'));
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['com.community.mydesi'] = mydesiOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official Pornhub plugin is always present in catalog/store
    if (!map.containsKey('com.community.pornhub')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'com.community.pornhub' || ip.id.contains('pornhub'));
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['com.community.pornhub'] = pornhubOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official xHamster plugin is always present in catalog/store
    if (!map.containsKey('com.community.xhamster')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'com.community.xhamster' || ip.id.contains('xhamster'));
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['com.community.xhamster'] = xhamsterOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official PimpBunny plugin is always present in catalog/store
    if (!map.containsKey('com.community.pimpbunny')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'com.community.pimpbunny' || ip.id.contains('pimpbunny'));
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['com.community.pimpbunny'] = pimpbunnyOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official TikPorn plugin is always present in catalog/store
    if (!map.containsKey('com.community.tikporn')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'com.community.tikporn' || ip.id.contains('tikporn'));
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['com.community.tikporn'] = tikpornOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official PW Study plugin is always present in catalog/store (default uninstalled)
    if (!map.containsKey('in.stream.pwstudy')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'in.stream.pwstudy' || ip.id.contains('pwstudy'));
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['in.stream.pwstudy'] = pwStudyOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official GaiaFlix plugin is always present in catalog/store
    if (!map.containsKey('in.stream.gaiaflix')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'in.stream.gaiaflix' || ip.isGaiaFlix);
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['in.stream.gaiaflix'] = gaiaflixOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Ensure official FrameXTV plugin is always present in catalog/store
    if (!map.containsKey('in.stream.framextv')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'in.stream.framextv' || ip.isFrameXTV);
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['in.stream.framextv'] = framextvOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Purge WowMovie from store catalog if present in remote repos
    map.removeWhere((k, p) =>
        k == 'in.stream.wowmovie' ||
        p.isWowMovie ||
        p.name.toLowerCase().contains('wowmovie'));

    // Ensure official HDHub4u plugin is always present in catalog/store
    if (!map.containsKey('in.stream.hdhub4u')) {
      final installedIndex = _installedPlugins.indexWhere((ip) => ip.id == 'in.stream.hdhub4u' || ip.isHdhub);
      final isInst = installedIndex != -1;
      final installed = isInst ? _installedPlugins[installedIndex] : null;
      map['in.stream.hdhub4u'] = hdhub4uOfficialPlugin.copyWith(
        isInstalled: isInst,
        isEnabled: installed?.isEnabled ?? true,
      );
    }

    // Merge any Admin Custom Plugins deployed via Cloudflare D1
    for (final acp in _adminCustomPlugins) {
      if (!map.containsKey(acp.id)) {
        map[acp.id] = acp;
      }
    }

    final List<PluginModel> list = [];
    for (final p in map.values) {
      if (p.id.toLowerCase().contains('auntymaza') || p.name.toLowerCase().contains('auntymaza')) {
        continue;
      }
      final isVer = _verifiedPluginIds.contains(p.id) || p.isVerified;
      final isFeat = _featuredPluginIds.contains(p.id) || p.isFeatured;
      final isBlack = _blacklistedPluginIds.contains(p.id) || p.isBlacklisted;

      list.add(p.copyWith(
        isVerified: isVer,
        isFeatured: isFeat,
        isBlacklisted: isBlack,
      ));
    }

    // Sort: Featured first, then verified, then name
    list.sort((a, b) {
      if (a.isFeatured != b.isFeatured) {
        return a.isFeatured ? -1 : 1;
      }
      if (a.isVerified != b.isVerified) {
        return a.isVerified ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return list;
  }

  /// Returns only currently ACTIVE (enabled and not blacklisted) installed plugins
  List<PluginModel> get activePlugins =>
      _installedPlugins.where((p) => p.isEnabled && !_blacklistedPluginIds.contains(p.id)).toList();

  /// Returns only currently DISABLED installed plugins
  List<PluginModel> get disabledPlugins =>
      _installedPlugins.where((p) => !p.isEnabled && !_blacklistedPluginIds.contains(p.id)).toList();

  /// Checks if a plugin is currently installed, active, and safe
  bool isPluginActive(String id) =>
      _installedPlugins.any((p) => p.id == id && p.isEnabled && !_blacklistedPluginIds.contains(p.id));

  /// Checks if a plugin is installed locally
  bool isPluginInstalled(String id) =>
      _installedPlugins.any((p) => p.id == id && p.isInstalled);

  // ── Plugin Installation & Control ─────────────────────────────────────────

  Future<bool> installPlugin(PluginModel plugin) async {
    try {
      PluginModel toInstall = plugin;

      // If plugin provides a downloadUrl for extended config, fetch it
      if (plugin.downloadUrl.isNotEmpty && (plugin.config.isEmpty || plugin.downloadUrl.endsWith('.json'))) {
        try {
          final res = await _httpClient
              .get(Uri.parse(plugin.downloadUrl))
              .timeout(const Duration(seconds: 6));
          if (res.statusCode == 200) {
            final data = jsonDecode(res.body);
            if (data is Map) {
              toInstall = PluginModel.fromJson(Map<String, dynamic>.from(data));
            }
          }
        } catch (_) {}
      }

      toInstall = toInstall.copyWith(
        isInstalled: true,
        isEnabled: true,
        installedAt: DateTime.now(),
      );

      final index = _installedPlugins.indexWhere((p) => p.id == toInstall.id);
      if (index != -1) {
        _installedPlugins[index] = toInstall;
      } else {
        _installedPlugins.add(toInstall);
      }

      await _saveInstalledPlugins();
      return true;
    } catch (e) {
      debugPrint("Error installing plugin: $e");
      return false;
    }
  }

  Future<void> uninstallPlugin(String pluginId) async {
    // Prevent uninstallation of core default plugins (HDHub4u & FrameXTV)
    if (pluginId == 'in.stream.hdhub4u' || pluginId == 'in.stream.framextv') {
      debugPrint("Core default plugin $pluginId cannot be uninstalled");
      return;
    }
    _installedPlugins.removeWhere((p) => p.id == pluginId);
    await _saveInstalledPlugins();
  }

  Future<void> togglePlugin(String pluginId, bool enabled) async {
    final index = _installedPlugins.indexWhere((p) => p.id == pluginId);
    if (index != -1) {
      _installedPlugins[index] = _installedPlugins[index].copyWith(isEnabled: enabled);
      await _saveInstalledPlugins();
    }
  }

  Future<bool> importPluginFromJson(String jsonString) async {
    try {
      final data = jsonDecode(jsonString);
      if (data is Map) {
        final plugin = PluginModel.fromJson(Map<String, dynamic>.from(data));
        if (plugin.id.isNotEmpty && plugin.name.isNotEmpty) {
          return await installPlugin(plugin);
        }
      }
    } catch (e) {
      debugPrint("Failed to import plugin from JSON: $e");
    }
    return false;
  }

  Future<bool> importPluginFromUrl(String url) async {
    try {
      final res = await _httpClient
          .get(Uri.parse(url.trim()))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return await importPluginFromJson(res.body);
      }
    } catch (e) {
      debugPrint("Failed to import plugin from URL: $e");
    }
    return false;
  }

  /// Automatically creates and installs a custom website plugin using only its Name & Website URL.
  /// Automatically extracts domain, configures favicon, scraper engine, and sets up default UI integration.
  Future<PluginModel?> createAndInstallWebsitePlugin({
    required String name,
    required String url,
    String? category,
    bool is18Plus = false,
  }) async {
    try {
      var cleanUrl = url.trim();
      if (cleanUrl.isEmpty) return null;
      if (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
        cleanUrl = 'https://$cleanUrl';
      }

      final uri = Uri.tryParse(cleanUrl);
      if (uri == null || uri.host.isEmpty) return null;

      final host = uri.host.toLowerCase();
      final cleanHost = host.startsWith('www.') ? host.substring(4) : host;
      final baseUrl = '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
      final cleanName = name.trim().isNotEmpty ? name.trim() : cleanHost;

      // Deterministic yet unique ID for this website plugin
      final sanitizedHost = cleanHost.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      final pluginId = 'custom.web.${sanitizedHost}_${DateTime.now().millisecondsSinceEpoch % 100000}';

      // Favicon from Google high-resolution favicon service
      final iconUrl = 'https://www.google.com/s2/favicons?domain=$cleanHost&sz=128';

      // Supported domain variants for automatic URL interception & player matching
      final List<String> supportedDomains = [
        cleanHost,
        if (!host.startsWith('www.')) 'www.$cleanHost',
      ];

      // Smart search endpoint detection
      final searchEndpoint = cleanUrl.contains('?')
          ? '$cleanUrl&s={query}'
          : (cleanUrl.endsWith('/') ? '$cleanUrl?s={query}' : '$cleanUrl/?s={query}');

      final config = <String, dynamic>{
        'baseUrl': baseUrl,
        'catalogEndpoint': cleanUrl,
        'searchEndpoint': searchEndpoint,
        'websiteUrl': cleanUrl,
        'isCustomWebsite': true,
        'isAdult': is18Plus,
        'categories': [category ?? 'All', 'Latest', 'Trending', 'Videos'],
        'streamExtractionRegex': r'''(https?:\/\/[^"'\s]+\.(?:mp4|m3u8|mkv|webm|ts)(?:\?[^"'\s]*)?)''',
      };

      final plugin = PluginModel(
        id: pluginId,
        name: cleanName,
        version: '1.0.0',
        description: 'Custom website extension for $cleanName ($cleanHost)',
        author: 'Custom / User',
        type: PluginType.websiteScraper,
        iconUrl: iconUrl,
        sourceUrl: cleanUrl,
        supportedDomains: supportedDomains,
        isEnabled: true,
        isInstalled: true,
        installedAt: DateTime.now(),
        config: config,
      );

      final success = await installPlugin(plugin);
      if (success) {
        return plugin;
      }
    } catch (e) {
      debugPrint("Error creating custom website plugin: $e");
    }
    return null;
  }

  // ── URL Extraction Interceptor Hook ───────────────────────────────────────

  /// Intercepts any URL in the app and checks if an active installed plugin can extract it
  Future<ExtractionResult?> tryExtractWithPlugins(String rawUrl) async {
    if (!_isInitialized) await init();

    final cleanUrl = rawUrl.trim();
    if (cleanUrl.isEmpty) return null;

    Uri? uri;
    try {
      uri = Uri.parse(cleanUrl);
    } catch (_) {
      return null;
    }

    final host = uri.host.toLowerCase();

    for (final plugin in _installedPlugins) {
      if (!plugin.isEnabled || _blacklistedPluginIds.contains(plugin.id)) continue;

      bool matches = false;
      for (final domain in plugin.supportedDomains) {
        if (host.contains(domain) || cleanUrl.toLowerCase().contains(domain)) {
          matches = true;
          break;
        }
      }

      if (matches) {
        try {
          final res = await _executePluginExtraction(plugin, cleanUrl);
          if (res != null && res.success) {
            return res;
          }
        } catch (e) {
          debugPrint("Plugin ${plugin.id} extraction attempt note: $e");
        }
      }
    }

    return null;
  }

  Future<ExtractionResult?> _executePluginExtraction(PluginModel plugin, String targetUrl) async {
    // 0. If disabled or blacklisted, NEVER execute
    if (!plugin.isEnabled || _blacklistedPluginIds.contains(plugin.id)) {
      return null;
    }

    final cfg = plugin.config;
    final extractType = (cfg['extractType'] ?? 'api').toString().toLowerCase();

    // Direct Video Link Fast-Path
    final targetLower = targetUrl.toLowerCase().split('?').first;
    if (targetLower.endsWith('.mp4') ||
        targetLower.endsWith('.m3u8') ||
        targetLower.endsWith('.mkv') ||
        targetLower.endsWith('.webm')) {
      final fileName = targetUrl.split('/').last.split('?').first;
      return ExtractionResult(
        success: true,
        title: fileName.isNotEmpty ? fileName : plugin.name,
        thumbnailUrl: plugin.iconUrl,
        extractedMp4Url: targetUrl,
        category: plugin.type.displayName,
        headers: cfg['headers'] is Map ? Map<String, String>.from(cfg['headers']) : null,
        message: "Direct stream via ${plugin.name}",
      );
    }

    // 1. Dailymotion built-in plugin engine rule
    if (plugin.id == 'com.community.dailymotion' || extractType == 'dailymotion' || targetUrl.contains('dailymotion.com') || targetUrl.contains('dai.ly')) {
      final idMatch = RegExp(r'(?:video/|dai\.ly/)([a-zA-Z0-9]+)').firstMatch(targetUrl);
      final videoId = idMatch?.group(1);
      if (videoId != null && videoId.isNotEmpty) {
        try {
          final metaUrl = 'https://api.dailymotion.com/video/$videoId?fields=id,title,thumbnail_720_url,duration';
          final playerMetaUrl = 'https://www.dailymotion.com/player/metadata/video/$videoId';

          final responses = await Future.wait<http.Response?>([
            _httpClient
                .get(Uri.parse(metaUrl))
                .timeout(const Duration(seconds: 5))
                .then<http.Response?>((r) => r)
                .catchError((e) {
              debugPrint("Dailymotion metadata fetch note: $e");
              return null;
            }),
            _httpClient
                .get(Uri.parse(playerMetaUrl))
                .timeout(const Duration(seconds: 5))
                .then<http.Response?>((r) => r)
                .catchError((e) {
              debugPrint("Dailymotion player metadata fetch note: $e");
              return null;
            }),
          ]);
          final resMeta = responses[0];
          final resPlayer = responses[1];

          String title = "Dailymotion Video";
          String thumb = "";
          String stream = "";

          if (resMeta != null && resMeta.statusCode == 200) {
            final j = jsonDecode(resMeta.body);
            title = j['title'] ?? title;
            thumb = j['thumbnail_720_url'] ?? "";
          }

          if (resPlayer != null && resPlayer.statusCode == 200) {
            final jp = jsonDecode(resPlayer.body);
            final qualities = jp['qualities'] as Map<String, dynamic>?;
            if (qualities != null) {
              final autoList = qualities['auto'] as List?;
              if (autoList != null && autoList.isNotEmpty) {
                stream = autoList.first['url'] ?? '';
              }
            }
          }

          // Fallback: Embed page scraping
          if (stream.isEmpty) {
            try {
              final embedUrl = 'https://www.dailymotion.com/embed/video/$videoId';
              final embedRes = await _httpClient.get(Uri.parse(embedUrl), headers: {
                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
              }).timeout(const Duration(seconds: 5));
              if (embedRes.statusCode == 200) {
                final hlsMatch = RegExp(r'"(https?://[^"]+\.m3u8[^"]*)"').firstMatch(embedRes.body);
                if (hlsMatch != null) {
                  stream = hlsMatch.group(1)!.replaceAll(r'\/', '/');
                }
              }
            } catch (_) {}
          }

          if (stream.isNotEmpty) {
            return ExtractionResult(
              success: true,
              title: title,
              thumbnailUrl: thumb,
              extractedMp4Url: stream,
              category: "Plugin Extracted",
              headers: {
                'Referer': 'https://www.dailymotion.com/',
                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
              },
              message: "Extracted via ${plugin.name}",
            );
          }
        } catch (_) {}
      }
    }

    // 2. Internet Archive direct streaming rule
    if (plugin.id == 'org.community.archiveorg' || targetUrl.contains('archive.org/details/')) {
      final idMatch = RegExp(r'archive\.org/details/([^/?#]+)').firstMatch(targetUrl);
      final identifier = idMatch?.group(1);
      if (identifier != null && identifier.isNotEmpty) {
        final streamUrl = 'https://archive.org/download/$identifier/$identifier.mp4';
        final thumbUrl = 'https://archive.org/services/img/$identifier';
        final title = identifier.replaceAll(RegExp(r'[-_]'), ' ');

        return ExtractionResult(
          success: true,
          title: title,
          thumbnailUrl: thumbUrl,
          extractedMp4Url: streamUrl,
          category: "Public Domain / Archive",
          message: "Extracted via ${plugin.name}",
        );
      }
    }

    // 2b. HotPic direct & album extractor rule
    if (plugin.isHotPic ||
        DomainResolverService.isHotPicUrl(targetUrl) ||
        targetUrl.contains('hotpic')) {
      try {
        final detail = await HotPicService.instance.fetchAlbumDetail(targetUrl);
        if (detail != null) {
          final firstVideo = detail.videos.isNotEmpty ? detail.videos.first : null;
          final firstImage = detail.images.isNotEmpty ? detail.images.first : null;
          final streamUrl = firstVideo?.contentUrl ?? firstImage?.contentUrl ?? detail.album.url;
          final thumbUrl = detail.album.coverUrl.isNotEmpty
              ? detail.album.coverUrl
              : (firstVideo?.thumbnailUrl ?? firstImage?.thumbnailUrl ?? '');

          return ExtractionResult(
            success: true,
            title: detail.album.title,
            thumbnailUrl: thumbUrl,
            extractedMp4Url: firstVideo != null ? streamUrl : null,
            category: "18+ / Adult",
            headers: const {
              'Referer': 'https://hotpic2.cc/',
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            },
            message: "Extracted via HotPic (${detail.items.length} items)",
          );
        }
      } catch (e) {
        debugPrint("HotPic extraction rule error: $e");
      }
    }

    // 3. Declarative Regex / HTML Stream Extractor Rule
    final regexPattern = cfg['streamExtractionRegex']?.toString() ??
        cfg['regex']?.toString() ??
        (extractType == 'regex' ? cfg['pattern']?.toString() : null);

    if (regexPattern != null && regexPattern.isNotEmpty) {
      try {
        final Map<String, String> headers = {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        };
        if (cfg['headers'] is Map) {
          headers.addAll(Map<String, String>.from(cfg['headers']));
        }

        final pageRes = await _httpClient
            .get(Uri.parse(targetUrl), headers: headers)
            .timeout(const Duration(seconds: 7));
        if (pageRes.statusCode == 200) {
          final body = pageRes.body;
          final reg = RegExp(regexPattern, caseSensitive: false);
          final match = reg.firstMatch(body);
          if (match != null) {
            final streamUrl = (match.groupCount >= 1 ? match.group(1) : match.group(0))
                ?.replaceAll(r'\/', '/')
                .trim();

            if (streamUrl != null && streamUrl.isNotEmpty) {
              final titleMatch = RegExp(r'<title>(.*?)</title>', caseSensitive: false).firstMatch(body);
              final ogTitleMatch = RegExp(r'<meta\s+property=["\x27]og:title["\x27]\s+content=["\x27](.*?)["\x27]', caseSensitive: false).firstMatch(body);
              final pageTitle = ogTitleMatch?.group(1) ?? titleMatch?.group(1) ?? plugin.name;

              final ogImageMatch = RegExp(r'<meta\s+property=["\x27]og:image["\x27]\s+content=["\x27](.*?)["\x27]', caseSensitive: false).firstMatch(body);
              final pageThumb = ogImageMatch?.group(1) ?? plugin.iconUrl;

              return ExtractionResult(
                success: true,
                title: pageTitle.replaceAll('&amp;', '&').trim(),
                thumbnailUrl: pageThumb.trim(),
                extractedMp4Url: streamUrl,
                category: plugin.type.displayName,
                headers: headers,
                message: "Extracted via ${plugin.name}",
              );
            }
          }
        }
      } catch (e) {
        debugPrint("Regex extraction attempt note: $e");
      }
    }

    // 4. Generic Declarative API / JSON Rule
    if (extractType == 'api' || cfg['streamEndpoint'] != null) {
      final endpoint = cfg['streamEndpoint']?.toString();
      if (endpoint != null && endpoint.isNotEmpty) {
        final resolvedUrl = endpoint.replaceAll('{url}', Uri.encodeComponent(targetUrl));
        final res = await _httpClient
            .get(Uri.parse(resolvedUrl))
            .timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          if (data is Map) {
            final stream = data['streamUrl'] ?? data['stream'] ?? data['url'] ?? data['file'];
            final title = data['title'] ?? "Stream";
            final thumb = data['thumbnail'] ?? data['poster'] ?? "";
            if (stream != null && stream.toString().isNotEmpty) {
              return ExtractionResult(
                success: true,
                title: title.toString(),
                thumbnailUrl: thumb.toString(),
                extractedMp4Url: stream.toString(),
                category: "Plugin",
                headers: cfg['headers'] is Map ? Map<String, String>.from(cfg['headers']) : null,
                message: "Extracted via ${plugin.name}",
              );
            }
          }
        }
      }
    }

    return null;
  }

  // ── Scraper Catalog & Content Engine ──────────────────────────────────────

  /// Fetches media catalog from a website scraper, movies scraper or IPTV plugin
  Future<List<PluginMediaItem>> fetchCatalog(
    PluginModel plugin, {
    int page = 1,
    String category = 'All',
  }) async {
    final List<PluginMediaItem> items = [];

    // 0. If disabled or blacklisted, NEVER fetch content
    if (!plugin.isEnabled || _blacklistedPluginIds.contains(plugin.id)) {
      return items;
    }

    final cfg = plugin.config;

    // 1. Live TV / IPTV M3U Playlist Handling
    if (plugin.isIptv || cfg['playlistUrls'] != null || (cfg['catalogEndpoint']?.toString().contains('.m3u') == true)) {
      final List<String> playlistUrls = [];
      if (cfg['playlistUrls'] is List) {
        playlistUrls.addAll((cfg['playlistUrls'] as List).map((e) => e.toString()));
      }
      final catEp = cfg['catalogEndpoint']?.toString();
      if (catEp != null && catEp.isNotEmpty && !playlistUrls.contains(catEp)) {
        playlistUrls.add(catEp);
      }

      for (final pUrl in playlistUrls) {
        try {
          final res = await _httpClient
              .get(Uri.parse(pUrl))
              .timeout(const Duration(seconds: 8));
          if (res.statusCode == 200 && res.body.contains('#EXTINF')) {
            final parsed = _parseM3u(res.body, plugin);
            items.addAll(parsed);
            if (items.isNotEmpty) break;
          }
        } catch (e) {
          debugPrint("IPTV playlist fetch error for $pUrl: $e");
        }
      }

      if (category != 'All' && items.isNotEmpty) {
        return items.where((it) => it.category.toLowerCase() == category.toLowerCase()).toList();
      }
      return items;
    }

    // 1b. HDHub4u Movies & Series Scraper Engine
    if (plugin.isHdhub || plugin.id == 'in.stream.hdhub4u') {
      try {
        final movies = await HdMoviesService.instance.fetchCatalog(page: page, category: category);
        for (final m in movies) {
          items.add(PluginMediaItem(
            id: 'hd_${m.id}',
            pluginId: plugin.id,
            title: m.cleanTitle.isNotEmpty ? m.cleanTitle : m.title,
            originalUrl: m.postUrl,
            thumbnailUrl: m.posterUrl,
            description: "${m.category} • ${m.year} • ${m.rating} ★",
            category: m.category,
            extra: {'hdMediaItem': m.toJson()},
          ));
        }
      } catch (e) {
        debugPrint("HDHub4u plugin fetch error: $e");
      }
      return items;
    }

    // 1d. WowMovie HD Cinema Scraper Engine
    if (plugin.isWowMovie || plugin.id == 'in.stream.wowmovie') {
      try {
        List<WowMovieItem> wmItems = [];
        final cat = category.toLowerCase();
        if (cat == 'top 10' || cat == 'top10') {
          wmItems = await WowMovieService.instance.fetchTop10(page: page);
        } else if (cat == 'indian movies' || cat == 'bollywood') {
          wmItems = await WowMovieService.instance.fetchIndianMovies(page: page);
        } else if (cat == 'indian web series' || cat == 'series' || cat == 'web series') {
          wmItems = await WowMovieService.instance.fetchIndianWebseries(page: page);
        } else if (cat == 'south indian' || cat == 'south') {
          wmItems = await WowMovieService.instance.fetchSouthIndian(page: page);
        } else if (cat == 'hollywood') {
          wmItems = await WowMovieService.instance.fetchHollywood(page: page);
        } else if (cat == 'anime') {
          wmItems = await WowMovieService.instance.fetchAnime(page: page);
        } else if (cat == 'top rated') {
          wmItems = await WowMovieService.instance.fetchTopRated(page: page);
        } else {
          wmItems = await WowMovieService.instance.fetchTrending(page: page);
        }
        for (final m in wmItems) {
          final server = WowMovieService.defaultServer;
          final embedUrl = server.getEmbedUrl(m.id, isTv: m.isTv);
          items.add(PluginMediaItem(
            id: 'wowmovie_${m.id}',
            pluginId: plugin.id,
            title: m.title,
            originalUrl: embedUrl,
            streamUrl: embedUrl,
            thumbnailUrl: m.posterUrl.isNotEmpty ? m.posterUrl : m.backdropUrl,
            description: "${m.isTv ? 'TV Series' : 'Movie'} • ${m.displayRating} ★ • ${m.year}",
            category: m.isTv ? 'Indian Web Series' : 'Indian Movies',
            extra: {'wowMovieItem': m.toJson()},
          ));
        }
      } catch (e) {
        debugPrint("WowMovie plugin fetch error: $e");
      }
      return items;
    }

    // 1c. FrameXTV HD Cinema Scraper Engine
    if (plugin.isFrameXTV || plugin.id == 'in.stream.framextv') {
      try {
        List<FrameXTVItem> fxItems = [];
        final cat = category.toLowerCase();
        if (cat == 'tv series' || cat == 'series') {
          fxItems = await FrameXTVService.instance.fetchTrendingSeries(page: page);
        } else if (cat == 'movies') {
          fxItems = await FrameXTVService.instance.fetchTrendingMovies(page: page);
        } else if (cat == 'anime') {
          fxItems = await FrameXTVService.instance.fetchAnime(page: page);
        } else {
          fxItems = await FrameXTVService.instance.fetchTrending(page: page);
        }
        for (final m in fxItems) {
          items.add(PluginMediaItem(
            id: 'framextv_${m.id}',
            pluginId: plugin.id,
            title: m.title,
            originalUrl: m.embedUrl,
            streamUrl: m.embedUrl,
            thumbnailUrl: m.posterUrl.isNotEmpty ? m.posterUrl : m.backdropUrl,
            description: "${m.isTv ? 'TV Series' : 'Movie'} • ${m.ratingFormatted} ★ • ${m.year}",
            category: m.isTv ? 'TV Series' : 'Movies',
            extra: {'frameXTVItem': m.toJson()},
          ));
        }
      } catch (e) {
        debugPrint("FrameXTV plugin catalog fetch error: $e");
      }
      return items;
    }

    // 2. Internet Archive Catalog Engine
    if (plugin.id == 'org.community.archiveorg') {
      try {
        final url = 'https://archive.org/advancedsearch.php?q=mediatype%3Amovies&fl%5B%5D=identifier,title,description,downloads&sort%5B%5D=downloads+desc&rows=30&page=$page&output=json';
        final res = await _httpClient
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final docs = data['response']?['docs'] as List? ?? [];
          for (final d in docs) {
            final id = d['identifier']?.toString() ?? '';
            final title = d['title']?.toString() ?? id;
            final desc = d['description']?.toString() ?? '';
            if (id.isNotEmpty) {
              items.add(PluginMediaItem(
                id: 'ia_$id',
                pluginId: plugin.id,
                title: title,
                originalUrl: 'https://archive.org/details/$id',
                streamUrl: 'https://archive.org/download/$id/$id.mp4',
                thumbnailUrl: 'https://archive.org/services/img/$id',
                description: desc,
                category: 'Movies & Cinema',
              ));
            }
          }
        }
      } catch (e) {
        debugPrint("ArchiveOrg catalog fetch note: $e");
      }
      return items;
    }

    // 2b. HotPic Albums & Media Scraper Engine
    if (plugin.id == 'com.community.hotpic') {
      try {
        final albums = await HotPicService.instance.fetchAlbums(page: page, category: category);
        for (final a in albums) {
          items.add(PluginMediaItem(
            id: 'hp_${a.id}',
            pluginId: plugin.id,
            title: a.title,
            originalUrl: a.url,
            streamUrl: a.url,
            thumbnailUrl: a.coverUrl,
            description: "${a.photosCount} Photos • ${a.videosCount} Videos • ${a.views} views",
            category: a.hasVideo ? 'Videos' : 'Photos',
          ));
        }
      } catch (e) {
        debugPrint("HotPic plugin fetch error: $e");
      }
      return items;
    }

    // 2c. VegaMovies HD & 4K Scraper Engine
    if (plugin.isVegaMovies || plugin.id == 'in.stream.vegamovies') {
      try {
        final movies = await VegaMoviesService.instance.fetchMovies(page: page, category: category);
        for (final m in movies) {
          items.add(PluginMediaItem(
            id: m.id,
            pluginId: plugin.id,
            title: m.title,
            originalUrl: m.url,
            streamUrl: m.url,
            thumbnailUrl: m.posterUrl,
            description: "${m.category} • ${m.date}",
            category: m.category,
          ));
        }
      } catch (e) {
        debugPrint("VegaMovies plugin fetch error: $e");
      }
      return items;
    }

    // 2c-2. GaiaFlix Movies, Series, Anime, Cartoons Scraper Engine
    if (plugin.isGaiaFlix || plugin.id == 'in.stream.gaiaflix') {
      try {
        List<dynamic> itemsList = [];
        final cat = category.toLowerCase();
        if (cat == 'series') {
          itemsList = await GaiaFlixService.instance.fetchSeries(page: page);
        } else if (cat == 'anime') {
          itemsList = await GaiaFlixService.instance.fetchAnime(page: page);
        } else if (cat == 'cartoons') {
          itemsList = await GaiaFlixService.instance.fetchCartoons(page: page);
        } else if (cat == 'trending') {
          itemsList = await GaiaFlixService.instance.fetchTrending(page: page);
        } else {
          itemsList = await GaiaFlixService.instance.fetchMovies(page: page);
        }
        for (final m in itemsList) {
          items.add(PluginMediaItem(
            id: 'gaia_${m.id}',
            pluginId: plugin.id,
            title: m.displayTitle,
            originalUrl: 'https://gaiaflix.live/#/${m.mediaType}/${m.id}',
            streamUrl: GaiaFlixService.instance.getStreamUrl(mediaType: m.mediaType, id: m.id),
            thumbnailUrl: m.posterUrl,
            description: "${m.mediaType.toUpperCase()} • Rating: ${m.ratingFormatted} • ${m.year}",
            category: m.mediaType == 'tv' ? 'Series' : 'Movies',
          ));
        }
      } catch (e) {
        debugPrint("GaiaFlix plugin fetch error: $e");
      }
      return items;
    }

    // 2d. KamaBaba Desi Streams & MMS Scraper Engine
    if (plugin.isKamaBaba || plugin.id == 'com.community.kamababa') {
      try {
        String? categorySlug;
        if (category.isNotEmpty && category.toLowerCase() != 'all') {
          final matched = KamaBabaService.defaultCategories
              .where((c) =>
                  c.title.toLowerCase() == category.toLowerCase() ||
                  c.slug.toLowerCase() == category.toLowerCase())
              .firstOrNull;
          categorySlug = matched?.slug ?? category.toLowerCase().replaceAll(' ', '-');
        }
        final videos = await KamaBabaService.instance.fetchVideos(
          page: page,
          categorySlug: categorySlug,
        );
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'kb_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} views • ${v.rating} likes",
            category: v.categories.isNotEmpty ? v.categories.first : 'Desi MMS',
          ));
        }
      } catch (e) {
        debugPrint("KamaBaba plugin fetch error: $e");
      }
      return items;
    }

    // 2d-2. Pornhub HD Videos Scraper Engine
    if (plugin.isPornhub || plugin.id == 'com.community.pornhub') {
      try {
        final videos = await PornhubService.instance.fetchVideos(
          page: page,
          categorySlug: category.isNotEmpty && category.toLowerCase() != 'all' ? category.toLowerCase() : null,
        );
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'ph_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} • ${v.uploader}",
            category: 'Pornhub',
          ));
        }
      } catch (e) {
        debugPrint("Pornhub plugin fetch error: $e");
      }
      return items;
    }

    // 2d-3. xHamster 4K Videos Scraper Engine
    if (plugin.isXHamster || plugin.id == 'com.community.xhamster') {
      try {
        final videos = await XHamsterService.instance.fetchVideos(
          page: page,
          categorySlug: category.isNotEmpty && category.toLowerCase() != 'all' ? category.toLowerCase() : null,
        );
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'xh_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} • ${v.uploader}",
            category: 'xHamster',
          ));
        }
      } catch (e) {
        debugPrint("xHamster plugin fetch error: $e");
      }
      return items;
    }

    // 2d-4. PimpBunny HD Videos Scraper Engine
    if (plugin.isPimpbunny || plugin.id == 'com.community.pimpbunny') {
      try {
        final videos = await PimpbunnyService.instance.fetchVideos(
          page: page,
          categorySlug: category.isNotEmpty && category.toLowerCase() != 'all' ? category.toLowerCase() : null,
        );
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'pb_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views}${v.uploader.isNotEmpty ? ' • ${v.uploader}' : ''}",
            category: v.categories.isNotEmpty ? v.categories.first : '18+ Adult',
          ));
        }
      } catch (e) {
        debugPrint("PimpBunny plugin fetch error: $e");
      }
      return items;
    }

    // 2d-5. Mydesi 18+ Indian Streams Scraper Engine
    if (plugin.isMydesi || plugin.id == 'com.community.mydesi') {
      try {
        String? categorySlug;
        String? tagSlug;
        if (category.isNotEmpty && category.toLowerCase() != 'all') {
          final matched = MydesiService.instance.getCategories()
              .where((c) =>
                  c.title.toLowerCase() == category.toLowerCase() ||
                  c.slug.toLowerCase() == category.toLowerCase())
              .firstOrNull;
          categorySlug = matched?.slug ?? category.toLowerCase().replaceAll(' ', '-');
        }
        final videos = await MydesiService.instance.fetchVideos(
          page: page,
          categorySlug: categorySlug,
          tagSlug: tagSlug,
        );
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'mydesi_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} views",
            category: v.categories.isNotEmpty ? v.categories.first : 'Mydesi',
            duration: v.duration,
          ));
        }
      } catch (e) {
        debugPrint("Mydesi plugin fetch error: $e");
      }
      return items;
    }

    // 2d-5. TikPorn 18+ Reels Scraper Engine
    if (plugin.isTikPorn || plugin.id == 'com.community.tikporn') {
      try {
        final videos = await TikPornService.instance.fetchVideos(
          page: page,
          categorySlug: category.isNotEmpty && category.toLowerCase() != 'all' ? category.toLowerCase() : null,
        );
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'tp_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.extractedMp4Url ?? v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.caption} • ${v.duration} • @${v.username}",
            category: 'TikPorn',
            duration: v.duration,
          ));
        }
      } catch (e) {
        debugPrint("TikPorn plugin fetch error: $e");
      }
      return items;
    }

    // 2e. PW Study Courses & Batches Scraper Engine
    if (plugin.isPWStudy || plugin.id == 'in.stream.pwstudy') {
      try {
        final batches = await StudyCourseService.instance.fetchBatches(
          category: category,
        );
        for (final b in batches) {
          items.add(PluginMediaItem(
            id: 'pw_${b.id}',
            pluginId: plugin.id,
            title: b.title,
            originalUrl: b.id,
            thumbnailUrl: b.thumbnail,
            description: b.description.isNotEmpty ? b.description : 'PW Live Batch • ${b.category}',
            category: b.category.isNotEmpty ? b.category : 'PW Study',
            extra: {
              'batch': b.toJson(),
            },
          ));
        }
      } catch (e) {
        debugPrint("PW Study plugin fetch error: $e");
      }
      return items;
    }

    // 3. Generic Declarative Catalog Engine (JSON API or HTML Webpage Scraper)
    final catalogEndpoint = cfg['catalogEndpoint']?.toString();
    if (catalogEndpoint != null && catalogEndpoint.isNotEmpty) {
      try {
        final finalUrl = catalogEndpoint
            .replaceAll('{page}', page.toString())
            .replaceAll('{category}', Uri.encodeComponent(category));
        final Map<String, String> headers = {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        };
        if (cfg['headers'] is Map) {
          headers.addAll(Map<String, String>.from(cfg['headers']));
        }

        final res = await _httpClient
            .get(Uri.parse(finalUrl), headers: headers)
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final bodyText = res.body.trim();
          if (bodyText.startsWith('{') || bodyText.startsWith('[')) {
            final data = jsonDecode(bodyText);
            final list = (data is List) ? data : (data['items'] ?? data['data'] ?? data['results'] as List? ?? []);
            for (final item in list) {
              if (item is Map) {
                items.add(PluginMediaItem.fromJson(Map<String, dynamic>.from(item)));
              }
            }
          } else {
            // Enhanced HTML Webpage Scraper fallback
            final parsedItems = _parseGenericHtmlCatalog(bodyText, plugin, category, page: page);
            items.addAll(parsedItems);
          }
        }
      } catch (e) {
        debugPrint("Catalog endpoint error: $e");
      }
    }

    return items;
  }

  /// Parses IPTV M3U Playlist lines into PluginMediaItem list
  List<PluginMediaItem> _parseM3u(String content, PluginModel plugin) {
    final List<PluginMediaItem> items = [];
    final lines = const LineSplitter().convert(content);
    String? currentTitle;
    String? currentLogo;
    String? currentGroup;

    final logoReg = RegExp(r'tvg-logo="([^"]+)"', caseSensitive: false);
    final groupReg = RegExp(r'group-title="([^"]+)"', caseSensitive: false);

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTINF:')) {
        final logoMatch = logoReg.firstMatch(line);
        currentLogo = logoMatch?.group(1);

        final groupMatch = groupReg.firstMatch(line);
        currentGroup = groupMatch?.group(1) ?? 'Live TV';

        final commaIdx = line.lastIndexOf(',');
        if (commaIdx != -1) {
          currentTitle = line.substring(commaIdx + 1).trim();
        } else {
          currentTitle = 'Live Channel ${items.length + 1}';
        }
      } else if (!line.startsWith('#') && (line.startsWith('http://') || line.startsWith('https://'))) {
        final title = (currentTitle != null && currentTitle.isNotEmpty)
            ? currentTitle
            : 'Channel ${items.length + 1}';

        items.add(PluginMediaItem(
          id: '${plugin.id}_ch_${items.length}',
          pluginId: plugin.id,
          title: title,
          originalUrl: line,
          streamUrl: line,
          thumbnailUrl: (currentLogo != null && currentLogo.isNotEmpty)
              ? currentLogo
              : plugin.iconUrl,
          category: (currentGroup != null && currentGroup.isNotEmpty)
              ? currentGroup
              : 'Live TV',
        ));

        currentTitle = null;
        currentLogo = null;
        currentGroup = null;

        // Cap at 150 channels per request for smooth performance
        if (items.length >= 150) break;
      }
    }
    return items;
  }

  /// Searches media within a website scraper plugin
  Future<List<PluginMediaItem>> searchContent(
    PluginModel plugin,
    String query, {
    int page = 1,
  }) async {
    final List<PluginMediaItem> items = [];
    final cleanQ = query.trim();
    if (cleanQ.isEmpty) return items;

    // 0. If disabled or blacklisted, return empty
    if (!plugin.isEnabled || _blacklistedPluginIds.contains(plugin.id)) {
      return items;
    }

    // 1. Live TV Search (filter channels in-memory)
    if (plugin.isIptv) {
      final all = await fetchCatalog(plugin);
      return all.where((it) =>
          it.title.toLowerCase().contains(cleanQ.toLowerCase()) ||
          it.category.toLowerCase().contains(cleanQ.toLowerCase())).toList();
    }

    // 1b. HDHub4u Search Engine
    if (plugin.isHdhub || plugin.id == 'in.stream.hdhub4u') {
      try {
        final movies = await HdMoviesService.instance.fetchCatalog(searchQuery: cleanQ, page: page);
        for (final m in movies) {
          items.add(PluginMediaItem(
            id: 'hd_${m.id}',
            pluginId: plugin.id,
            title: m.cleanTitle.isNotEmpty ? m.cleanTitle : m.title,
            originalUrl: m.postUrl,
            thumbnailUrl: m.posterUrl,
            description: "${m.category} • ${m.year} • ${m.rating} ★",
            category: m.category,
            extra: {'hdMediaItem': m.toJson()},
          ));
        }
      } catch (e) {
        debugPrint("HDHub4u plugin search error: $e");
      }
      return items;
    }

    // 1d. WowMovie Search Engine
    if (plugin.isWowMovie || plugin.id == 'in.stream.wowmovie') {
      try {
        final searchResults = await WowMovieService.instance.search(cleanQ, page: page);
        for (final m in searchResults) {
          final server = WowMovieService.defaultServer;
          final embedUrl = server.getEmbedUrl(m.id, isTv: m.isTv);
          items.add(PluginMediaItem(
            id: 'wowmovie_${m.id}',
            pluginId: plugin.id,
            title: m.title,
            originalUrl: embedUrl,
            streamUrl: embedUrl,
            thumbnailUrl: m.posterUrl.isNotEmpty ? m.posterUrl : m.backdropUrl,
            description: "${m.isTv ? 'TV Series' : 'Movie'} • ${m.displayRating} ★ • ${m.year}",
            category: m.isTv ? 'Indian Web Series' : 'Indian Movies',
            extra: {'wowMovieItem': m.toJson()},
          ));
        }
      } catch (e) {
        debugPrint("WowMovie plugin search error: $e");
      }
      return items;
    }

    // 1c. FrameXTV Search Engine
    if (plugin.isFrameXTV || plugin.id == 'in.stream.framextv') {
      try {
        final searchResults = await FrameXTVService.instance.search(query: cleanQ, page: page);
        for (final m in searchResults) {
          items.add(PluginMediaItem(
            id: 'framextv_${m.id}',
            pluginId: plugin.id,
            title: m.title,
            originalUrl: m.embedUrl,
            streamUrl: m.embedUrl,
            thumbnailUrl: m.posterUrl.isNotEmpty ? m.posterUrl : m.backdropUrl,
            description: "${m.isTv ? 'TV Series' : 'Movie'} • ${m.ratingFormatted} ★ • ${m.year}",
            category: m.isTv ? 'TV Series' : 'Movies',
            extra: {'frameXTVItem': m.toJson()},
          ));
        }
      } catch (e) {
        debugPrint("FrameXTV plugin search error: $e");
      }
      return items;
    }

    // 2. Internet Archive Search
    if (plugin.id == 'org.community.archiveorg') {
      try {
        final url = 'https://archive.org/advancedsearch.php?q=mediatype%3Amovies+AND+${Uri.encodeComponent(cleanQ)}&fl%5B%5D=identifier,title,description,downloads&sort%5B%5D=downloads+desc&rows=30&page=$page&output=json';
        final res = await _httpClient
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          final docs = data['response']?['docs'] as List? ?? [];
          for (final d in docs) {
            final id = d['identifier']?.toString() ?? '';
            final title = d['title']?.toString() ?? id;
            final desc = d['description']?.toString() ?? '';
            if (id.isNotEmpty) {
              items.add(PluginMediaItem(
                id: 'ia_$id',
                pluginId: plugin.id,
                title: title,
                originalUrl: 'https://archive.org/details/$id',
                streamUrl: 'https://archive.org/download/$id/$id.mp4',
                thumbnailUrl: 'https://archive.org/services/img/$id',
                description: desc,
                category: 'Movies & Cinema',
              ));
            }
          }
        }
      } catch (e) {
        debugPrint("Archive search error: $e");
      }
      return items;
    }

    // 2b. HotPic Search Engine
    if (plugin.id == 'com.community.hotpic') {
      try {
        final albums = await HotPicService.instance.searchAlbums(cleanQ, page: page);
        for (final a in albums) {
          items.add(PluginMediaItem(
            id: 'hp_${a.id}',
            pluginId: plugin.id,
            title: a.title,
            originalUrl: a.url,
            streamUrl: a.url,
            thumbnailUrl: a.coverUrl,
            description: "${a.photosCount} Photos • ${a.videosCount} Videos",
            category: a.hasVideo ? 'Videos' : 'Photos',
          ));
        }
      } catch (e) {
        debugPrint("HotPic plugin search error: $e");
      }
      return items;
    }

    // 2c. VegaMovies Search Engine
    if (plugin.isVegaMovies || plugin.id == 'in.stream.vegamovies') {
      try {
        final movies = await VegaMoviesService.instance.searchMovies(cleanQ, page: page);
        for (final m in movies) {
          items.add(PluginMediaItem(
            id: m.id,
            pluginId: plugin.id,
            title: m.title,
            originalUrl: m.url,
            streamUrl: m.url,
            thumbnailUrl: m.posterUrl,
            description: "${m.category} • ${m.date}",
            category: m.category,
          ));
        }
      } catch (e) {
        debugPrint("VegaMovies plugin search error: $e");
      }
      return items;
    }

    // 2c-2. GaiaFlix Search Engine
    if (plugin.isGaiaFlix || plugin.id == 'in.stream.gaiaflix') {
      try {
        final searchResults = await GaiaFlixService.instance.searchCatalog(cleanQ, page: page);
        for (final m in searchResults) {
          items.add(PluginMediaItem(
            id: 'gaia_${m.id}',
            pluginId: plugin.id,
            title: m.displayTitle,
            originalUrl: 'https://gaiaflix.live/#/${m.mediaType}/${m.id}',
            streamUrl: GaiaFlixService.instance.getStreamUrl(mediaType: m.mediaType, id: m.id),
            thumbnailUrl: m.posterUrl,
            description: "${m.mediaType.toUpperCase()} • Rating: ${m.ratingFormatted} • ${m.year}",
            category: m.mediaType == 'tv' ? 'Series' : 'Movies',
          ));
        }
      } catch (e) {
        debugPrint("GaiaFlix plugin search error: $e");
      }
      return items;
    }

    // 2d. KamaBaba Search Engine
    if (plugin.isKamaBaba || plugin.id == 'com.community.kamababa') {
      try {
        final videos = await KamaBabaService.instance.searchVideos(cleanQ, page: page);
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'kb_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} views",
            category: v.categories.isNotEmpty ? v.categories.first : 'Desi MMS',
          ));
        }
      } catch (e) {
        debugPrint("KamaBaba plugin search error: $e");
      }
      return items;
    }

    // 2d-1b. Desi49 Search Engine
    if (plugin.isDesi49 || plugin.id == 'com.community.desi49') {
      try {
        final videos = await Desi49Service.instance.searchVideos(cleanQ, page: page);
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'desi49_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} views",
            category: v.categories.isNotEmpty ? v.categories.first : 'Desi49',
            extra: {'desi49Item': v.toJson()},
          ));
        }
      } catch (e) {
        debugPrint("Desi49 plugin search error: $e");
      }
      return items;
    }

    // 2d-1b. Mydesi Search Engine
    if (plugin.isMydesi || plugin.id == 'com.community.mydesi') {
      try {
        final videos = await MydesiService.instance.searchVideos(cleanQ, page: page);
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'mydesi_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} views",
            category: v.categories.isNotEmpty ? v.categories.first : 'Mydesi',
            extra: {'mydesiItem': v.toJson()},
          ));
        }
      } catch (e) {
        debugPrint("Mydesi plugin search error: $e");
      }
      return items;
    }

    // 2d-2. Pornhub Search Engine
    if (plugin.isPornhub || plugin.id == 'com.community.pornhub') {
      try {
        final videos = await PornhubService.instance.searchVideos(cleanQ, page: page);
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'ph_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} • ${v.uploader}",
            category: 'Pornhub',
          ));
        }
      } catch (e) {
        debugPrint("Pornhub plugin search error: $e");
      }
      return items;
    }

    // 2d-3. xHamster Search Engine
    if (plugin.isXHamster || plugin.id == 'com.community.xhamster') {
      try {
        final videos = await XHamsterService.instance.searchVideos(cleanQ, page: page);
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'xh_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views} • ${v.uploader}",
            category: 'xHamster',
          ));
        }
      } catch (e) {
        debugPrint("xHamster plugin search error: $e");
      }
      return items;
    }

    // 2d-4. PimpBunny Search Engine
    if (plugin.isPimpbunny || plugin.id == 'com.community.pimpbunny') {
      try {
        final videos = await PimpbunnyService.instance.searchVideos(cleanQ, page: page);
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'pb_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.directStreamUrl.isNotEmpty ? v.directStreamUrl : v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.duration} • ${v.views}${v.uploader.isNotEmpty ? ' • ${v.uploader}' : ''}",
            category: v.categories.isNotEmpty ? v.categories.first : '18+ Adult',
          ));
        }
      } catch (e) {
        debugPrint("PimpBunny plugin search error: $e");
      }
      return items;
    }

    // 2d-5. TikPorn Search Engine
    if (plugin.isTikPorn || plugin.id == 'com.community.tikporn') {
      try {
        final videos = await TikPornService.instance.searchVideos(cleanQ, page: page);
        for (final v in videos) {
          items.add(PluginMediaItem(
            id: 'tp_${v.id}',
            pluginId: plugin.id,
            title: v.title,
            originalUrl: v.url,
            streamUrl: v.extractedMp4Url ?? v.url,
            thumbnailUrl: v.posterUrl,
            description: "${v.caption} • ${v.duration} • @${v.username}",
            category: 'TikPorn',
            duration: v.duration,
          ));
        }
      } catch (e) {
        debugPrint("TikPorn plugin search error: $e");
      }
      return items;
    }

    // 2e. PW Study Search Engine
    if (plugin.isPWStudy || plugin.id == 'in.stream.pwstudy') {
      try {
        final batches = await StudyCourseService.instance.fetchBatches(
          query: cleanQ,
        );
        for (final b in batches) {
          items.add(PluginMediaItem(
            id: 'pw_${b.id}',
            pluginId: plugin.id,
            title: b.title,
            originalUrl: b.id,
            thumbnailUrl: b.thumbnail,
            description: b.description.isNotEmpty ? b.description : 'PW Live Batch • ${b.category}',
            category: b.category.isNotEmpty ? b.category : 'PW Study',
            extra: {
              'batch': b.toJson(),
            },
          ));
        }
      } catch (e) {
        debugPrint("PW Study plugin search error: $e");
      }
      return items;
    }

    // 3. Generic Search Endpoint
    final cfg = plugin.config;
    final searchEndpoint = cfg['searchEndpoint']?.toString();
    if (searchEndpoint != null && searchEndpoint.isNotEmpty) {
      try {
        final finalUrl = searchEndpoint
            .replaceAll('{query}', Uri.encodeComponent(cleanQ))
            .replaceAll('{page}', page.toString());
        final Map<String, String> headers = {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        };
        if (cfg['headers'] is Map) {
          headers.addAll(Map<String, String>.from(cfg['headers']));
        }

        final res = await _httpClient
            .get(Uri.parse(finalUrl), headers: headers)
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final bodyText = res.body.trim();
          if (bodyText.startsWith('{') || bodyText.startsWith('[')) {
            final data = jsonDecode(bodyText);
            final list = (data is List) ? data : (data['items'] ?? data['data'] ?? data['results'] as List? ?? []);
            for (final item in list) {
              if (item is Map) {
                items.add(PluginMediaItem.fromJson(Map<String, dynamic>.from(item)));
              }
            }
          } else {
            // Enhanced HTML search parsing fallback
            final parsedItems = _parseGenericHtmlCatalog(bodyText, plugin, 'Search Result', page: page, isSearch: true);
            items.addAll(parsedItems);
          }
        }
      } catch (e) {
        debugPrint("Search endpoint error: $e");
      }
    }

    return items;
  }

  /// Cleans HTML entity strings (e.g. &amp;, &#039;, &quot;) into plain text
  String _cleanHtmlEntities(String text) {
    return text
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .trim();
  }

  /// High-compatibility HTML scraper that parses cards, articles, and media anchors from any website
  List<PluginMediaItem> _parseGenericHtmlCatalog(
    String bodyText,
    PluginModel plugin,
    String category, {
    int page = 1,
    bool isSearch = false,
  }) {
    final List<PluginMediaItem> items = [];
    final cfg = plugin.config;
    final base = cfg['baseUrl']?.toString() ?? '';
    final Set<String> seenLinks = {};

    String resolveUrl(String? u) {
      if (u == null || u.isEmpty) return '';
      final trimmed = u.trim();
      if (trimmed.startsWith('//')) return 'https:$trimmed';
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) return trimmed;
      if (trimmed.startsWith('/')) return '$base$trimmed';
      return base.isNotEmpty ? '$base/$trimmed' : trimmed;
    }

    // Pattern 1: Classic card (a > img > heading/paragraph)
    final cardRegex = RegExp(
      r'<a\s+[^>]*href=["\x27]([^"\x27]+)["\x27][^>]*>[\s\S]*?<img\s+[^>]*(?:src|data-src|data-original|data-lazy-src)=["\x27]([^"\x27]+)["\x27][^>]*>[\s\S]*?<(?:h1|h2|h3|h4|span|p|div)[^>]*>(.*?)<\/(?:h1|h2|h3|h4|span|p|div)>',
      caseSensitive: false,
    );
    for (final m in cardRegex.allMatches(bodyText).take(40)) {
      final link = resolveUrl(m.group(1));
      final img = resolveUrl(m.group(2));
      final rawTitle = m.group(3)?.replaceAll(RegExp(r'<[^>]*>'), '').trim() ?? '';
      if (link.isNotEmpty && rawTitle.isNotEmpty && !seenLinks.contains(link)) {
        seenLinks.add(link);
        items.add(PluginMediaItem(
          id: '${plugin.id}_${isSearch ? 's_' : ''}${items.length}_${link.hashCode.abs()}',
          pluginId: plugin.id,
          title: _cleanHtmlEntities(rawTitle),
          originalUrl: link,
          thumbnailUrl: img.isNotEmpty ? img : plugin.iconUrl,
          category: category,
        ));
      }
    }

    // Pattern 2: Article or Card container block
    if (items.length < 5) {
      final articleRegex = RegExp(
        r'<(?:article|div)\s+[^>]*class=["\x27][^"\x27]*(?:post|card|item|movie|film|entry|video|result)[^"\x27]*["\x27][\s\S]*?<\/(?:article|div)>',
        caseSensitive: false,
      );
      for (final match in articleRegex.allMatches(bodyText).take(40)) {
        final block = match.group(0) ?? '';
        final hrefM = RegExp(r'href=["\x27]([^"\x27]+)["\x27]', caseSensitive: false).firstMatch(block);
        final srcM = RegExp(r'(?:src|data-src|data-original|data-lazy-src)=["\x27]([^"\x27]+)["\x27]', caseSensitive: false).firstMatch(block);
        final titleM = RegExp(r'<(?:h1|h2|h3|h4|a)[^>]*>(.*?)<\/(?:h1|h2|h3|h4|a)>', caseSensitive: false).firstMatch(block) ??
            RegExp(r'title=["\x27]([^"\x27]+)["\x27]', caseSensitive: false).firstMatch(block);

        final link = resolveUrl(hrefM?.group(1));
        final img = resolveUrl(srcM?.group(1));
        final title = (titleM?.group(1) ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim();

        if (link.isNotEmpty && title.isNotEmpty && !seenLinks.contains(link) && !link.endsWith('.css') && !link.endsWith('.js')) {
          seenLinks.add(link);
          items.add(PluginMediaItem(
            id: '${plugin.id}_${isSearch ? 's_' : ''}${items.length}_${link.hashCode.abs()}',
            pluginId: plugin.id,
            title: _cleanHtmlEntities(title),
            originalUrl: link,
            thumbnailUrl: img.isNotEmpty ? img : plugin.iconUrl,
            category: category,
          ));
        }
      }
    }

    // Pattern 3: Links with titles
    if (items.isEmpty) {
      final anchorRegex = RegExp(
        r'<a\s+[^>]*href=["\x27](https?:\/\/[^"\x27]+|\/[^"\x27]+)["\x27][^>]*title=["\x27]([^"\x27]{3,})["\x27][^>]*>',
        caseSensitive: false,
      );
      for (final match in anchorRegex.allMatches(bodyText).take(30)) {
        final link = resolveUrl(match.group(1));
        final title = match.group(2)?.trim() ?? '';
        if (link.isNotEmpty && title.isNotEmpty && !seenLinks.contains(link) && !link.endsWith('.css') && !link.endsWith('.js')) {
          seenLinks.add(link);
          items.add(PluginMediaItem(
            id: '${plugin.id}_${isSearch ? 's_' : ''}${items.length}_${link.hashCode.abs()}',
            pluginId: plugin.id,
            title: _cleanHtmlEntities(title),
            originalUrl: link,
            thumbnailUrl: plugin.iconUrl,
            category: category,
          ));
        }
      }
    }

    return items;
  }

  // ── Database & Watch History Seamless Integration ─────────────────────────

  /// Plays a media item with automatic Watch History tracking and resumes
  Future<void> playMediaItem(
    BuildContext context,
    PluginMediaItem item, {
    PluginModel? plugin,
  }) async {
    final authUser = context.read<AuthProvider>().userModel;
    String? streamUrl = item.streamUrl;

    // Direct HDHub4u media handling -> Show episode quality selector sheet
    if (item.pluginId.contains('hdhub') || item.extra.containsKey('hdMediaItem')) {
      final hdJson = item.extra['hdMediaItem'];
      final hdItem = hdJson is Map<String, dynamic>
          ? HdMediaItem.fromJson(hdJson)
          : HdMediaItem(
              id: item.id.replaceFirst('hd_', ''),
              title: item.title,
              posterUrl: item.thumbnailUrl,
              postUrl: item.originalUrl,
              category: item.category,
            );
      if (context.mounted) {
        await HdEpisodeQualitySheet.show(context, hdItem);
      }
      return;
    }

    // Resolve stream if not yet loaded
    if (streamUrl == null || streamUrl.isEmpty) {
      if (plugin != null) {
        final extracted = await _executePluginExtraction(plugin, item.originalUrl);
        if (extracted != null && extracted.success) {
          streamUrl = extracted.extractedMp4Url;
        }
      }
    }

    if (streamUrl == null || streamUrl.isEmpty) {
      streamUrl = item.originalUrl;
    }

    // 1. Prepare LinkModel for video player
    final link = LinkModel(
      id: item.id.isNotEmpty ? item.id : 'plugin_play_${DateTime.now().millisecondsSinceEpoch}',
      userId: authUser.uid,
      userName: authUser.displayName,
      userAvatar: authUser.photoUrl,
      title: item.title,
      description: item.description,
      originalUrl: item.originalUrl.isNotEmpty ? item.originalUrl : streamUrl,
      extractedMp4Url: streamUrl,
      thumbnailUrl: item.thumbnailUrl,
      category: item.category,
      duration: item.duration.isNotEmpty ? item.duration : null,
      createdAt: DateTime.now(),
    );

    // 2. Record in local Watch History immediately
    await WatchHistoryService.record(
      link.id,
      link: link,
    );

    if (context.mounted) {
      Navigator.push(
        context,
        VideoPlayerScreen.route(link: link, isTempPlayback: true),
      );
    }
  }

  /// Saves a media item directly into user's Cloudflare D1 database and library
  Future<bool> saveMediaItemToDatabase(
    BuildContext context,
    PluginMediaItem item, {
    PluginModel? plugin,
  }) async {
    try {
      final auth = context.read<AuthProvider>();
      final linkProvider = context.read<LinkProvider>();

      final linkModel = item.toLinkModel(auth.userModel.uid);
      final success = await linkProvider.addLink(linkModel);

      if (success && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Saved to your Library: ${item.title}"),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return success;
    } catch (e) {
      debugPrint("Error saving plugin item to database: $e");
      return false;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ADMIN CONTROL & CLOUDFLARE D1 SYNCHRONIZATION
  // ═══════════════════════════════════════════════════════════════════════════

  /// Synchronizes admin verification, featured tags, and blacklists from Cloudflare D1
  Future<void> syncWithCloudflareAdmin() async {
    try {
      final settings = await CloudflareDbService.instance.getAppSettings();

      // 1. Sync Verified Plugins
      if (settings.containsKey('admin_verified_plugins')) {
        final raw = settings['admin_verified_plugins'] ?? '[]';
        try {
          final List<dynamic> list = jsonDecode(raw);
          _verifiedPluginIds.clear();
          _verifiedPluginIds.addAll(list.map((e) => e.toString()));
          final prefs = await SharedPreferences.getInstance();
          await prefs.setStringList(_adminVerifiedKey, _verifiedPluginIds.toList());
        } catch (_) {}
      }

      // 2. Sync Featured Plugins
      if (settings.containsKey('admin_featured_plugins')) {
        final raw = settings['admin_featured_plugins'] ?? '[]';
        try {
          final List<dynamic> list = jsonDecode(raw);
          _featuredPluginIds.clear();
          _featuredPluginIds.addAll(list.map((e) => e.toString()));
          final prefs = await SharedPreferences.getInstance();
          await prefs.setStringList(_adminFeaturedKey, _featuredPluginIds.toList());
        } catch (_) {}
      }

      // 3. Sync Blacklisted Plugins
      if (settings.containsKey('admin_blacklisted_plugins')) {
        final raw = settings['admin_blacklisted_plugins'] ?? '[]';
        try {
          final List<dynamic> list = jsonDecode(raw);
          _blacklistedPluginIds.clear();
          _blacklistedPluginIds.addAll(list.map((e) => e.toString()));
          final prefs = await SharedPreferences.getInstance();
          await prefs.setStringList(_adminBlacklistedKey, _blacklistedPluginIds.toList());
        } catch (_) {}
      }

      // 4. Sync Global Admin Master Repo URL
      if (settings.containsKey('global_plugins_repo_url')) {
        final masterUrl = settings['global_plugins_repo_url']?.trim() ?? '';
        if (masterUrl.isNotEmpty && !_repositoryUrls.contains(masterUrl)) {
          _repositoryUrls.insert(0, masterUrl);
          await _saveRepositories();
        }
      }

      // 5. Sync Admin Custom Plugins
      if (settings.containsKey('admin_custom_plugins')) {
        final raw = settings['admin_custom_plugins'] ?? '[]';
        try {
          final List<dynamic> list = jsonDecode(raw);
          _adminCustomPlugins.clear();
          for (final item in list) {
            if (item is Map) {
              _adminCustomPlugins.add(PluginModel.fromJson(Map<String, dynamic>.from(item)));
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint("syncWithCloudflareAdmin note: $e");
    }
  }

  /// Admin toggle to certify/verify a plugin
  Future<void> setPluginVerified(String pluginId, bool isVerified) async {
    if (isVerified) {
      _verifiedPluginIds.add(pluginId);
    } else {
      _verifiedPluginIds.remove(pluginId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_adminVerifiedKey, _verifiedPluginIds.toList());
    await CloudflareDbService.instance.saveAppSetting(
      'admin_verified_plugins',
      jsonEncode(_verifiedPluginIds.toList()),
    );
  }

  /// Admin toggle to feature a plugin at top of Discover tab
  Future<void> setPluginFeatured(String pluginId, bool isFeatured) async {
    if (isFeatured) {
      _featuredPluginIds.add(pluginId);
    } else {
      _featuredPluginIds.remove(pluginId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_adminFeaturedKey, _featuredPluginIds.toList());
    await CloudflareDbService.instance.saveAppSetting(
      'admin_featured_plugins',
      jsonEncode(_featuredPluginIds.toList()),
    );
  }

  /// Admin kill-switch to blacklist a broken/malicious plugin
  Future<void> setPluginBlacklisted(String pluginId, bool isBlacklisted) async {
    if (isBlacklisted) {
      _blacklistedPluginIds.add(pluginId);
    } else {
      _blacklistedPluginIds.remove(pluginId);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_adminBlacklistedKey, _blacklistedPluginIds.toList());
    await CloudflareDbService.instance.saveAppSetting(
      'admin_blacklisted_plugins',
      jsonEncode(_blacklistedPluginIds.toList()),
    );
  }

  /// Admin saves/deploys a custom plugin to Cloudflare D1
  Future<void> saveAdminCustomPlugin(PluginModel plugin) async {
    final index = _adminCustomPlugins.indexWhere((p) => p.id == plugin.id);
    if (index != -1) {
      _adminCustomPlugins[index] = plugin;
    } else {
      _adminCustomPlugins.add(plugin);
    }

    // Also install locally
    await installPlugin(plugin);

    await CloudflareDbService.instance.saveAppSetting(
      'admin_custom_plugins',
      jsonEncode(_adminCustomPlugins.map((p) => p.toJson()).toList()),
    );
  }

  /// Admin deletes a custom plugin from Cloudflare D1
  Future<void> deleteAdminCustomPlugin(String pluginId) async {
    _adminCustomPlugins.removeWhere((p) => p.id == pluginId);
    await uninstallPlugin(pluginId);
    await CloudflareDbService.instance.saveAppSetting(
      'admin_custom_plugins',
      jsonEncode(_adminCustomPlugins.map((p) => p.toJson()).toList()),
    );
  }

  /// Admin real-time Dry-Run Scraper Playground: tests extraction or search
  Future<Map<String, dynamic>> dryRunTestPlugin(
    PluginModel plugin,
    String input,
  ) async {
    final stopwatch = Stopwatch()..start();
    try {
      if (plugin.isExtractor) {
        final res = await _executePluginExtraction(plugin, input);
        stopwatch.stop();
        if (res != null && res.success) {
          return {
            'success': true,
            'timeMs': stopwatch.elapsedMilliseconds,
            'title': res.title ?? '',
            'streamUrl': res.extractedMp4Url ?? '',
            'thumbnailUrl': res.thumbnailUrl ?? '',
            'headers': res.headers ?? {},
            'message': res.message.isNotEmpty ? res.message : 'Extraction successful',
          };
        } else {
          return {
            'success': false,
            'timeMs': stopwatch.elapsedMilliseconds,
            'error': (res != null && res.message.isNotEmpty) ? res.message : 'Failed to extract stream from URL',
          };
        }
      } else {
        // Scraper test: search if query or catalog if empty/URL
        List<PluginMediaItem> items;
        if (input.trim().isNotEmpty && !input.startsWith('http')) {
          items = await searchContent(plugin, input);
        } else {
          items = await fetchCatalog(plugin, page: 1);
        }
        stopwatch.stop();
        return {
          'success': items.isNotEmpty,
          'timeMs': stopwatch.elapsedMilliseconds,
          'itemCount': items.length,
          'sampleItem': items.isNotEmpty ? items.first.toJson() : null,
          'message': items.isNotEmpty
              ? 'Found ${items.length} items successfully.'
              : 'Zero items returned by scraper.',
        };
      }
    } catch (e) {
      stopwatch.stop();
      return {
        'success': false,
        'timeMs': stopwatch.elapsedMilliseconds,
        'error': e.toString(),
      };
    }
  }
}

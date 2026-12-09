import '../models/album_model.dart';
import '../models/link_model.dart';
import '../services/playback_settings_service.dart';

class ContentFilterUtil {
  static final List<String> _adultKeywords = [
    '18+', '18 +', '18plus', '18-plus', 'adult', 'nsfw', 'pornhub', 'xvideos', 'xnxx',
    'xhamster', 'redtube', 'stripchat', 'chaturbate', 'onlyfans', 'fansly',
    'nude', 'naked', 'sex', 'fuck', 'pussy', 'dick', 'cock', 'boobs', 'tits',
    'hentai', 'erotic', 'erotica', 'leaked', 'mms', 'uncensored', 'xxx', 'bhabhi', 'deshi',
    'desu', 'viral', 'cam', 'webcam', 'playboy', 'brazzers', 'bangbros',
    'naughty', 'dirty', 'sexy', 'hot girl', 'boob', 'nipple', 'anal', 'blowjob',
    'hardcore', 'softcore', 'sex tape', 'twerk', 'strip', 'stripper', 'hot reel',
    'romance 18+', '18 plus', 'explicit', 'adults only', 'for adults', 'sensual', 'hot video',
    'private video', 'leak', 'full nude', 'nudes', 'creampie', 'milf', 'lesbian',
    'bhabhi video', 'hot bhabhi', 'sexy video', 'hot mms', 'sex clip', 'nude photo',
    'hot photo', '18+ video', '18+ reel', 'adult video', 'adult content', 'adult scene',
    'chudai', 'suhagraat', 'desi sex', 'sexy bhabhi', 'desi porn', 'leaked mms',
    'ullu original', 'kooku app', 'primeplay', 'hot scene', 'bed scene', 'bold scene',
    'lip lock', 'smooch', 'kissing scene', 'intimate scene', 'exposed', '18+ web series'
  ];

  static final List<String> _adultDomains = [
    'pornhub', 'xvideos', 'xnxx', 'xhamster', 'spankbang', 'redtube', 'youporn', 'tube8', 'xtube',
    'eporner', 'beeg', 'tnaflix', 'drtuber', 'txxx', 'hclips', 'faphouse', 'onlyfans', 'fansly',
    'stripchat', 'chaturbate', 'camsoda', 'bongacams', 'livejasmin', 'myfreecams', 'flirt4free', 'cam4',
    'brazzers', 'bangbros', 'naughtyamerica', 'realitykings', 'mofos', 'evilangel', 'wicked', 'digitalplayground',
    'twistys', 'babes', 'fakehub', 'teamskeet', 'nubiles', 'kink.com', 'lustcinema', 'ullu', 'kooku',
    'primeplay', 'besharams', 'hotshots', 'rabbitmovies', 'huntersapp', 'cliffmovies', 'hotmanga',
    'nhentai', 'hentaihaven', 'hanime', 'rule34', 'hqporner', 'xvideos2', 'xhamster2', 'vidos', 'sexvid',
    'erome', 'cyberdrop', 'coomer', 'kemono', 'fapello', 'heavy-r', 'motherless', 'javhd', 'javlibrary',
    'javsub', 'missav', 'jable', 'supjav', 'javmost', 'daftsex', 'youjizz', 'slutload', 'empflix',
    '4tube', 'pornone', 'pussyspace', 'xfantasy', 'xmovies', 'desiuncut', 'desitales', 'fapnado',
    'kamareels', 'youx', 'kamababa', 'indiansexstories', 'bhabhixxx', 'desisex', 'hotsex', 'xhamsterlive',
    'streamporn', 'porn555', 'tubegalore', 'pornhat', 'gotporn', 'upornia', 'pimpbunny',
    'mydesi', 'tikporn', 'hotpic', 'kiwi', 'desi49', 'pvtcdn', 'pb-stream', 'xhwide', 'xhcdn', 'phncdn'
  ];

  /// Checks if a text string contains any adult indicator
  static bool _containsAdultKeyword(String text) {
    if (text.trim().isEmpty) return false;
    final lower = text.toLowerCase();
    for (final kw in _adultKeywords) {
      if (lower.contains(kw)) return true;
    }
    for (final domain in _adultDomains) {
      if (lower.contains(domain)) return true;
    }
    return false;
  }

  /// Checks if a single link is categorized as 18+ / Adult content
  static bool is18PlusLink(LinkModel link) {
    final lowerId = link.id.toLowerCase();
    final lowerUserId = link.userId.toLowerCase();
    if (lowerId.startsWith('kb_') ||
        lowerId.startsWith('mydesi_') ||
        lowerId.startsWith('pimpbunny_') ||
        lowerId.startsWith('tikporn_') ||
        lowerId.startsWith('hotpic_') ||
        lowerId.startsWith('desi49_') ||
        lowerId.startsWith('ph_') ||
        lowerId.startsWith('xh_') ||
        lowerId.startsWith('ep_') ||
        lowerUserId.contains('kamababa') ||
        lowerUserId.contains('hotpic') ||
        lowerUserId.contains('desi49') ||
        lowerUserId.contains('mydesi') ||
        lowerUserId.contains('pimpbunny') ||
        lowerUserId.contains('tikporn') ||
        lowerUserId.contains('pornhub') ||
        lowerUserId.contains('xhamster')) {
      return true;
    }

    final cat = link.category.trim();
    if (cat == '18+ / Adult' || cat == '18+' || cat.toLowerCase().contains('adult') || cat.toLowerCase().contains('nsfw')) {
      return true;
    }

    if (_containsAdultKeyword(link.title) ||
        _containsAdultKeyword(link.description) ||
        _containsAdultKeyword(link.originalUrl) ||
        _containsAdultKeyword(link.extractedMp4Url ?? '') ||
        _containsAdultKeyword(link.thumbnailUrl) ||
        _containsAdultKeyword(link.albumName ?? '')) {
      return true;
    }

    return false;
  }

  /// Checks if an album has ANY 18+ content (by title/description/demo/cover/category OR by containing even 1 18+ link)
  static bool albumHas18PlusContent(AlbumModel album, List<LinkModel> allLinks, {List<AlbumModel>? allAlbums}) {
    if (_containsAdultKeyword(album.title) ||
        _containsAdultKeyword(album.description) ||
        _containsAdultKeyword(album.demoLinkTitle) ||
        _containsAdultKeyword(album.demoLinkUrl) ||
        _containsAdultKeyword(album.coverUrl)) {
      return true;
    }

    // Check if any link in raw un-filtered allLinks belonging to this album is 18+
    for (final link in allLinks) {
      final isLinkInAlbum = link.albumId == album.id ||
          album.linkIds.contains(link.id) ||
          album.demoLinkIds.contains(link.id) ||
          link.id == album.demoLinkId ||
          (album.title.isNotEmpty &&
              link.albumName != null &&
              link.albumName!.trim().toLowerCase() == album.title.trim().toLowerCase());

      if (isLinkInAlbum && is18PlusLink(link)) {
        return true;
      }
    }

    // Check nested sub-albums recursively if available
    if (allAlbums != null) {
      for (final subId in album.subAlbumIds) {
        final subAlbum = allAlbums.firstWhere(
          (a) => a.id == subId,
          orElse: () => album,
        );
        if (subAlbum.id != album.id && albumHas18PlusContent(subAlbum, allLinks, allAlbums: allAlbums)) {
          return true;
        }
      }
    }

    return false;
  }

  /// Checks if a link should be visible based on 18+ settings
  /// Option 1: Hide from Public Feed (filterPublicFeed18Plus) - Only affects non-owner public feed views
  /// Option 2: Hide from Everywhere (hideAllApp18Plus) - Hides everywhere for all users
  static bool isLinkVisible(LinkModel link, {bool isPublicContext = false, String currentUserId = ''}) {
    final is18Plus = is18PlusLink(link);
    if (!is18Plus) return true;

    // Option 2: Hide Everywhere in App -> MUST HIDE 18+ links everywhere
    if (PlaybackSettingsService.hideAllApp18Plus) {
      return false;
    }

    // Owner Bypass: User can ALWAYS view their OWN uploaded/added 18+ links in their library & feed!
    if (currentUserId.isNotEmpty && (link.userId == currentUserId)) {
      return true;
    }

    // Option 1: Hide from Public Feed -> Hides 18+ links in Public Feed for other users
    if (isPublicContext && PlaybackSettingsService.filterPublicFeed18Plus) {
      return false;
    }

    return true;
  }

  /// Checks if an album should be visible based on 18+ settings
  /// Option 1: Hide from Public Feed (filterPublicFeed18Plus) - Only affects non-owner public feed views
  /// Option 2: Hide from Everywhere (hideAllApp18Plus) - Hides everywhere for all users
  static bool isAlbumVisible(
    AlbumModel album,
    List<LinkModel> allLinks, {
    bool isPublicContext = false,
    String currentUserId = '',
    List<AlbumModel>? allAlbums,
  }) {
    final has18Plus = albumHas18PlusContent(album, allLinks, allAlbums: allAlbums);
    if (!has18Plus) return true;

    // Option 2: Hide Everywhere in App -> MUST HIDE 18+ albums everywhere
    if (PlaybackSettingsService.hideAllApp18Plus) {
      return false;
    }

    // Owner Bypass: User can ALWAYS view their OWN created/uploaded 18+ albums!
    if (currentUserId.isNotEmpty && (album.userId == currentUserId)) {
      return true;
    }

    // Option 1: Hide from Public Feed -> Hides 18+ albums in Public Feed for other users
    if (isPublicContext && PlaybackSettingsService.filterPublicFeed18Plus) {
      return false;
    }

    return true;
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/models/plugin_model.dart';
import 'package:link_saver/providers/plugin_provider.dart';
import 'package:link_saver/services/plugin_playback_helper.dart';
import 'package:link_saver/services/plugin_service.dart';

class _FakePluginService extends PluginService {
  _FakePluginService() : super.forTesting();

  bool shouldThrowInit = false;
  bool shouldThrowRefresh = false;
  bool shouldThrowAddRepo = false;
  bool shouldThrowInstall = false;
  bool shouldThrowToggle = false;
  bool shouldThrowImportJson = false;
  bool shouldThrowImportUrl = false;
  bool shouldThrowSaveAdmin = false;
  bool shouldThrowDeleteAdmin = false;
  bool shouldThrowSetVerified = false;
  bool shouldThrowSetFeatured = false;
  bool shouldThrowSetBlacklisted = false;

  @override
  Future<void> init() async {
    if (shouldThrowInit) throw StateError('init failed');
  }

  @override
  Future<List<PluginRepositoryModel>> refreshRepositories() async {
    if (shouldThrowRefresh) throw StateError('refresh failed');
    return const [];
  }

  @override
  Future<bool> addRepository(String url) async {
    if (shouldThrowAddRepo) throw StateError('addRepository failed');
    return true;
  }

  @override
  Future<bool> installPlugin(PluginModel plugin) async {
    if (shouldThrowInstall) throw StateError('installPlugin failed');
    return true;
  }

  @override
  Future<void> togglePlugin(String pluginId, bool enabled) async {
    if (shouldThrowToggle) throw StateError('togglePlugin failed');
  }

  @override
  Future<bool> importPluginFromJson(String jsonString) async {
    if (shouldThrowImportJson) throw StateError('importJson failed');
    return true;
  }

  @override
  Future<bool> importPluginFromUrl(String url) async {
    if (shouldThrowImportUrl) throw StateError('importUrl failed');
    return true;
  }

  @override
  Future<void> saveAdminCustomPlugin(PluginModel plugin) async {
    if (shouldThrowSaveAdmin) throw StateError('saveAdminCustomPlugin failed');
  }

  @override
  Future<void> deleteAdminCustomPlugin(String pluginId) async {
    if (shouldThrowDeleteAdmin) {
      throw StateError('deleteAdminCustomPlugin failed');
    }
  }

  @override
  Future<void> setPluginVerified(String pluginId, bool isVerified) async {
    if (shouldThrowSetVerified) throw StateError('setPluginVerified failed');
  }

  @override
  Future<void> setPluginFeatured(String pluginId, bool isFeatured) async {
    if (shouldThrowSetFeatured) throw StateError('setPluginFeatured failed');
  }

  @override
  Future<void> setPluginBlacklisted(
    String pluginId,
    bool isBlacklisted,
  ) async {
    if (shouldThrowSetBlacklisted) {
      throw StateError('setPluginBlacklisted failed');
    }
  }
}

void main() {
  group('PluginModel 18+ classification', () {
    test('flags all adult plugins including isTikPorn as is18Plus', () {
      final adultIds = [
        'com.community.hotpic',
        'com.community.kamababa',
        'com.community.desi49',
        'com.community.mydesi',
        'com.community.pornhub',
        'com.community.xhamster',
        'com.community.pimpbunny',
        'com.community.tikporn',
      ];

      for (final id in adultIds) {
        final plugin = PluginModel(
          id: id,
          name: 'Test Plugin',
          version: '1.0.0',
          type: PluginType.websiteScraper,
        );
        expect(plugin.is18Plus, isTrue, reason: '$id should be 18+');
        expect(plugin.categoryGroup, '18+ Adult');
      }
    });

    test('flags TikPorn official plugin even without config flags', () {
      const tikpornMinimal = PluginModel(
        id: 'com.community.tikporn',
        name: 'TikReels',
        version: '1.0.0',
        type: PluginType.websiteScraper,
      );
      expect(tikpornMinimal.isTikPorn, isTrue);
      expect(tikpornMinimal.is18Plus, isTrue);
      expect(tikpornMinimal.categoryGroup, '18+ Adult');
    });

    test('does not flag non-adult plugins as is18Plus', () {
      expect(PluginService.hdhub4uOfficialPlugin.is18Plus, isFalse);
      expect(PluginService.framextvOfficialPlugin.is18Plus, isFalse);
      expect(PluginService.archiveorgOfficialPlugin.is18Plus, isFalse);
      expect(PluginService.dailymotionOfficialPlugin.is18Plus, isFalse);
    });
  });

  group('PluginProvider loading state and error handling', () {
    test('defers initial init notification past constructor', () async {
      final fakeService = _FakePluginService();
      final provider = PluginProvider(service: fakeService);

      // Should not set synchronous loading state in constructor before microtask runs
      expect(provider.isLoading, isFalse);

      var notifications = 0;
      provider.addListener(() => notifications++);

      // Flush microtask & async init
      await Future<void>.delayed(Duration.zero);
      expect(notifications, greaterThanOrEqualTo(1));
      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, isNull);
    });

    test('resets isLoading and records errorMessage on failures, clears on retry', () async {
      final fakeService = _FakePluginService();
      final provider = PluginProvider(service: fakeService, autoInit: false);

      // 1. addRepository throws -> isLoading false, errorMessage set, returns false
      fakeService.shouldThrowAddRepo = true;
      final addFail = await provider.addRepository('https://example.com/repo.json');
      expect(addFail, isFalse);
      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, contains('addRepository failed'));

      // 2. Subsequent addRepository succeeds -> errorMessage cleared
      fakeService.shouldThrowAddRepo = false;
      final addOk = await provider.addRepository('https://example.com/repo.json');
      expect(addOk, isTrue);
      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, isNull);

      // 3. saveAdminCustomPlugin throws -> isLoading false, errorMessage set
      fakeService.shouldThrowSaveAdmin = true;
      await provider.saveAdminCustomPlugin(PluginService.hdhub4uOfficialPlugin);
      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, contains('saveAdminCustomPlugin failed'));

      // 4. deleteAdminCustomPlugin succeeds -> errorMessage cleared
      await provider.deleteAdminCustomPlugin('custom.id');
      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, isNull);

      // 5. deleteAdminCustomPlugin throws -> isLoading false, errorMessage set
      fakeService.shouldThrowDeleteAdmin = true;
      await provider.deleteAdminCustomPlugin('custom.id');
      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, contains('deleteAdminCustomPlugin failed'));

      // 6. refresh succeeds -> errorMessage cleared
      await provider.refresh();
      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, isNull);

      // 7. togglePlugin / import / setPlugin* errors captured safely
      fakeService.shouldThrowToggle = true;
      await provider.togglePlugin('p1', true);
      expect(provider.errorMessage, contains('togglePlugin failed'));

      fakeService.shouldThrowImportJson = true;
      expect(await provider.importFromJson('{}'), isFalse);
      expect(provider.errorMessage, contains('importJson failed'));

      fakeService.shouldThrowImportUrl = true;
      expect(await provider.importFromUrl('https://example.com/p.json'), isFalse);
      expect(provider.errorMessage, contains('importUrl failed'));

      fakeService.shouldThrowSetVerified = true;
      await provider.setPluginVerified('p1', true);
      expect(provider.errorMessage, contains('setPluginVerified failed'));

      fakeService.shouldThrowSetFeatured = true;
      await provider.setPluginFeatured('p1', true);
      expect(provider.errorMessage, contains('setPluginFeatured failed'));

      fakeService.shouldThrowSetBlacklisted = true;
      await provider.setPluginBlacklisted('p1', true);
      expect(provider.errorMessage, contains('setPluginBlacklisted failed'));

      // Retry init clears stale error
      await provider.init();
      expect(provider.isLoading, isFalse);
      expect(provider.errorMessage, isNull);
    });
  });

  group('PluginPlaybackHelper.detectPlugin', () {
    test('detects plugins reliably across mixed-case and uppercase URLs', () {
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://TIK.PORN/video/123')?.id,
        PluginService.tikpornOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://WWW.MYDESI.NET/watch/1')?.id,
        PluginService.mydesiOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://ARCHIVE.ORG/details/Sample')?.id,
        PluginService.archiveorgOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://WWW.DAILYMOTION.COM/video/x8abc')?.id,
        PluginService.dailymotionOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://DAI.LY/x8abc')?.id,
        PluginService.dailymotionOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://HUBDRIVE.SPACE/file/1')?.id,
        PluginService.hdhub4uOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://FRAMEXTV.CC/movie/550')?.id,
        PluginService.framextvOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://PIMPBUNNY.COM/videos/demo')?.id,
        PluginService.pimpbunnyOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: 'HTTPS://HOTPIC2.CC/album/abc')?.id,
        PluginService.hotpicOfficialPlugin.id,
      );
    });

    test('detects mydesi, archiveorg, dailymotion, and pwstudy by linkId', () {
      expect(
        PluginPlaybackHelper.detectPlugin(url: '', linkId: 'MYDESI_42')?.id,
        PluginService.mydesiOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: '', linkId: 'IA_movie123')?.id,
        PluginService.archiveorgOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: '', linkId: 'DM_x8abc')?.id,
        PluginService.dailymotionOfficialPlugin.id,
      );
      expect(
        PluginPlaybackHelper.detectPlugin(url: '', linkId: 'PW_batch_1')?.id,
        PluginService.pwStudyOfficialPlugin.id,
      );
    });
  });
}

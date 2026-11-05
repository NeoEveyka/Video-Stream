import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/models/pimpbunny_model.dart';
import 'package:link_saver/models/plugin_model.dart';
import 'package:link_saver/services/plugin_service.dart';
import 'package:link_saver/services/pimpbunny_service.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  group('PimpBunny Plugin Tests', () {
    test('1. Model serialization & toLinkModel conversion', () {
      const item = PimpbunnyVideoItem(
        id: 'test-slug-video',
        title: 'Test Video Title',
        url: 'https://pimpbunny.com/videos/test-slug-video/',
        posterUrl: 'https://pimpbunny.com/contents/preview.jpg',
        duration: '15:20',
        quality: '1080p',
        views: '45K',
        uploader: 'TestModel',
        directStreamUrl: 'https://pimpbunny.com/get_file/test.mp4',
        categories: ['4K', 'Exclusive'],
      );

      final json = item.toJson();
      expect(json['id'], 'test-slug-video');
      expect(json['quality'], '1080p');

      final fromJson = PimpbunnyVideoItem.fromJson(json);
      expect(fromJson.title, 'Test Video Title');
      expect(fromJson.views, '45K');

      final link = item.toLinkModel('test_user');
      expect(link.id, 'pimpbunny_test-slug-video');
      expect(link.extractedMp4Url, 'https://pimpbunny.com/get_file/test.mp4');
      expect(link.category, '18+ / Adult');
    });

    test('2. PimpBunny plugin is registered in PluginService & PluginModel', () {
      const plugin = PluginService.pimpbunnyOfficialPlugin;
      expect(plugin.id, 'com.community.pimpbunny');
      expect(plugin.isPimpbunny, isTrue);
      expect(plugin.is18Plus, isTrue);
      expect(plugin.cleanDisplayName, 'PimpBunny');
    });

    test('3. Live Catalog Fetching from PimpBunny', () async {
      final videos = await PimpbunnyService.instance.fetchVideos(page: 1);
      expect(videos.isNotEmpty, true, reason: 'Videos catalog should return items');
      final first = videos.first;
      expect(first.id.isNotEmpty, true);
      expect(first.title.isNotEmpty, true);
      expect(first.url.startsWith('https://pimpbunny.com/videos/'), true);
      expect(first.posterUrl.isNotEmpty, true);
    });

    test('4. Live Search on PimpBunny', () async {
      final searchResults = await PimpbunnyService.instance.searchVideos('teen', page: 1);
      expect(searchResults.isNotEmpty, true, reason: 'Search for "teen" should return results');
      expect(searchResults.first.title.isNotEmpty, true);
    });

    test('5. Live Video Detail & Direct Stream Extraction', () async {
      final videos = await PimpbunnyService.instance.fetchVideos(page: 1);
      expect(videos.isNotEmpty, true);

      final target = videos.first;
      final detail = await PimpbunnyService.instance.fetchVideoDetail(target);
      expect(detail != null, true, reason: 'Detail should not be null');
      expect(detail!.hasDirectStream, true, reason: 'Should have extracted at least one direct stream');
      expect(detail.streamUrl.contains('get_file') || detail.streamUrl.contains('.mp4'), true);
      expect(detail.qualities.isNotEmpty, true, reason: 'Should extract available resolutions');
      expect(detail.relatedVideos.isNotEmpty, true, reason: 'Should extract related video items');
    });

    test('6. UrlExtractorService PimpBunny URL detection', () {
      expect(UrlExtractorService.isPimpbunnyUrl('https://pimpbunny.com/videos/some-video/'), true);
      expect(UrlExtractorService.isPimpbunnyUrl('https://www.pimpbunny.com/videos/test/'), true);
      expect(UrlExtractorService.isPimpbunnyUrl('https://youtube.com/watch?v=123'), false);
    });

    test('7. PimpBunny fetchRecommendedVideos returns playable LinkModels with thumbnails', () async {
      final recs = await PimpbunnyService.instance.fetchRecommendedVideos(limit: 10);
      expect(recs.isNotEmpty, true, reason: 'Recommended videos list should not be empty');
      final first = recs.first;
      expect(first.id.startsWith('pimpbunny_'), true);
      expect(first.title.isNotEmpty, true);
      expect(first.thumbnailUrl.isNotEmpty, true);
      expect(first.thumbnailUrl.startsWith('https://pimpbunny.com/'), true);
      expect(first.thumbnailUrl.contains('format=avif'), false, reason: 'AVIF should be converted to WebP');
    });
  });
}

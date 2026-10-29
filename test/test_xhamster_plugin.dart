import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/models/plugin_model.dart';
import 'package:link_saver/models/xhamster_model.dart';
import 'package:link_saver/services/plugin_service.dart';
import 'package:link_saver/services/xhamster_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  test('xHamster plugin is properly registered in PluginService and PluginModel', () {
    const plugin = PluginService.xhamsterOfficialPlugin;
    expect(plugin.id, 'com.community.xhamster');
    expect(plugin.isXHamster, isTrue);
    expect(plugin.is18Plus, isTrue);
    expect(plugin.cleanDisplayName, 'xHamster');
    expect(plugin.supportedDomains.contains('xhamster.com'), isTrue);
    expect(plugin.supportedDomains.contains('xhwide.com'), isTrue);
    expect(plugin.supportedDomains.contains('xhopen.com'), isTrue);
    expect(plugin.supportedDomains.contains('xhamster2.desi'), isTrue);
    expect(plugin.supportedDomains.contains('xhcdn.com'), isTrue);
    expect(plugin.supportedDomains.contains('xhpingcdn.com'), isTrue);
  });

  test('XHamsterVideoItem properly converts to LinkModel for library and watch party', () {
    const item = XHamsterVideoItem(
      id: 'xh998877',
      title: 'Sample Test 4K Video',
      url: 'https://xhwide.com/videos/sample-test-4k-video-xh998877',
      posterUrl: 'https://xhcdn.com/thumb.jpg',
      duration: '15:45',
      views: '540K views',
      quality: '4K UHD',
      uploader: 'Verified Studio',
    );

    final link = item.toLinkModel('test_user', streamUrl: 'https://xhcdn.com/stream.h264.mp4');
    expect(link.id, 'xhamster_xh998877');
    expect(link.title, 'Sample Test 4K Video');
    expect(link.originalUrl, 'https://xhwide.com/videos/sample-test-4k-video-xh998877');
    expect(link.extractedMp4Url, 'https://xhcdn.com/stream.h264.mp4');
    expect(link.duration, '15:45');
    expect(link.category, '18+ / Adult');
  });

  test('XHamsterService fetchVideos parses live catalog items successfully via mirrors', () async {
    final videos = await XHamsterService.instance.fetchVideos(page: 1);
    print('Fetched ${videos.length} videos from xHamster plugin');
    expect(videos.isNotEmpty, isTrue);
    final first = videos.first;
    print('First video: id=${first.id}, title="${first.title}", duration=${first.duration}, views=${first.views}, quality=${first.quality}');
    expect(first.title.isNotEmpty, isTrue);
    expect(first.url.isNotEmpty, isTrue);
    expect(first.id.isNotEmpty, isTrue);

    // Test detail extraction on first live item
    final detail = await XHamsterService.instance.fetchVideoDetail(first);
    expect(detail != null, isTrue);
    print('Live video detail: title="${detail!.video.title}", streamUrl="${detail.streamUrl}", related=${detail.relatedVideos.length}');
  });
}

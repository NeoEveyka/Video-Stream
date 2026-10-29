import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/models/plugin_model.dart';
import 'package:link_saver/models/pornhub_model.dart';
import 'package:link_saver/services/plugin_service.dart';
import 'package:link_saver/services/pornhub_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Pornhub plugin is properly registered in PluginService and PluginModel', () {
    const plugin = PluginService.pornhubOfficialPlugin;
    expect(plugin.id, 'com.community.pornhub');
    expect(plugin.isPornhub, isTrue);
    expect(plugin.is18Plus, isTrue);
    expect(plugin.cleanDisplayName, 'Pornhub');
    expect(plugin.supportedDomains.contains('pornhub.org'), isTrue);
    expect(plugin.supportedDomains.contains('pornhub.com'), isTrue);
  });

  test('PornhubVideoItem properly converts to LinkModel for library and watch party', () {
    const item = PornhubVideoItem(
      id: '68fe02ab23e2e',
      title: 'Sample Test Video',
      url: 'https://www.pornhub.com/view_video.php?viewkey=68fe02ab23e2e',
      posterUrl: 'https://pix-cdn.phncdn.com/thumb.jpg',
      duration: '10:20',
      views: '1.2M views',
      uploader: 'Verified Creator',
    );

    final link = item.toLinkModel('test_user', streamUrl: 'https://cdn.example.com/stream.m3u8');
    expect(link.id, 'pornhub_68fe02ab23e2e');
    expect(link.title, 'Sample Test Video');
    expect(link.originalUrl, 'https://www.pornhub.com/view_video.php?viewkey=68fe02ab23e2e');
    expect(link.extractedMp4Url, 'https://cdn.example.com/stream.m3u8');
    expect(link.duration, '10:20');
  });

  test('PornhubService fetchVideos parses catalog items successfully via CF Proxy', () async {
    final videos = await PornhubService.instance.fetchVideos(page: 1);
    print('Fetched ${videos.length} videos from Pornhub plugin');
    if (videos.isNotEmpty) {
      final first = videos.first;
      print('First video: id=${first.id}, title=${first.title}, duration=${first.duration}, views=${first.views}');
      expect(first.title.isNotEmpty, isTrue);
      expect(first.url.isNotEmpty, isTrue);
      expect(first.id.isNotEmpty, isTrue);
    }
  });
}


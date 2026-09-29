import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('MKVFun multi-episode extraction test', () async {
    const testUrl = 'https://mkvfun.win/movie/indias-got-latent-2026-hindi-season-2-complete-netflix/';
    print('Testing MKVFun episode extraction for: $testUrl');

    final result = await UrlExtractorService.extractMkvFunEpisodes(testUrl);

    print('Success: ${result.success}');
    print('Show Title: ${result.title}');
    print('Cover URL: ${result.thumbnailUrl}');
    print('Total Episodes Found: ${result.items.length}');
    print('Message: ${result.message}');
    print('');

    for (int i = 0; i < result.items.length; i++) {
      final ep = result.items[i];
      print('  EP${i + 1}: ${ep.title}');
      print('    Embed URL: ${ep.originalUrl}');
    }

    expect(result.success, isTrue);
    expect(result.items.length, greaterThan(0));
  }, timeout: const Timeout(Duration(seconds: 60)));
}

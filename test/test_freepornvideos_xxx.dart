import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Full freepornvideos.xxx extraction and direct CDN resolution test', () async {
    const url = 'https://www.freepornvideos.xxx/videos/93817537/my-sex-obsessed-stepsis-cant-stop-cumming-s41e3/';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('Extraction Success: ${result.success}');
    print('Title: "${result.title}"');
    print('Resolved MP4 URL: ${result.extractedMp4Url}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('Message: ${result.message}');

    expect(result.success, true);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.startsWith('http'), true);

    final streamHead = await http.head(Uri.parse(result.extractedMp4Url!), headers: {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
      'Referer': 'https://www.freepornvideos.xxx/',
    });

    print('Direct Stream Status Code: ${streamHead.statusCode}');
    print('Stream Content-Type: ${streamHead.headers['content-type']}');
    print('Stream Content-Length: ${streamHead.headers['content-length']}');

    expect(streamHead.statusCode, 200);
    expect(streamHead.headers['content-type']?.contains('video'), true);
  });
}

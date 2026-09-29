import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Test Open-Ended Range Request (bytes=500000000-)', () async {
    const url = 'https://hubdrive.tips/file/4547232581';
    final result = await UrlExtractorService.extractMediaUrl(url);
    final rawMp4Url = result.extractedMp4Url!;

    final res = await http.get(
      Uri.parse(rawMp4Url),
      headers: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        'Range': 'bytes=500000000-',
      },
    );

    print('=== Open-Ended Range Request (500MB) ===');
    print('Status: ${res.statusCode}');
    print('Content-Range: ${res.headers['content-range']}');
    print('Content-Length: ${res.headers['content-length']}');

    expect(res.statusCode, equals(206));
    expect(res.headers['content-range'], contains('bytes 500000000-3782738244/3782738245'));
  });
}

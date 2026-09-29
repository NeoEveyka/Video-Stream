import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';
import 'package:http/http.dart' as http;

void main() {
  test('Extract and check HTTP 206 Byte Range support for HubDrive link', () async {
    const url = 'https://hubdrive.tips/file/3940120433';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== HubDrive Test Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Stream URL: ${result.extractedMp4Url}');

    expect(result.success, true);
    expect(result.extractedMp4Url != null, true);

    final streamUrl = result.extractedMp4Url!;
    final uri = Uri.parse(streamUrl);

    // Test Range request: bytes=0-1024
    final rangeRes = await http.get(
      uri,
      headers: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        'Range': 'bytes=0-1024',
      },
    );

    print('Range Request StatusCode: ${rangeRes.statusCode}');
    print('Content-Range Header: ${rangeRes.headers['content-range']}');
    print('Accept-Ranges Header: ${rangeRes.headers['accept-ranges']}');
    print('Content-Type Header: ${rangeRes.headers['content-type']}');
  });
}

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Extract Eporner user URL (video-JqZ0JHYlJuj) and verify stream playback', () async {
    const url = 'https://www.eporner.com/video-JqZ0JHYlJuj/real-indian-viral-mms-full-video/';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== Eporner User URL Test Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Duration: ${result.duration}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('Video Stream: ${result.extractedMp4Url}');
    print('Qualities: ${result.qualities?.keys.toList()}');
    print('Category: ${result.category}');
    print('Message: ${result.message}');

    expect(result.success, true);
    expect(result.title, isNotEmpty);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.isNotEmpty, true);
    expect(result.extractedMp4Url!.contains('workers.dev'), true);
    expect(result.thumbnailUrl, isNotNull);
    expect(result.thumbnailUrl!.contains('workers.dev'), true);

    // Test partial content streaming (Range request)
    final client = HttpClient();
    final req = await client.getUrl(Uri.parse(result.extractedMp4Url!));
    req.headers.set('Range', 'bytes=0-1024');
    final resp = await req.close();
    print('Stream status code: ${resp.statusCode}');
    expect(resp.statusCode, 206);
    expect(resp.contentLength, greaterThan(0));
    client.close();
  });

  test('Extract standard Eporner URL (video-i8WpuLyDL31)', () async {
    const url = 'https://www.eporner.com/video-i8WpuLyDL31/indian-college-girl-hard-fucking/';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== Eporner Second Test Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Duration: ${result.duration}');
    print('Video Stream: ${result.extractedMp4Url}');

    expect(result.success, true);
    expect(result.extractedMp4Url != null && result.extractedMp4Url!.isNotEmpty, true);
  });
}

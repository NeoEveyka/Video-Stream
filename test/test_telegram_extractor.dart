import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Telegram Video Stream Extraction Test', () async {
    const url = 'https://t.me/MovieManiaX01/5';
    print('Testing Telegram URL: $url');
    final result = await UrlExtractorService.extractMediaUrl(url);
    print('Success: ${result.success}');
    print('Extracted MP4 URL: ${result.extractedMp4Url}');
    print('Title: ${result.title}');
    print('Thumbnail URL: ${result.thumbnailUrl}');
    print('Message: ${result.message}');

    expect(result.success, true);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.contains('.mp4'), true);
  });
}

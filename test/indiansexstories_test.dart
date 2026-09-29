import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('IndianSexStories extraction test', () async {
    const url = 'https://www.indiansexstories3.com/videos/indian-girl-boyfriend-latest-viral-sex-mms/';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== Test Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('Duration: ${result.duration}');
    print('Category: ${result.category}');
    print('Extracted URL: ${result.extractedMp4Url}');
    print('Qualities: ${result.qualities?.keys.toList()}');

    expect(result.success, isTrue);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url, contains('workers.dev'));
    expect(result.extractedMp4Url, contains('indiansexstories'));
    expect(result.title, isNotNull);
    expect(result.title!.isNotEmpty, isTrue);
    expect(result.category, equals('18+ / Adult'));
  }, timeout: const Timeout(Duration(seconds: 30)));
}

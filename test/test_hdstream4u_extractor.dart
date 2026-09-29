import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('HDStream4u Extractor Test', () async {
    const testUrl = 'https://hdstream4u.com/file/f8u005v085m9';
    print('Testing extraction for: $testUrl');

    final result = await UrlExtractorService.extractMediaUrl(testUrl);

    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Extracted Video URL: ${result.extractedMp4Url}');
    print('Thumbnail URL: ${result.thumbnailUrl}');
    print('Message: ${result.message}');

    expect(result.title, isNotNull);
  });
}

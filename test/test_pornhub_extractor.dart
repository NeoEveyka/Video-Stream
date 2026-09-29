import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Extract Pornhub regional URL thumbnail and video link', () async {
    const url = 'https://de.pornhub.org/view_video.php?viewkey=68fe02ab23e2e';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== Pornhub Test Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('Video Stream: ${result.extractedMp4Url}');
    print('Category: ${result.category}');
    print('Message: ${result.message}');

    expect(result.success, true);
    expect(result.thumbnailUrl != null && result.thumbnailUrl!.isNotEmpty, true);
    expect(result.extractedMp4Url != null && result.extractedMp4Url!.isNotEmpty, true);
  });
}

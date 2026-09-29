import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Extract FreePornVideo thumbnail and video link', () async {
    const url =
        'https://www.freepornvideo.sex/xxx/27914/step-sister-s-rich-ass-is-too-good-for-her-to-resist-so-we-take-it-in-the-ass-while-we-re-home-alone/?pqr=54:ca02e299655209f5097abfd1528e3e5b:0:27914:1:';

    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== FreePornVideo Test Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('Video Stream: ${result.extractedMp4Url}');
    print('Category: ${result.category}');
    print('Message: ${result.message}');

    expect(result.success, isTrue);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.contains('.mp4'), isTrue);
    expect(result.thumbnailUrl, isNotNull);
    expect(result.thumbnailUrl!.isNotEmpty, isTrue);
  });
}

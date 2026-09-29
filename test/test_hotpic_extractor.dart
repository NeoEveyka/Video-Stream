import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Extract HotPic title, thumbnail and video link', () async {
    const url = 'https://hotpic.me/i/LMvXQj37A6a99HP5';

    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== HotPic Test Result ===');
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

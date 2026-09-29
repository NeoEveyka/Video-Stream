import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Extract IndianSexStories3 title, thumbnail and video stream', () async {
    const url = 'https://www.indiansexstories3.com/videos/hot-assamese-girlfriend-hard-fucking-with-bf/';

    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== IndianSexStories Test Result 1 ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('Video Stream: ${result.extractedMp4Url}');
    print('Category: ${result.category}');
    print('Message: ${result.message}');

    expect(result.success, isTrue);
    expect(result.thumbnailUrl, isNotNull);
    expect(result.thumbnailUrl!, contains('preview.jpg'));
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.contains('.mp4'), isTrue);
  });

  test('Extract IndianSexStories3 user requested URL', () async {
    const url = 'https://www.indiansexstories3.com/videos/virgin-girl-desi-uncle-xxx-car-porn-mms/';

    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== IndianSexStories Test Result 2 (User Request) ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('Video Stream: ${result.extractedMp4Url}');
    print('Qualities: ${result.qualities}');
    print('Message: ${result.message}');

    expect(result.success, isTrue);
    expect(result.title, isNotEmpty);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.contains('.mp4'), isTrue);
  });
}

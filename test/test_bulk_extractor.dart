import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Extract HotPic Album bulk videos and images', () async {
    const albumUrl = 'https://hotpic.me/album/LMvXQj37A6a99';
    final result = await UrlExtractorService.extractBulkAlbum(albumUrl);

    print('=== HotPic Album Bulk Extraction Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Cover URL: ${result.coverUrl}');
    print('Total Items: ${result.items.length}');
    print('Videos Count: ${result.videoCount}');
    print('Images Count: ${result.imageCount}');
    print('Message: ${result.message}');

    for (int i = 0; i < result.items.length; i++) {
      final item = result.items[i];
      print('Item #$i: title="${item.title}", isImage=${item.isImage}, stream="${item.extractedMp4Url}", thumb="${item.thumbnailUrl}"');
    }

    expect(result.success, isTrue);
    expect(result.items.length, greaterThan(0));
    expect(result.videoCount, greaterThan(0));
    expect(result.imageCount, greaterThan(0));
  });

  test('Extract HotPic User Profile bulk videos and images', () async {
    const profileUrl = 'https://hotpic.me/user/Lizethxxoo';
    final result = await UrlExtractorService.extractBulkAlbum(profileUrl);

    print('\n=== HotPic Profile Bulk Extraction Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Total Items: ${result.items.length}');
    print('Videos Count: ${result.videoCount}');
    print('Images Count: ${result.imageCount}');

    expect(result.success, isTrue);
    expect(result.items.length, greaterThan(0));
  });
}

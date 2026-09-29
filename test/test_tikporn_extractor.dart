import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('TikPorn title and stream extraction test', () async {
    const url = 'https://tik.porn/video/1596260';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('TikPorn Success: ${result.success}');
    print('TikPorn Title: "${result.title}"');
    print('TikPorn MP4: ${result.extractedMp4Url}');
    print('TikPorn Thumb: ${result.thumbnailUrl}');

    expect(result.success, true);
    expect(result.title, isNotNull);
    expect(result.title, isNot(equals('Movie Video')));
    expect(result.title!.contains('Making this arabe woman'), true);
  });
}

import 'package:link_saver/services/url_extractor_service.dart';

void main() async {
  print('=== TESTING DART INSTAGRAM EXTRACTOR ===');
  final testUrls = [
    'https://www.instagram.com/reel/C8-3v9sM_zR/',
    'https://www.instagram.com/p/DFtZlF0MQ6S/',
  ];

  for (final url in testUrls) {
    print('\nTesting URL: $url');
    final result = await UrlExtractorService.extractMediaUrl(url);
    print('  Success: ${result.success}');
    print('  Title: ${result.title}');
    print('  MP4 URL: ${result.extractedMp4Url}');
    print('  Thumbnail: ${result.thumbnailUrl}');
    print('  Message: ${result.message}');
  }
}

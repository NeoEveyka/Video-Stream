import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Regex match test', () async {
    final botHeaders = {
      'User-Agent':
          'facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)',
      'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    };

    final res = await http.get(Uri.parse('https://www.instagram.com/reel/Dbk-kmkzNsM/'), headers: botHeaders);
    final body = res.body;

    final videoVersionsMatch = RegExp(r'\\"video_versions\\"\s*:\s*\[([\s\S]*?)\]', caseSensitive: false).firstMatch(body) ??
        RegExp(r'"video_versions"\s*:\s*\[([\s\S]*?)\]', caseSensitive: false).firstMatch(body);

    print('videoVersionsMatch found: ${videoVersionsMatch != null}');
    if (videoVersionsMatch != null) {
      final content = videoVersionsMatch.group(1)!;
      final urlMatch = RegExp(r'"url"\s*:\s*"([^"]+)"', caseSensitive: false).firstMatch(content) ??
          RegExp(r'\\"url\\"\s*:\s*\\"([^\\"]+)\\"', caseSensitive: false).firstMatch(content);
      print('urlMatch found: ${urlMatch != null}');
      if (urlMatch != null) {
        print('Extracted URL: ${UrlExtractorService.cleanUrl(urlMatch.group(1)!)}');
      }
    }
  });

  test('Full Instagram Reel Extraction Test', () async {
    const rawUrl = 'https://www.instagram.com/reel/Dbk-kmkzNsM/?igsh=MmVkNWcydHU4bmI=';
    final result = await UrlExtractorService.extractMediaUrl(rawUrl);

    print('Instagram Result:');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('MP4: ${result.extractedMp4Url}');

    expect(result.success, true);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.isNotEmpty, true);
  });

  test('Full Pinterest Video Extraction Test', () async {
    const rawUrl = 'https://pin.it/7b4lK7mnG';
    final result = await UrlExtractorService.extractMediaUrl(rawUrl);

    print('Pinterest Result:');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Thumbnail: ${result.thumbnailUrl}');
    print('MP4/M3U8: ${result.extractedMp4Url}');

    expect(result.success, true);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.isNotEmpty, true);
  });
}

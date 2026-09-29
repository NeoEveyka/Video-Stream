import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('Fetch mkvfun HTML via User-Agent', () async {
    const url = 'https://mkvfun.win/movie/spider-man-brand-new-day-2026-hindi-dubbed-hdtc/';
    final response = await http.get(
      Uri.parse(url),
      headers: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'en-US,en;q=0.9',
      },
    );

    print('Status: ${response.statusCode}');
    final html = response.body;

    // Check og:image or poster
    final ogImage = RegExp(r'property="og:image"\s+content="([^"]+)"', caseSensitive: false).firstMatch(html) ??
        RegExp(r'src="([^"]+\.(?:jpg|png|webp|jpeg)[^"]*)"', caseSensitive: false).firstMatch(html);
    print('Found Poster/Thumbnail: ${ogImage?.group(1)}');

    // Check all links
    final hrefs = RegExp(r'href="([^"]+)"', caseSensitive: false).allMatches(html).map((m) => m.group(1)!).toList();
    print('All Links Count: ${hrefs.length}');
    for (final h in hrefs) {
      if (h.contains('hub') || h.contains('drive') || h.contains('cloud') || h.contains('file') || h.contains('download')) {
        print('Movie Download/Stream Link: $h');
      }
    }
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

void main() {
  test('Query Cloudflare Worker API for mkvfun.win link', () async {
    const rawUrl = 'https://mkvfun.win/movie/spider-man-brand-new-day-2026-hindi-dubbed-hdtc/';
    const workerApi = 'https://2ndbackendterastrem.baniarohan009.workers.dev/extract?url=$rawUrl';

    print('=== Querying Cloudflare Worker API for mkvfun.win ===');
    try {
      final response = await http.get(Uri.parse(workerApi)).timeout(const Duration(seconds: 10));
      print('StatusCode: ${response.statusCode}');
      print('Body: ${response.body}');

      final data = jsonDecode(response.body);
      print('Success: ${data['success']}');
      print('Title: ${data['title']}');
      print('Thumbnail: ${data['thumbnailUrl']}');
      print('Stream: ${data['extractedMp4Url']}');
    } catch (e) {
      print('Worker Query Failed: $e');
    }
  });
}

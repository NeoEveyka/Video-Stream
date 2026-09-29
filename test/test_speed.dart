import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('Speed test get_file stream URLs with embed referer', () async {
    final headers = {
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
      'Accept': 'video/mp4,video/*;q=0.9,*/*;q=0.8',
      'Referer': 'https://www.freepornvideo.sex/embed/30682/',
      'Range': 'bytes=0-1024',
    };

    const urlWithToken =
        'https://www.freepornvideo.sex/get_file/15/9e2a9e68ca347e130c83c8f1a73d0646/30000/30682/30682.mp4/?v-acctoken=MzUxN3wxfDB8MjJjMzk2MWNmYTk4ODZjNDUxOTEzNTYxOTk4ZThlNTkd78245acef4972ec&embed=true';

    print('Testing Range request with embed Referer...');
    final sw1 = Stopwatch()..start();
    final res1 = await http.get(Uri.parse(urlWithToken), headers: headers);
    sw1.stop();
    print('Embed Referer status: ${res1.statusCode}, time: ${sw1.elapsedMilliseconds}ms, bytes: ${res1.bodyBytes.length}');
  });
}

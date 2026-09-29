import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('Test downloading thumbnail image without headers vs with headers', () async {
    const thumbUrl =
        'https://pix-cdn77.phncdn.com/c6251/videos/202510/26/27555545/original/019a215b-5c87-7dd5-8f30-4af8aae0ddcc.jpg/plain/rs:fit:640:360?hash=sbt5WvNQ_nyiL2fiumYFA2Z0EXA=&validto=1785829644';

    print('1. Testing image fetch WITHOUT headers (default Image.network)...');
    try {
      final res1 = await http.get(Uri.parse(thumbUrl));
      print('Without headers status: ${res1.statusCode}, bytes: ${res1.bodyBytes.length}');
    } catch (e) {
      print('Without headers error: $e');
    }

    print('2. Testing image fetch WITH User-Agent header...');
    try {
      final res2 = await http.get(Uri.parse(thumbUrl), headers: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        'Referer': 'https://de.pornhub.org/',
      });
      print('With headers status: ${res2.statusCode}, bytes: ${res2.bodyBytes.length}');
    } catch (e) {
      print('With headers error: $e');
    }
  });
}

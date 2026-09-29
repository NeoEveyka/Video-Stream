import 'package:http/http.dart' as http;

void main() async {
  final url = 'https://new1.hdhub4u.free/the-punisher-season-1-hindi-studio-dub-webrip-alll-episodes/';
  final headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
  };

  final res = await http.get(Uri.parse(url), headers: headers);
  final body = res.body;

  final mainMatch = RegExp(r'<main[^>]*>(.*?)</main>', dotAll: true).firstMatch(body);
  if (mainMatch == null) {
    print("No main tag found");
    return;
  }
  final mainContent = mainMatch.group(1)!;

  final anchors = RegExp(r"""<a[^>]+href=["'](https?://[^"']+)["'][^>]*>(.*?)</a>""", dotAll: true).allMatches(mainContent);
  print("Total links inside <main>: ${anchors.length}");
  for (final m in anchors) {
    final link = m.group(1)!;
    final text = m.group(2)!.replaceAll(RegExp(r'<[^>]*>'), '').trim();
    print("MAIN LINK: $link  | TEXT: '$text'");
  }
}

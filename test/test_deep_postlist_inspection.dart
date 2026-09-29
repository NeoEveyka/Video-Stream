import 'package:http/http.dart' as http;

void main() async {
  final url = Uri.parse('https://hotpic.me/user/toriblackaddict');
  final response = await http.get(url, headers: {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
  });

  final body = response.body;

  // Find postlist_container start
  final containerIdx = body.indexOf('postlist_container');
  if (containerIdx == -1) {
    print("postlist_container not found!");
    return;
  }

  print("Found postlist_container at index $containerIdx");

  // Get substring starting from postlist_container
  String snippet = body.substring(containerIdx);
  // Cut at end of container or footer
  final footerIdx = snippet.indexOf('</body>');
  if (footerIdx != -1) {
    snippet = snippet.substring(0, footerIdx);
  }

  // Find all <video> tags inside postlist_container
  final videoRegex = RegExp(r'<video[^>]+src=["\x27](https?://[^"\x27]+)["\x27]', caseSensitive: false);
  final videoMatches = videoRegex.allMatches(snippet).toList();
  print("Total <video> tags inside postlist_container: ${videoMatches.length}");

  for (int i = 0; i < videoMatches.length; i++) {
    final vSrc = videoMatches[i].group(1)!;
    print("Video #$i: $vSrc");
  }

  // Find all <div class="post_wrapper..."> blocks inside postlist_container
  final divRegex = RegExp(r'<div[^>]*class=["\x27][^"\x27]*post_wrapper[^"\x27]*["\x27][^>]*>(.*?)</div>\s*(?=<div[^>]*class=["\x27][^"\x27]*post_wrapper|</body>|$)', caseSensitive: false, dotAll: true);
  final divMatches = divRegex.allMatches(snippet).toList();
  print("\nTotal post_wrapper divs: ${divMatches.length}");
}

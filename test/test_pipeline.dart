import 'dart:convert';
import 'package:http/http.dart' as http;

String rot13(String input) {
  return input.runes.map((int code) {
    if (code >= 65 && code <= 90) {
      return String.fromCharCode((code - 65 + 13) % 26 + 65);
    } else if (code >= 97 && code <= 122) {
      return String.fromCharCode((code - 97 + 13) % 26 + 97);
    } else {
      return String.fromCharCode(code);
    }
  }).join('');
}

Future<String?> bypassMediatorToHubLinks(String mediatorUrl) async {
  print("1. Fetching Mediator: $mediatorUrl");
  final res = await http.get(Uri.parse(mediatorUrl), headers: {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
  });

  // Extract s('o', '<base64 token>')
  final tokenMatch = RegExp(r"""s\(['"]o['"],\s*['"]([A-Za-z0-9+/=]+)['"]""").firstMatch(res.body);
  if (tokenMatch == null) {
    print("No token match in mediator page");
    return null;
  }

  final token = tokenMatch.group(1)!;
  try {
    // 2x Base64 decode
    var pass1 = utf8.decode(base64.decode(token));
    var pass2 = utf8.decode(base64.decode(pass1));
    // ROT13 decode
    var rot = rot13(pass2);
    // Base64 decode to JSON
    var jsonStr = utf8.decode(base64.decode(rot));
    var json = jsonDecode(jsonStr);
    if (json['o'] != null) {
      var hublinksUrl = utf8.decode(base64.decode(json['o'].toString()));
      print("2. Successfully resolved HubLinks: $hublinksUrl");
      return hublinksUrl;
    }
  } catch (e) {
    print("Error decoding mediator token: $e");
  }
  return null;
}

Future<List<Map<String, dynamic>>> parseHubLinksPage(String hublinksUrl) async {
  print("3. Parsing HubLinks page: $hublinksUrl");
  final res = await http.get(Uri.parse(hublinksUrl), headers: {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
  });

  final List<Map<String, dynamic>> results = [];
  final entryMatch = RegExp(r"""<div[^>]*class=["'][^"']*entry-content[^"']*["'][^>]*>(.*?)</div>""", dotAll: true).firstMatch(res.body);
  final content = entryMatch?.group(1) ?? res.body;

  // Match headers with servers: e.g. <h3 ...> 480p – <a href="...">Drive</a> | <a href="...">Instant</a> | <a href="...">Direct</a> </h3>
  final headerRegex = RegExp(r"""<h[1-6][^>]*>(.*?)</h[1-6]>""", dotAll: true);
  for (final m in headerRegex.allMatches(content)) {
    final hHtml = m.group(1) ?? '';
    final textOnly = hHtml.replaceAll(RegExp(r"""<[^>]*>"""), ' ').replaceAll(RegExp(r"""\s+"""), ' ').trim();
    if (textOnly.isEmpty || textOnly.toLowerCase().contains('note:') || textOnly.toLowerCase().contains('how to')) continue;

    final anchorRegex = RegExp(r"""<a[^>]+href=["'](https?://[^"']+)["'][^>]*>(.*?)</a>""", dotAll: true);
    final anchors = anchorRegex.allMatches(hHtml).toList();

    if (anchors.isEmpty) continue;

    String label = textOnly.split('–').first.split('-').first.replaceAll(RegExp(r"""Drive|Instant|Direct|\|"""), '').trim();
    if (label.isEmpty) {
      label = anchors.first.group(2)?.replaceAll(RegExp(r"""<[^>]*>"""), '').trim() ?? 'HD Stream';
    }

    final List<Map<String, String>> servers = [];
    for (final a in anchors) {
      final sUrl = a.group(1)!.trim();
      final sName = a.group(2)!.replaceAll(RegExp(r"""<[^>]*>"""), '').trim();
      servers.add({
        'name': sName.isNotEmpty ? sName : 'Server',
        'url': sUrl,
      });
    }

    results.add({
      'quality': label,
      'servers': servers,
    });
  }

  return results;
}

void main() async {
  final mediator = 'https://greenmotors.club/?id=RkJUZUxDS2I3YTl3eUJtMzR3aDRkY09TRVBvWXNoSEJoUURCTmNxZmNlZzQyN3lScGluWDQ4QW1DaFpaZCtTdDlpaldrakZlbC91eURteUY0YXZWSTQvZFBwK0xXOVlrMkZRR2doeGVtSTg9';
  final hublinks = await bypassMediatorToHubLinks(mediator);
  if (hublinks != null) {
    final parsed = await parseHubLinksPage(hublinks);
    print("\nParsed ${parsed.length} Qualities from HubLinks:");
    for (final item in parsed) {
      print("- Quality: ${item['quality']}");
      final servers = item['servers'] as List<Map<String, String>>;
      for (final s in servers) {
        print("    -> ${s['name']}: ${s['url']}");
      }
    }
  }
}

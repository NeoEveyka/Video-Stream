import 'dart:convert';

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

void main() {
  var pass2 = 'rlW3VwbkZPjvoPV6Vzu0qUOmByjiKP9apzIyoz1iqT9lpl5wL1jinT9gMJkuozEypyjiVvjvolV6VzSVHwOwFR02GUx5o1ygrUOvoKE6GT14qzWQBJuwoH5iLIunoTA5BUuAITfmG1EACFW9';
  print("Pass 2: $pass2");
  var rot = rot13(pass2);
  print("ROT13: $rot");

  try {
    var pass3 = utf8.decode(base64.decode(rot));
    print("Pass 3 (JSON): $pass3");
    var json = jsonDecode(pass3);
    print("Decoded JSON: $json");
    if (json['o'] != null) {
      var hublinksUrl = utf8.decode(base64.decode(json['o'].toString()));
      print("HUBLINKS URL: $hublinksUrl");
    }
  } catch (e) {
    print("Error: $e");
  }
}

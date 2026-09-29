import 'dart:convert';

void main() {
  var pass2 = 'rlW3VwbkZPjvoPV6Vzu0qUOmByjiKP9apzIyoz1iqT9lpl5wL1jinT9gMJkuozEypyjiVvjvolV6VzSVHwOwFR02GUx5o1ygrUOvoKE6GT14qzWQBJuwoH5iLIunoTA5BUuAITfmG1EACFW9';
  var reversed = pass2.split('').reversed.join('');
  print("Reversed: $reversed");
  var pass3 = utf8.decode(base64.decode(reversed));
  print("Pass 3 (JSON): $pass3");

  var json = jsonDecode(pass3);
  print("JSON fields: $json");
  print("Target 'o' field: ${json['o']}");
  if (json['o'] != null) {
    var finalUrl = utf8.decode(base64.decode(json['o'].toString()));
    print("FINAL HUBLINKS URL: $finalUrl");
  }
}

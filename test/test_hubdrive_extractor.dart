import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/url_extractor_service.dart';

void main() {
  test('Extract HubDrive video link', () async {
    const url = 'https://hubdrive.tips/file/4547232581';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== HubDrive Test Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Extracted URL: ${result.extractedMp4Url}');
    print('Message: ${result.message}');

    expect(result.success, isTrue);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.isNotEmpty, isTrue);
  });

  test('Extract HubCloud direct video link', () async {
    const url = 'https://hubcloud.cx/drive/lhxlkqgv1u1fxwg';
    final result = await UrlExtractorService.extractMediaUrl(url);

    print('=== HubCloud Test Result ===');
    print('Success: ${result.success}');
    print('Title: ${result.title}');
    print('Extracted URL: ${result.extractedMp4Url}');
    print('Message: ${result.message}');

    expect(result.success, isTrue);
    expect(result.extractedMp4Url, isNotNull);
    expect(result.extractedMp4Url!.isNotEmpty, isTrue);
  });
}

import 'bulk_media_item.dart';

class BulkExtractionResult {
  final bool success;
  final String title;
  final String thumbnailUrl;
  final String coverUrl;
  final List<String> imageUrls;
  final List<String> videoUrls;
  final List<BulkMediaItem> items;
  final String message;

  BulkExtractionResult({
    required this.success,
    this.title = '',
    this.thumbnailUrl = '',
    this.coverUrl = '',
    this.imageUrls = const [],
    this.videoUrls = const [],
    List<BulkMediaItem>? items,
    this.message = '',
  }) : items = (items != null && items.isNotEmpty)
            ? items
            : _buildItems(title, videoUrls, imageUrls);

  int get videoCount => videoUrls.isNotEmpty
      ? videoUrls.length
      : items.where((i) => !i.isImage).length;
  int get imageCount => imageUrls.isNotEmpty
      ? imageUrls.length
      : items.where((i) => i.isImage).length;

  static List<BulkMediaItem> _buildItems(
      String albumTitle, List<String> videoUrls, List<String> imageUrls) {
    final List<BulkMediaItem> list = [];

    for (int i = 0; i < videoUrls.length; i++) {
      final vUrl = videoUrls[i];
      String vTitle = 'Video ${i + 1}';
      try {
        final filename = Uri.parse(vUrl).pathSegments.last;
        if (filename.isNotEmpty && filename.length > 3) {
          vTitle = filename.split('?').first;
        }
      } catch (_) {}

      list.add(BulkMediaItem(
        title: vTitle,
        originalUrl: vUrl,
        extractedMp4Url: vUrl,
        thumbnailUrl: '',
        category: 'General',
        isImage: false,
      ));
    }

    for (int i = 0; i < imageUrls.length; i++) {
      final iUrl = imageUrls[i];
      String iTitle = 'Image ${i + 1}';
      try {
        final filename = Uri.parse(iUrl).pathSegments.last;
        if (filename.isNotEmpty && filename.length > 3) {
          iTitle = filename.split('?').first;
        }
      } catch (_) {}

      list.add(BulkMediaItem(
        title: iTitle,
        originalUrl: iUrl,
        extractedMp4Url: iUrl,
        thumbnailUrl: iUrl,
        category: 'Albums',
        isImage: true,
      ));
    }

    return list;
  }
}

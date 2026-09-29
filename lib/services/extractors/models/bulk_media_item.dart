class BulkMediaItem {
  final String title;
  final String originalUrl;
  final String? extractedMp4Url;
  final String thumbnailUrl;
  String category;
  final bool isImage;

  BulkMediaItem({
    required this.title,
    this.originalUrl = '',
    this.extractedMp4Url,
    this.thumbnailUrl = '',
    this.category = 'General',
    this.isImage = false,
  });
}

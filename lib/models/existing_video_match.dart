import 'album_model.dart';
import 'link_model.dart';

class ExistingVideoMatch {
  final LinkModel link;
  final AlbumModel? album;
  final List<AlbumModel> folderBreadcrumbs;
  final bool isDirectUpload;
  final String locationDisplay;

  ExistingVideoMatch({
    required this.link,
    this.album,
    this.folderBreadcrumbs = const [],
    this.isDirectUpload = true,
    required this.locationDisplay,
  });

  bool get hasFolder => album != null;

  String get albumTitle => album?.title ?? '';

  String get hierarchyPath {
    if (folderBreadcrumbs.isEmpty) {
      if (album != null) return album!.title;
      return "Direct Upload (Main Library)";
    }
    return folderBreadcrumbs.map((a) => a.title).join('  ›  ');
  }
}

import 'package:flutter/material.dart';
import 'framextv_catalog_screen.dart';

export 'framextv_catalog_screen.dart';
export 'framextv_detail_screen.dart';
export '../../../services/framextv_service.dart';
export '../../../models/framextv_model.dart';

/// Next-Gen Explorer Screen for FrameXTV HD Movies, TV Series & Anime Streams
class FrameXTVExplorerScreen extends StatelessWidget {
  final FrameXTVCategoryType initialCategory;

  const FrameXTVExplorerScreen({
    super.key,
    this.initialCategory = FrameXTVCategoryType.movies,
  });

  @override
  Widget build(BuildContext context) {
    return FrameXTVCatalogScreen(initialCategory: initialCategory);
  }
}

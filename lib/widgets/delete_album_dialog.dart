import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/album_model.dart';
import '../providers/album_provider.dart';
import '../providers/link_provider.dart';
import '../services/cloudflare_db_service.dart';
import '../utils/constants.dart';

class DeleteAlbumDialog {
  /// Shows the Delete Collection Options Dialog (Delete Album Only vs Delete Album & All Contents)
  static Future<void> showOptions(
    BuildContext context, {
    required AlbumModel album,
    VoidCallback? onDeletedSuccess,
  }) async {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: Colors.redAccent, size: 26),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                "Delete Collection",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 17.5,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Choose deletion mode for '${album.title}':",
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),

            // Option 1: Delete Album Container Only
            InkWell(
              onTap: () async {
                Navigator.pop(dialogCtx);
                await _deleteAlbumOnly(context, album, onDeletedSuccess);
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                child: Row(
                  children: [
                    Icon(Icons.folder_delete_rounded, color: Colors.amber, size: 24),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Delete Album Only",
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            "Removes album folder. Videos remain saved in your library.",
                            style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Option 2: Delete Album + All Inner Content (Recursive Deep Delete with Live Progress %)
            InkWell(
              onTap: () async {
                Navigator.pop(dialogCtx);
                await _deleteAlbumAndAllContentsWithProgress(context, album, onDeletedSuccess);
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_rounded, color: Colors.redAccent, size: 24),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Delete Album & All Contents",
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            "Permanently deletes album, sub-albums & all inner media files.",
                            style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Option 1: Fast delete album container only
  static Future<void> _deleteAlbumOnly(
    BuildContext context,
    AlbumModel album,
    VoidCallback? onDeletedSuccess,
  ) async {
    _showSimpleBufferingDialog(context, "Deleting Album Container...");

    try {
      await context.read<AlbumProvider>().deleteAlbum(album.id);
    } catch (_) {}

    if (context.mounted) {
      Navigator.pop(context); // Close buffering dialog
      onDeletedSuccess?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Album '${album.title}' deleted (Videos kept in library)."),
          backgroundColor: Colors.amber,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Option 2: Recursive Deep Deletion with Live % Progress Dialog
  static Future<void> _deleteAlbumAndAllContentsWithProgress(
    BuildContext context,
    AlbumModel rootAlbum,
    VoidCallback? onDeletedSuccess,
  ) async {
    final progressNotifier = ValueNotifier<_DeletionProgressState>(
      _DeletionProgressState(
        progressFraction: 0.0,
        completedItems: 0,
        totalItems: 0,
        statusMessage: "Scanning album hierarchy & sub-folders...",
      ),
    );

    // Show Live Percentage Progress Dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: ValueListenableBuilder<_DeletionProgressState>(
          valueListenable: progressNotifier,
          builder: (context, state, child) {
            final percentageInt = (state.progressFraction * 100).clamp(0, 100).toInt();
            return AlertDialog(
              backgroundColor: AppColors.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: AppColors.glassBorder),
              ),
              content: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Percentage Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.redAccent,
                            AppColors.primary,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.redAccent.withValues(alpha: 0.4),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Text(
                        "$percentageInt%",
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 24,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      "Deleting Album & All Contents",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 6),

                    Text(
                      state.statusMessage,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Linear Progress Bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: state.progressFraction.clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: AppColors.surface,
                        valueColor: const AlwaysStoppedAnimation<Color>(Colors.redAccent),
                      ),
                    ),
                    const SizedBox(height: 8),

                    if (state.totalItems > 0)
                      Text(
                        "${state.completedItems} of ${state.totalItems} items processed",
                        style: TextStyle(
                          color: AppColors.primaryLight,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );

    try {
      final dbService = CloudflareDbService.instance;
      final albumProvider = context.read<AlbumProvider>();
      final linkProvider = context.read<LinkProvider>();

      // Step A: Recursively fetch all descendant sub-albums
      progressNotifier.value = _DeletionProgressState(
        progressFraction: 0.05,
        completedItems: 0,
        totalItems: 0,
        statusMessage: "Scanning sub-albums & folders...",
      );

      final List<AlbumModel> subAlbums =
          await dbService.fetchAllSubAlbumsRecursive(rootAlbum);

      final List<AlbumModel> allAlbumsToDelete = [rootAlbum, ...subAlbums];

      // Step B: Gather all link IDs to delete across root and all descendant sub-albums
      progressNotifier.value = _DeletionProgressState(
        progressFraction: 0.10,
        completedItems: 0,
        totalItems: 0,
        statusMessage: "Collecting all images & videos...",
      );

      final Set<String> linkIdsToDelete = {};
      for (final album in allAlbumsToDelete) {
        linkIdsToDelete.addAll(album.linkIds);
      }

      // Query database for links matching any of the album IDs
      for (final album in allAlbumsToDelete) {
        try {
          final fetchedLinks = await dbService.getLinksForAlbum(album);
          for (final l in fetchedLinks) {
            linkIdsToDelete.add(l.id);
          }
        } catch (_) {}
      }

      final totalLinks = linkIdsToDelete.length;
      final totalAlbums = allAlbumsToDelete.length;
      final totalItems = totalLinks + totalAlbums;

      int completedItems = 0;

      // Step C: Fast Parallel Deletion of Links (In parallel batches of 10)
      final linkList = linkIdsToDelete.toList();
      const chunkSize = 10;

      for (int i = 0; i < linkList.length; i += chunkSize) {
        final end = (i + chunkSize > linkList.length) ? linkList.length : i + chunkSize;
        final chunk = linkList.sublist(i, end);

        await Future.wait(chunk.map((linkId) async {
          await linkProvider.deleteLink(linkId);
        }));

        completedItems += chunk.length;
        final fraction = totalItems > 0 ? (completedItems / totalItems) * 0.85 : 0.85;

        progressNotifier.value = _DeletionProgressState(
          progressFraction: fraction,
          completedItems: completedItems,
          totalItems: totalItems,
          statusMessage: "Deleted $completedItems of $totalLinks media files...",
        );
      }

      // Step D: Delete all sub-albums & root album in Cloudflare DB & Provider
      for (final album in allAlbumsToDelete) {
        await dbService.deleteAlbum(album.id);
        albumProvider.removeAlbumFromLocalState(album.id);
        completedItems++;

        final fraction = totalItems > 0 ? (completedItems / totalItems) : 1.0;
        progressNotifier.value = _DeletionProgressState(
          progressFraction: fraction,
          completedItems: completedItems,
          totalItems: totalItems,
          statusMessage: "Deleting folder '${album.title}'...",
        );
      }

      // Step E: Update ancestor count deltas if rootAlbum has a parent
      if (rootAlbum.parentAlbumId != null && rootAlbum.parentAlbumId!.isNotEmpty) {
        await albumProvider.propagateCountDeltas(
          rootAlbum.parentAlbumId!,
          deltaVideos: -(rootAlbum.videoCount),
          deltaPhotos: -(rootAlbum.photoCount),
          deltaSubAlbums: -1,
          includeStartSubAlbumDelta: true,
        );
      }

      progressNotifier.value = _DeletionProgressState(
        progressFraction: 1.0,
        completedItems: totalItems,
        totalItems: totalItems,
        statusMessage: "Completed!",
      );

      await Future.delayed(const Duration(milliseconds: 300));
    } catch (e) {
      debugPrint("Recursive deep delete error: $e");
    }

    if (context.mounted) {
      Navigator.pop(context); // Close progress dialog
      onDeletedSuccess?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Collection '${rootAlbum.title}', sub-albums & all contents permanently deleted!"),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  static void _showSimpleBufferingDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: AppColors.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: AppColors.glassBorder),
          ),
          content: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.primaryLight),
                const SizedBox(height: 16),
                Text(
                  message,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeletionProgressState {
  final double progressFraction;
  final int completedItems;
  final int totalItems;
  final String statusMessage;

  _DeletionProgressState({
    required this.progressFraction,
    required this.completedItems,
    required this.totalItems,
    required this.statusMessage,
  });
}
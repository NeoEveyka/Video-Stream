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
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final albumProvider = context.read<AlbumProvider>();
    final linkProvider = context.read<LinkProvider>();

    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(
              Icons.delete_forever_rounded,
              color: Colors.redAccent,
              size: 26,
            ),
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
                await _deleteAlbumOnly(
                  rootNavigator: rootNavigator,
                  messenger: messenger,
                  albumProvider: albumProvider,
                  album: album,
                  onDeletedSuccess: onDeletedSuccess,
                );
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
                    Icon(
                      Icons.folder_delete_rounded,
                      color: Colors.amber,
                      size: 24,
                    ),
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
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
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
                await _deleteAlbumAndAllContentsWithProgress(
                  rootNavigator: rootNavigator,
                  messenger: messenger,
                  albumProvider: albumProvider,
                  linkProvider: linkProvider,
                  rootAlbum: album,
                  onDeletedSuccess: onDeletedSuccess,
                );
              },
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_sweep_rounded,
                      color: Colors.redAccent,
                      size: 24,
                    ),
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
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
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
  static Future<void> _deleteAlbumOnly({
    required NavigatorState rootNavigator,
    required ScaffoldMessengerState? messenger,
    required AlbumProvider albumProvider,
    required AlbumModel album,
    VoidCallback? onDeletedSuccess,
  }) async {
    _showSimpleBufferingDialog(
      rootNavigator.context,
      "Deleting Album Container...",
    );

    String? errorMsg;
    try {
      await albumProvider.deleteAlbum(album.id);
    } catch (e) {
      errorMsg = e.toString();
      debugPrint("Delete album error: $e");
    }

    if (rootNavigator.mounted && rootNavigator.canPop()) {
      rootNavigator.pop();
    }

    if (errorMsg == null) {
      onDeletedSuccess?.call();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            "Album '${album.title}' deleted (Videos kept in library).",
          ),
          backgroundColor: Colors.amber,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger?.showSnackBar(
        SnackBar(
          content: Text("Failed to delete album: $errorMsg"),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Option 2: Recursive Deep Deletion with Live % Progress Dialog
  static Future<void> _deleteAlbumAndAllContentsWithProgress({
    required NavigatorState rootNavigator,
    required ScaffoldMessengerState? messenger,
    required AlbumProvider albumProvider,
    required LinkProvider linkProvider,
    required AlbumModel rootAlbum,
    VoidCallback? onDeletedSuccess,
  }) async {
    final progressNotifier = ValueNotifier<_DeletionProgressState>(
      _DeletionProgressState(
        progressFraction: 0.0,
        completedItems: 0,
        totalItems: 0,
        statusMessage: "Scanning album hierarchy & sub-folders...",
      ),
    );

    // Show Live Percentage Progress Dialog on rootNavigator so card unmount never breaks it
    showDialog(
      context: rootNavigator.context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: ValueListenableBuilder<_DeletionProgressState>(
          valueListenable: progressNotifier,
          builder: (context, state, child) {
            final percentageInt = (state.progressFraction * 100)
                .clamp(0, 100)
                .toInt();
            return AlertDialog(
              backgroundColor: AppColors.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: AppColors.glassBorder),
              ),
              content: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 6,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Percentage Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.redAccent, AppColors.primary],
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
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Colors.redAccent,
                        ),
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

    String? errorMsg;
    try {
      final dbService = CloudflareDbService.instance;

      // Step A: Recursively fetch all descendant sub-albums from both DB cache & AlbumProvider
      progressNotifier.value = _DeletionProgressState(
        progressFraction: 0.05,
        completedItems: 0,
        totalItems: 0,
        statusMessage: "Scanning sub-albums & folders...",
      );

      final Map<String, AlbumModel> albumsMap = {rootAlbum.id: rootAlbum};
      final List<AlbumModel> bfsQueue = [rootAlbum];
      while (bfsQueue.isNotEmpty) {
        final current = bfsQueue.removeAt(0);
        final providerSubs = albumProvider.getSubAlbums(current.id);
        for (final sub in providerSubs) {
          if (!albumsMap.containsKey(sub.id)) {
            albumsMap[sub.id] = sub;
            bfsQueue.add(sub);
          }
        }
      }

      final List<AlbumModel> dbSubAlbums = await dbService
          .fetchAllSubAlbumsRecursive(rootAlbum);
      for (final sub in dbSubAlbums) {
        albumsMap.putIfAbsent(sub.id, () => sub);
      }

      final List<AlbumModel> allAlbumsToDelete = albumsMap.values.toList();

      // Step B: Gather all link IDs to delete across root and all descendant sub-albums
      progressNotifier.value = _DeletionProgressState(
        progressFraction: 0.10,
        completedItems: 0,
        totalItems: 0,
        statusMessage: "Collecting all images & videos...",
      );

      final Set<String> linkIdsToDelete = {};
      final Set<String> albumIdsToDelete = {};
      final Set<String> albumTitlesToDelete = {};
      for (final album in allAlbumsToDelete) {
        albumIdsToDelete.add(album.id);
        if (album.title.trim().isNotEmpty) {
          albumTitlesToDelete.add(album.title.trim());
        }
        linkIdsToDelete.addAll(album.linkIds);
        final cachedLinks = albumProvider.getCachedLinks(album.id);
        if (cachedLinks != null) {
          for (final l in cachedLinks) {
            linkIdsToDelete.add(l.id);
          }
        }
      }

      // Collect any in-memory links belonging to these albums by albumId or albumName
      for (final l in [
        ...linkProvider.allRawLinks,
        ...linkProvider.watchHistoryLinks,
      ]) {
        final byId = l.albumId != null && albumIdsToDelete.contains(l.albumId);
        final byName =
            l.albumName != null &&
            albumTitlesToDelete.contains(l.albumName!.trim());
        if (byId || byName) {
          linkIdsToDelete.add(l.id);
        }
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

      // Step C: Atomic Batch Deletion of Links (avoids local disk cache race conditions)
      final linkList = linkIdsToDelete.toList();
      if (linkList.isNotEmpty) {
        await linkProvider.deleteLinksBatch(
          linkList,
          chunkSize: 10,
          onChunkCompleted: (completedLinks) {
            completedItems = completedLinks;
            final fraction = totalItems > 0
                ? (completedItems / totalItems) * 0.85
                : 0.85;

            progressNotifier.value = _DeletionProgressState(
              progressFraction: fraction,
              completedItems: completedItems,
              totalItems: totalItems,
              statusMessage:
                  "Deleted $completedLinks of $totalLinks media files...",
            );
          },
        );
      }

      // Step D: Delete all sub-albums deepest-first, then root album in DB & Provider
      for (final album in allAlbumsToDelete.reversed) {
        await albumProvider.deleteAlbum(album.id);
        completedItems++;

        final fraction = totalItems > 0 ? (completedItems / totalItems) : 1.0;
        progressNotifier.value = _DeletionProgressState(
          progressFraction: fraction,
          completedItems: completedItems,
          totalItems: totalItems,
          statusMessage: "Deleting folder '${album.title}'...",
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
      errorMsg = e.toString();
      debugPrint("Recursive deep delete error: $e");
    } finally {
      if (rootNavigator.mounted && rootNavigator.canPop()) {
        rootNavigator.pop();
      }
      progressNotifier.dispose();
    }

    if (errorMsg == null) {
      onDeletedSuccess?.call();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            "Collection '${rootAlbum.title}', sub-albums & all contents permanently deleted!",
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger?.showSnackBar(
        SnackBar(
          content: Text("Failed to delete collection: $errorMsg"),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  static void _showSimpleBufferingDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      useRootNavigator: true,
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

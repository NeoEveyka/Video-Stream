import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/link_provider.dart';
import '../../utils/constants.dart';
import '../../widgets/link_card.dart';
import '../../widgets/edit_link_dialog.dart';
import '../../utils/responsive_util.dart';

class MyUploadsScreen extends StatelessWidget {
  const MyUploadsScreen({super.key});

  void _triggerExtract(BuildContext context, link) async {
    final provider = context.read<LinkProvider>();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Extracting direct MP4 stream..."),
        duration: Duration(seconds: 2),
      ),
    );
    final result = await provider.extractMp4ForLink(link);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor:
              result.success ? AppColors.primary : AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _confirmDelete(BuildContext context, String id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text("Delete Uploaded Link?"),
        content: Text(
          "Are you sure you want to remove this link from your uploaded collection?",
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            child: const Text("Cancel"),
            onPressed: () => Navigator.pop(context),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
            ),
            child: const Text("Delete"),
            onPressed: () {
              context.read<LinkProvider>().deleteLink(id);
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final linkProvider = context.watch<LinkProvider>();
    final uploadedLinks = linkProvider.filteredUploadedLinks;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary, size: 18),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(Icons.cloud_upload_rounded, color: AppColors.primary, size: 18),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              "My Uploaded URLs",
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.8, color: AppColors.glassBorder),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Uploaded Stats Header (Telegram Card)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.glassBorder, width: 0.8),
                boxShadow: AppColors.glassShadow,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.file_upload_outlined,
                            color: AppColors.primary, size: 15),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "${uploadedLinks.length} Uploaded Links",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4), width: 0.8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.flash_on_rounded,
                            color: Color(0xFF10B981), size: 14),
                        const SizedBox(width: 4),
                        Text(
                          "${uploadedLinks.where((l) => l.isExtracted).length} MP4s",
                          style: const TextStyle(
                            color: Color(0xFF10B981),
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Links List
            Expanded(
              child: uploadedLinks.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: AppColors.cardBg,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.glassBorder, width: 0.8),
                              ),
                              child: Center(
                                child: Icon(Icons.cloud_off_rounded,
                                    size: 36, color: AppColors.primary),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              "No Uploads Yet",
                              style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              "Tap the '+' tab below to add your first video link!",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: AppColors.textMuted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Builder(
                      builder: (context) {
                        final int columns = ResponsiveUtil.getFeedGridColumns(context);
                        final double hPad = ResponsiveUtil.horizontalPadding(context);
                        if (columns > 1) {
                          return GridView.builder(
                            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: columns,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                              mainAxisExtent: ResponsiveUtil.getFeedCardMainAxisExtent(context),
                            ),
                            itemCount: uploadedLinks.length,
                            itemBuilder: (context, index) {
                              final item = uploadedLinks[index];
                              return LinkCard(
                                link: item,
                                inGrid: true,
                                isOwner: true,
                                onExtractTap: () => _triggerExtract(context, item),
                                onEditTap: () => showEditLinkDialog(context, item),
                                onDeleteTap: () => _confirmDelete(context, item.id),
                              );
                            },
                          );
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.only(left: 16, right: 16, bottom: 90),
                          itemCount: uploadedLinks.length,
                          itemBuilder: (context, index) {
                            final item = uploadedLinks[index];
                            return LinkCard(
                              link: item,
                              isOwner: true,
                              onExtractTap: () => _triggerExtract(context, item),
                              onEditTap: () => showEditLinkDialog(context, item),
                              onDeleteTap: () => _confirmDelete(context, item.id),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
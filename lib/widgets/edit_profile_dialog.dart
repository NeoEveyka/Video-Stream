import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../providers/album_provider.dart';
import '../services/r2_storage_service.dart';
import '../services/cloudflare_db_service.dart';
import '../services/image_compression_service.dart';
import '../services/direct_chat_service.dart';
import '../utils/constants.dart';
import 'in_app_notification.dart';

/// Shows the Edit Profile bottom sheet to update Display Name and Profile Photo
Future<void> showEditProfileDialog(BuildContext context) async {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const EditProfileBottomSheet(),
  );
}

class EditProfileBottomSheet extends StatefulWidget {
  const EditProfileBottomSheet({super.key});

  @override
  State<EditProfileBottomSheet> createState() => _EditProfileBottomSheetState();
}

class _EditProfileBottomSheetState extends State<EditProfileBottomSheet> {
  late TextEditingController _nameController;
  late TextEditingController _photoUrlController;
  bool _isUploading = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().userModel;
    _nameController = TextEditingController(text: user.displayName);
    _photoUrlController = TextEditingController(text: user.photoUrl);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _photoUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickAndCompressProfileImage() async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 80,
    );
    if (file == null) return;

    setState(() => _isUploading = true);

    try {
      final rawBytes = await file.readAsBytes();

      // 📸 GUARANTEED WEBP PROFILE COMPRESSION (Max 512px avatar, 80% quality -> ~40KB - 80KB)
      final compressed = await ImageCompressionService.processImageForChat(
        rawBytes: rawBytes,
        targetQuality: 80,
        maxDimension: 512,
      );

      final url = await R2StorageService.uploadImage(
        bytes: compressed.webpBytes,
        fileName: "avatar_${DateTime.now().millisecondsSinceEpoch}.webp",
        folder: 'profile_photos',
      );

      if (url != null && mounted) {
        _photoUrlController.text = url;
        setState(() {});
        InAppNotification.show(
          context,
          title: "Profile Photo Uploaded",
          message: "Compressed avatar photo (${(compressed.compressedSizeBytes / 1024).toStringAsFixed(0)} KB) uploaded!",
          type: NotificationType.success,
        );
      } else if (mounted) {
        InAppNotification.show(
          context,
          title: "Storage Notice",
          message: "Upload failed. Please check internet connection.",
          type: NotificationType.warning,
        );
      }
    } catch (e) {
      debugPrint("Error uploading profile photo: $e");
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _saveProfile() async {
    final newName = _nameController.text.trim();
    final newPhoto = _photoUrlController.text.trim();

    if (newName.isEmpty) {
      InAppNotification.show(
        context,
        title: "Name Required",
        message: "Display Name cannot be empty",
        type: NotificationType.error,
      );
      return;
    }

    setState(() => _isSaving = true);
    final auth = context.read<AuthProvider>();
    final linkProvider = context.read<LinkProvider>();
    final albumProvider = context.read<AlbumProvider>();

    await auth.updateProfile(displayName: newName, photoUrl: newPhoto);
    final userId = auth.userModel.uid;

    if (userId.isNotEmpty) {
      // 1. Live update in-memory lists across LinkProvider & AlbumProvider (instant UI refresh)
      linkProvider.updateUserProfileData(
        userId: userId,
        newName: newName,
        newAvatar: newPhoto,
      );
      albumProvider.updateUserProfileData(
        userId: userId,
        newName: newName,
        newAvatar: newPhoto,
      );

      // 2. Live update local connection cache & chat memory in DirectChatService
      await DirectChatService.instance.updateMyProfileInConnections(
        userId: userId,
        newName: newName,
        newPhoto: newPhoto,
      );

      // 3. Broadcast real-time profile update to all online peers via Go WebSocket Relay
      DirectChatService.instance.broadcastProfileUpdate(
        userId: userId,
        newName: newName,
        newPhoto: newPhoto,
      );

      // 4. Sync profile update across all user's links & albums
      CloudflareDbService.instance.updateUserDataAcrossApp(
        userId: userId,
        newName: newName,
        newAvatar: newPhoto,
      );
    }

    if (mounted) {
      setState(() => _isSaving = false);
      Navigator.pop(context);
      InAppNotification.show(
        context,
        title: "Profile Updated",
        message: "Your profile details have been saved & updated live everywhere!",
        type: NotificationType.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final photoUrl = _photoUrlController.text.trim();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.manage_accounts_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Edit Profile",
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      "Change photo and display name",
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded,
                    color: AppColors.textMuted, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Avatar Image Picker with Edit Badge
          Center(
            child: GestureDetector(
              onTap: _isUploading ? null : _pickAndCompressProfileImage,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.primaryGradient,
                    ),
                    child: CircleAvatar(
                      radius: 46,
                      backgroundColor: AppColors.background,
                      backgroundImage: photoUrl.isNotEmpty
                          ? NetworkImage(photoUrl)
                          : null,
                      child: _isUploading
                          ? const CircularProgressIndicator(
                              strokeWidth: 2.5, color: Colors.white)
                          : (photoUrl.isEmpty
                              ? Text(
                                  _nameController.text.isNotEmpty
                                      ? _nameController.text[0].toUpperCase()
                                      : "U",
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                )
                              : null),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 2),
                    ),
                    child: const Icon(Icons.camera_alt_rounded,
                        size: 16, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: _isUploading ? null : _pickAndCompressProfileImage,
              icon: _isUploading
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.primaryLight),
                    )
                  : Icon(Icons.photo_library_rounded,
                      size: 16, color: AppColors.primaryLight),
              label: Text(
                _isUploading ? "Compressing & Uploading..." : "Upload New Photo (Compressed)",
                style: TextStyle(
                  color: AppColors.primaryLight,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Display Name Field
          Text(
            "Display Name",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _nameController,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
            decoration: InputDecoration(
              hintText: "Enter your display name",
              hintStyle: TextStyle(color: AppColors.textMuted),
              prefixIcon: Icon(Icons.person_rounded,
                  color: AppColors.primaryLight, size: 18),
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.glassBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.primaryLight),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Photo URL Paste Field
          Text(
            "Photo URL (Optional)",
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _photoUrlController,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
            decoration: InputDecoration(
              hintText: "Or paste image URL here...",
              hintStyle: TextStyle(color: AppColors.textMuted),
              prefixIcon: Icon(Icons.link_rounded,
                  color: AppColors.primaryLight, size: 18),
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.glassBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.primaryLight),
              ),
            ),
            onChanged: (val) => setState(() {}),
          ),
          const SizedBox(height: 22),

          // Save Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveProfile,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 4,
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text(
                      "Save Profile Changes",
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
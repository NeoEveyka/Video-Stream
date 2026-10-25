import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/auth_provider.dart';
import '../providers/link_provider.dart';
import '../providers/album_provider.dart';
import '../providers/direct_chat_provider.dart';
import '../services/r2_storage_service.dart';
import '../services/cloudflare_db_service.dart';
import '../services/image_compression_service.dart';
import '../services/direct_chat_service.dart';
import '../utils/constants.dart';
import 'in_app_notification.dart';
import 'profile_image_cropper_dialog.dart';

/// Shows the Edit Profile bottom sheet to update Display Name and Profile Photo
Future<void> showEditProfileDialog(BuildContext context) async {
  final isWide = MediaQuery.of(context).size.width > 600;

  if (isWide) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: const EditProfileBottomSheet(isDialog: true),
        ),
      ),
    );
  } else {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => const EditProfileBottomSheet(isDialog: false),
    );
  }
}

class EditProfileBottomSheet extends StatefulWidget {
  final bool isDialog;

  const EditProfileBottomSheet({super.key, this.isDialog = false});

  @override
  State<EditProfileBottomSheet> createState() => _EditProfileBottomSheetState();
}

class _EditProfileBottomSheetState extends State<EditProfileBottomSheet> {
  late TextEditingController _nameController;
  String _currentPhotoUrl = '';
  Uint8List? _localPickedBytes;
  bool _isUploading = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().userModel;
    _nameController = TextEditingController(text: user.displayName);
    _currentPhotoUrl = user.photoUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  /// Pick Image from Gallery or Camera and launch 1:1 Aspect Ratio Cropper
  Future<void> _pickAndCropProfileImage(ImageSource source) async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 92,
    );
    if (file == null) return;

    try {
      final rawBytes = await file.readAsBytes();
      if (!mounted) return;

      // ✂️ STEP 1: Launch Interactive 1:1 Aspect Ratio Cropper
      final croppedBytes = await showProfileImageCropperDialog(
        context: context,
        rawImageBytes: rawBytes,
      );

      if (croppedBytes == null || croppedBytes.isEmpty) {
        // User cancelled crop
        return;
      }

      if (!mounted) return;

      // 📸 STEP 2: Instant Local Preview in UI
      setState(() {
        _isUploading = true;
        _localPickedBytes = croppedBytes;
      });

      // ⚡ STEP 3: Compress to WebP (512x512, High Quality)
      final compressed = await ImageCompressionService.processImageForChat(
        rawBytes: croppedBytes,
        targetQuality: 88,
        maxDimension: 512,
      );

      // ☁️ STEP 4: Upload to Cloudflare R2
      final url = await R2StorageService.uploadImage(
        bytes: compressed.webpBytes,
        fileName: "avatar_${DateTime.now().millisecondsSinceEpoch}.webp",
        folder: 'profile_photos',
      );

      if (url != null && url.isNotEmpty && mounted) {
        _currentPhotoUrl = url;
        setState(() {});

        // ⚡ AUTO-SAVE IMMEDIATELY across all services
        final currentName = _nameController.text.trim();
        final auth = context.read<AuthProvider>();
        final linkProvider = context.read<LinkProvider>();
        final albumProvider = context.read<AlbumProvider>();
        final directChatProvider = context.read<DirectChatProvider>();

        await auth.updateProfile(
          displayName: currentName.isNotEmpty ? currentName : null,
          photoUrl: url,
        );
        if (!mounted) return;

        final userId = auth.userModel.uid;
        if (userId.isNotEmpty) {
          linkProvider.updateUserProfileData(
            userId: userId,
            newName: currentName.isNotEmpty ? currentName : null,
            newAvatar: url,
          );
          albumProvider.updateUserProfileData(
            userId: userId,
            newName: currentName.isNotEmpty ? currentName : null,
            newAvatar: url,
          );
          await DirectChatService.instance.updateMyProfileInConnections(
            userId: userId,
            newName: currentName.isNotEmpty ? currentName : null,
            newPhoto: url,
          );
          DirectChatService.instance.broadcastProfileUpdate(
            userId: userId,
            newName: currentName.isNotEmpty ? currentName : null,
            newPhoto: url,
          );
          CloudflareDbService.instance.updateUserDataAcrossApp(
            userId: userId,
            newName: currentName.isNotEmpty ? currentName : null,
            newAvatar: url,
          );
          directChatProvider.updateCurrentUser(auth.userModel);
        }

        if (mounted) {
          InAppNotification.show(
            context,
            title: "Profile Photo Updated",
            message: "1:1 Avatar (${(compressed.compressedSizeBytes / 1024).toStringAsFixed(0)} KB) uploaded & saved!",
            type: NotificationType.success,
          );
        }
      } else if (mounted) {
        InAppNotification.show(
          context,
          title: "Upload Failed",
          message: "Could not upload image. Please check internet connection.",
          type: NotificationType.warning,
        );
      }
    } catch (e) {
      debugPrint("Error picking/cropping profile image: $e");
      if (mounted) {
        InAppNotification.show(
          context,
          title: "Error",
          message: "Failed to process photo: $e",
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  /// Remove Profile Photo
  Future<void> _removeProfilePhoto() async {
    setState(() {
      _localPickedBytes = null;
      _currentPhotoUrl = '';
    });

    final currentName = _nameController.text.trim();
    final auth = context.read<AuthProvider>();
    final linkProvider = context.read<LinkProvider>();
    final albumProvider = context.read<AlbumProvider>();
    final directChatProvider = context.read<DirectChatProvider>();

    await auth.updateProfile(
      displayName: currentName.isNotEmpty ? currentName : null,
      photoUrl: '',
    );
    if (!mounted) return;

    final userId = auth.userModel.uid;
    if (userId.isNotEmpty) {
      linkProvider.updateUserProfileData(
        userId: userId,
        newName: currentName.isNotEmpty ? currentName : null,
        newAvatar: '',
      );
      albumProvider.updateUserProfileData(
        userId: userId,
        newName: currentName.isNotEmpty ? currentName : null,
        newAvatar: '',
      );
      await DirectChatService.instance.updateMyProfileInConnections(
        userId: userId,
        newName: currentName.isNotEmpty ? currentName : null,
        newPhoto: '',
      );
      DirectChatService.instance.broadcastProfileUpdate(
        userId: userId,
        newName: currentName.isNotEmpty ? currentName : null,
        newPhoto: '',
      );
      CloudflareDbService.instance.updateUserDataAcrossApp(
        userId: userId,
        newName: currentName.isNotEmpty ? currentName : null,
        newAvatar: '',
      );
      directChatProvider.updateCurrentUser(auth.userModel);
    }

    if (mounted) {
      InAppNotification.show(
        context,
        title: "Photo Removed",
        message: "Profile avatar reset to default initial.",
        type: NotificationType.info,
      );
    }
  }

  /// Save Display Name & Final Profile Changes
  Future<void> _saveProfile() async {
    final newName = _nameController.text.trim();

    if (newName.isEmpty) {
      InAppNotification.show(
        context,
        title: "Name Required",
        message: "Display Name cannot be empty.",
        type: NotificationType.error,
      );
      return;
    }

    setState(() => _isSaving = true);
    final auth = context.read<AuthProvider>();
    final linkProvider = context.read<LinkProvider>();
    final albumProvider = context.read<AlbumProvider>();
    final directChatProvider = context.read<DirectChatProvider>();

    await auth.updateProfile(displayName: newName, photoUrl: _currentPhotoUrl);
    if (!mounted) return;

    final userId = auth.userModel.uid;

    if (userId.isNotEmpty) {
      linkProvider.updateUserProfileData(
        userId: userId,
        newName: newName,
        newAvatar: _currentPhotoUrl,
      );
      albumProvider.updateUserProfileData(
        userId: userId,
        newName: newName,
        newAvatar: _currentPhotoUrl,
      );

      await DirectChatService.instance.updateMyProfileInConnections(
        userId: userId,
        newName: newName,
        newPhoto: _currentPhotoUrl,
      );

      DirectChatService.instance.broadcastProfileUpdate(
        userId: userId,
        newName: newName,
        newPhoto: _currentPhotoUrl,
      );

      CloudflareDbService.instance.updateUserDataAcrossApp(
        userId: userId,
        newName: newName,
        newAvatar: _currentPhotoUrl,
      );

      directChatProvider.updateCurrentUser(auth.userModel);
    }

    if (mounted) {
      setState(() => _isSaving = false);
      Navigator.pop(context);
      InAppNotification.show(
        context,
        title: "Profile Saved",
        message: "Your profile details have been updated live everywhere!",
        type: NotificationType.success,
      );
    }
  }

  void _showImageSourcePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Change Profile Photo",
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "Select a source to pick and crop (1:1)",
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.photo_library_rounded, color: AppColors.primaryLight, size: 22),
                ),
                title: Text("Choose from Gallery", style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text("Pick and crop 1:1 image", style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndCropProfileImage(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.camera_alt_rounded, color: Color(0xFF10B981), size: 22),
                ),
                title: Text("Take Photo (Camera)", style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                subtitle: Text("Snap and crop avatar instantly", style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndCropProfileImage(ImageSource.camera);
                },
              ),
              if (_currentPhotoUrl.isNotEmpty || _localPickedBytes != null) ...[
                const Divider(height: 12, color: Colors.white10),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 22),
                  ),
                  title: const Text("Remove Photo", style: TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.w600)),
                  subtitle: Text("Reset to default letter avatar", style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _removeProfilePhoto();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authUser = context.watch<AuthProvider>().userModel;
    final hasPhoto = _localPickedBytes != null || _currentPhotoUrl.isNotEmpty;

    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.isDialog ? 20 : 16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header Bar
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.manage_accounts_rounded, color: Colors.white, size: 20),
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
                      "Customize avatar & display name",
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: AppColors.textMuted, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // 2. Centered Avatar with Glow Frame & Camera Action
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _isUploading ? null : _showImageSourcePicker,
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFF6366F1), Color(0xFF38BDF8)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: CircleAvatar(
                          radius: 48,
                          backgroundColor: AppColors.background,
                          backgroundImage: _localPickedBytes != null
                              ? MemoryImage(_localPickedBytes!)
                              : (_currentPhotoUrl.isNotEmpty
                                  ? CachedNetworkImageProvider(_currentPhotoUrl)
                                  : null) as ImageProvider?,
                          onBackgroundImageError: (_localPickedBytes != null || _currentPhotoUrl.isNotEmpty)
                              ? (error, stack) {}
                              : null,
                          child: _isUploading
                              ? Container(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.black.withValues(alpha: 0.55),
                                  ),
                                  child: const Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  ),
                                )
                              : (!hasPhoto
                                  ? Text(
                                      _nameController.text.isNotEmpty
                                          ? _nameController.text[0].toUpperCase()
                                          : "U",
                                      style: const TextStyle(
                                        fontSize: 34,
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
                          color: const Color(0xFF2AABEE),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.surface, width: 2.5),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF2AABEE).withValues(alpha: 0.4),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: const Icon(Icons.camera_alt_rounded, size: 16, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Change Photo Button
                TextButton.icon(
                  onPressed: _isUploading ? null : _showImageSourcePicker,
                  icon: _isUploading
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.primaryLight,
                          ),
                        )
                      : Icon(Icons.crop_rotate_rounded, size: 16, color: AppColors.primaryLight),
                  label: Text(
                    _isUploading ? "Uploading Cropped Photo..." : "Change & Crop Photo (1:1)",
                    style: TextStyle(
                      color: AppColors.primaryLight,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // 3. Display Name Input Field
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
            style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5),
            decoration: InputDecoration(
              hintText: "Enter your display name",
              hintStyle: TextStyle(color: AppColors.textMuted),
              prefixIcon: Icon(Icons.person_rounded, color: AppColors.primaryLight, size: 18),
              suffixIcon: _nameController.text.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.clear_rounded, color: AppColors.textMuted, size: 16),
                      onPressed: () {
                        _nameController.clear();
                        setState(() {});
                      },
                    )
                  : null,
              filled: true,
              fillColor: AppColors.background,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.glassBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.glassBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.primaryLight, width: 1.5),
              ),
            ),
            onChanged: (val) => setState(() {}),
          ),

          const SizedBox(height: 14),

          // 4. User Info Capsule (Read-only ID & Status)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.background.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.glassBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_rounded, size: 16, color: AppColors.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    authUser.email.isNotEmpty ? authUser.email : authUser.uid,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    "Active",
                    style: TextStyle(
                      color: Color(0xFF10B981),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // 5. Save Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _isSaving || _isUploading ? null : _saveProfile,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 4,
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text(
                      "Save Profile Changes",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
            ),
          ),
        ],
      ),
    );

    if (widget.isDialog) {
      return Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: content,
      );
    }

    return content;
  }
}
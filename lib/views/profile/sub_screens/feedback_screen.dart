import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../services/cloudflare_auth_service.dart';
import '../../../services/cloudflare_db_service.dart';
import '../../../services/r2_storage_service.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  String _selectedCategory = "Bug Report";
  final TextEditingController _msgController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  bool _isSubmitting = false;

  Uint8List? _screenshotBytes;
  String? _screenshotName;

  final List<String> _categories = [
    "Bug Report",
    "Feature Request",
    "MP4 Scraper Issue",
    "Live TV Channel Down",
    "UI / Design Suggestion",
    "Other",
  ];

  Future<void> _pickScreenshot() async {
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF17212B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: Color(0xFF2AABEE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.photo_library_rounded, color: Colors.white, size: 17),
              ),
              title: const Text("Choose from Gallery", style: TextStyle(color: Colors.white, fontSize: 14.5)),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const Divider(color: Color(0xFF232E3C), height: 1, indent: 60),
            ListTile(
              leading: Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 17),
              ),
              title: const Text("Take a Screenshot / Photo", style: TextStyle(color: Colors.white, fontSize: 14.5)),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    final file = await picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 80,
    );

    if (file != null) {
      final bytes = await file.readAsBytes();
      setState(() {
        _screenshotBytes = bytes;
        _screenshotName = file.name;
      });
    }
  }

  void _submitFeedback() async {
    final msg = _msgController.text.trim();
    if (msg.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please write a short message before submitting."),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final user = CloudflareAuthService.instance.currentUserModel;
      final contactEmail = _emailController.text.trim();
      String? screenshotUrl;

      if (_screenshotBytes != null) {
        final fileName = _screenshotName ?? 'feedback_screenshot.jpg';
        screenshotUrl = await R2StorageService.uploadImage(
          bytes: _screenshotBytes!,
          fileName: fileName,
          folder: 'feedbacks',
        );

        if (screenshotUrl == null || screenshotUrl.isEmpty) {
          final base64Str = base64Encode(_screenshotBytes!);
          screenshotUrl = 'data:image/jpeg;base64,$base64Str';
        }
      }

      await CloudflareDbService.instance.submitFeedback(
        category: _selectedCategory,
        message: msg,
        contactEmail: contactEmail.isNotEmpty ? contactEmail : null,
        userId: user?.uid,
        userEmail: user?.email,
        userName: user?.displayName,
        screenshotUrl: screenshotUrl,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Thank you! Your feedback has been sent to our team."),
            backgroundColor: Color(0xFF10B981),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to submit feedback: $e"),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  void dispose() {
    _msgController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: AppBar(
        title: const Text(
          "Send Feedback",
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: const Color(0xFF17212B),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Section 1: Category ──────────────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "SELECT CATEGORY",
                style: TextStyle(
                  color: Color(0xFF2AABEE),
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _categories.map((cat) {
                    final isSelected = _selectedCategory == cat;
                    return InkWell(
                      onTap: () => setState(() => _selectedCategory = cat),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF2AABEE) : const Color(0xFF0E1621),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isSelected ? const Color(0xFF2AABEE) : const Color(0xFF232E3C),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          cat,
                          style: TextStyle(
                            color: isSelected ? Colors.white : const Color(0xFF8E9BA7),
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),

            // ── Section 2: Details & Message ─────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "MESSAGE & CONTACT",
                style: TextStyle(
                  color: Color(0xFF2AABEE),
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF17212B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _msgController,
                      maxLines: 5,
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      decoration: const InputDecoration(
                        hintText: "Describe the issue or share your suggestion in detail...",
                        hintStyle: TextStyle(color: Color(0xFF6C7883), fontSize: 13),
                        contentPadding: EdgeInsets.all(16),
                        border: InputBorder.none,
                      ),
                    ),
                    const Divider(color: Color(0xFF232E3C), height: 1),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      decoration: const InputDecoration(
                        hintText: "Contact email for follow up (Optional)",
                        hintStyle: TextStyle(color: Color(0xFF6C7883), fontSize: 13),
                        prefixIcon: Icon(Icons.email_outlined, color: Color(0xFF2AABEE), size: 18),
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        border: InputBorder.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Section 3: Attachment ─────────────────────────────────────────
            const Padding(
              padding: EdgeInsets.only(left: 16, right: 16, top: 20, bottom: 8),
              child: Text(
                "ATTACH SCREENSHOT (OPTIONAL)",
                style: TextStyle(
                  color: Color(0xFF2AABEE),
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _screenshotBytes == null
                  ? InkWell(
                      onTap: _pickScreenshot,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF17212B),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF232E3C), width: 0.8),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate_rounded, color: Color(0xFF2AABEE), size: 20),
                            SizedBox(width: 8),
                            Text(
                              "Attach Screenshot or Image",
                              style: TextStyle(
                                color: Color(0xFF8E9BA7),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF17212B),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF2AABEE), width: 0.8),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              _screenshotBytes!,
                              width: 54,
                              height: 54,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _screenshotName ?? "Screenshot attached",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "${(_screenshotBytes!.lengthInBytes / 1024).toStringAsFixed(1)} KB",
                                  style: const TextStyle(
                                    color: Color(0xFF6C7883),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.cancel_rounded, color: Color(0xFFEF4444)),
                            onPressed: () {
                              setState(() {
                                _screenshotBytes = null;
                                _screenshotName = null;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
            ),

            // ── Submit Button ────────────────────────────────────────────────
            const SizedBox(height: 28),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submitFeedback,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _isSubmitting ? "Sending..." : "Submit Feedback",
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2AABEE),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

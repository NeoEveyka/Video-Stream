import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../widgets/video_thumbnail_widget.dart';
import '../../../services/chat_theme_service.dart';

class ChatAttachmentPickerSheet extends StatefulWidget {
  final VoidCallback onPickGallery;
  final VoidCallback onPickCamera;
  final VoidCallback onPickVideo;
  final VoidCallback onWatchTogether;
  final Function(List<String> paths, String caption, {int? ephemeralViewSeconds})? onSendMediaBatch;
  final Function(String text)? onSendText;

  const ChatAttachmentPickerSheet({
    super.key,
    required this.onPickGallery,
    required this.onPickCamera,
    required this.onPickVideo,
    required this.onWatchTogether,
    this.onSendMediaBatch,
    this.onSendText,
  });

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onPickGallery,
    required VoidCallback onPickCamera,
    required VoidCallback onPickVideo,
    required VoidCallback onWatchTogether,
    Function(List<String> paths, String caption, {int? ephemeralViewSeconds})? onSendMediaBatch,
    Function(String text)? onSendText,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChatAttachmentPickerSheet(
        onPickGallery: onPickGallery,
        onPickCamera: onPickCamera,
        onPickVideo: onPickVideo,
        onWatchTogether: onWatchTogether,
        onSendMediaBatch: onSendMediaBatch,
        onSendText: onSendText,
      ),
    );
  }

  @override
  State<ChatAttachmentPickerSheet> createState() =>
      _ChatAttachmentPickerSheetState();
}

class _MediaPreviewItem {
  final String path;
  final bool isVideo;
  final String? duration;

  const _MediaPreviewItem({
    required this.path,
    this.isVideo = false,
    this.duration,
  });
}

class _DeviceFileItem {
  final String path;
  final String name;
  final String extension;
  final String sizeFormatted;
  final DateTime lastModified;

  const _DeviceFileItem({
    required this.path,
    required this.name,
    required this.extension,
    required this.sizeFormatted,
    required this.lastModified,
  });
}

class _ContactItem {
  final String name;
  final String phone;
  final String initials;
  final Color avatarColor;

  const _ContactItem({
    required this.name,
    required this.phone,
    required this.initials,
    required this.avatarColor,
  });
}

class _AudioItem {
  final String path;
  final String title;
  final String duration;
  final String sizeFormatted;

  const _AudioItem({
    required this.path,
    required this.title,
    required this.duration,
    required this.sizeFormatted,
  });
}

class _ChatAttachmentPickerSheetState extends State<ChatAttachmentPickerSheet> {
  static const MethodChannel _mediaChannel =
      MethodChannel('video.play.in.link_saver/media_scanner');

  final ImagePicker _picker = ImagePicker();
  final TextEditingController _captionController = TextEditingController();
  final TextEditingController _contactSearchController =
      TextEditingController();
  final TextEditingController _audioSearchController = TextEditingController();

  final List<String> _selectedPaths = [];
  // Ephemeral view duration in seconds: 0 = Normal, 1 = 1 View (One view), 10 = 10s view, 30 = 30s view
  int _ephemeralDurationSeconds = 0;
  List<_MediaPreviewItem> _deviceMediaList = [];
  List<_DeviceFileItem> _deviceFileList = [];
  List<_ContactItem> _allContacts = [];
  List<_ContactItem> _filteredContacts = [];
  List<_AudioItem> _deviceAudioList = [];
  List<_AudioItem> _filteredAudioList = [];

  bool _hasLoadedMedia = false;
  bool _hasLoadedFiles = false;
  bool _hasLoadedContacts = false;
  bool _hasLoadedAudio = false;

  // Active Tab: 0: Gallery, 1: File, 2: Location, 3: Watch party, 4: Contact, 5: Audio
  int _activeTabIndex = 0;

  // Smooth in-sheet toast for coming soon / notifications
  String? _inSheetToastMessage;
  Timer? _inSheetToastTimer;

  @override
  void initState() {
    super.initState();
    _initSampleContacts();
    _contactSearchController.addListener(_onFilterContacts);
    _audioSearchController.addListener(_onFilterAudio);

    // Asynchronously load gallery media AFTER the bottom sheet slide animation completes
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDeviceMediaAsync();
    });
  }

  @override
  void dispose() {
    _inSheetToastTimer?.cancel();
    _captionController.dispose();
    _contactSearchController.dispose();
    _audioSearchController.dispose();
    super.dispose();
  }

  void _onFilterContacts() {
    final q = _contactSearchController.text.trim().toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filteredContacts = List.from(_allContacts);
      } else {
        _filteredContacts = _allContacts
            .where((c) =>
                c.name.toLowerCase().contains(q) ||
                c.phone.replaceAll(' ', '').contains(q))
            .toList();
      }
    });
  }

  void _onFilterAudio() {
    final q = _audioSearchController.text.trim().toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filteredAudioList = List.from(_deviceAudioList);
      } else {
        _filteredAudioList = _deviceAudioList
            .where((a) => a.title.toLowerCase().contains(q))
            .toList();
      }
    });
  }

  void _initSampleContacts() {
    final contacts = [
      _createContact("A BALANCE", "1112", const Color(0xFFF59E0B)),
      _createContact("Aanal Kaka", "+91 9101613548", const Color(0xFFF97316)),
      _createContact("Aashish", "+91 7099776064", const Color(0xFFA855F7)),
      _createContact("Aashish", "+91 6001475873", const Color(0xFFEC4899)),
      _createContact("Abhay 🏋️‍♂️", "+91 8011634151", const Color(0xFF6366F1)),
      _createContact("Abhijit!", "+91 9395279351", const Color(0xFF22C55E)),
      _createContact("Aditi Sharma", "+91 9876543210", const Color(0xFF06B6D4)),
      _createContact("Aman Verma", "+91 9812345678", const Color(0xFF3B82F6)),
      _createContact("Ankit Patel", "+91 9456781234", const Color(0xFF8B5CF6)),
      _createContact("Ananya Roy", "+91 9988776655", const Color(0xFFE11D48)),
      _createContact("Aryan Singh", "+91 9123456789", const Color(0xFF10B981)),
      _createContact("Ayush Gupta", "+91 9345678901", const Color(0xFFEAB308)),
    ];
    _allContacts = contacts;
    _filteredContacts = List.from(contacts);
  }

  _ContactItem _createContact(String name, String phone, Color color) {
    final parts = name.trim().split(RegExp(r'\s+'));
    String initials = '';
    if (parts.isNotEmpty && parts[0].isNotEmpty) {
      initials += parts[0][0].toUpperCase();
    }
    if (parts.length > 1 && parts[1].isNotEmpty) {
      final secondChar = parts[1][0];
      if (RegExp(r'[a-zA-Z]').hasMatch(secondChar)) {
        initials += secondChar.toUpperCase();
      }
    }
    if (initials.isEmpty) {
      initials = name.isNotEmpty ? name[0].toUpperCase() : 'U';
    }
    return _ContactItem(
      name: name,
      phone: phone,
      initials: initials,
      avatarColor: color,
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return "0 B";
    if (bytes < 1024) return "$bytes B";
    if (bytes < 1024 * 1024) return "${(bytes / 1024).toStringAsFixed(1)} KB";
    if (bytes < 1024 * 1024 * 1024) {
      return "${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB";
    }
    return "${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB";
  }

  // 1. Asynchronously Load Media for Gallery Tab
  Future<void> _loadDeviceMediaAsync() async {
    if (_hasLoadedMedia) return;
    _hasLoadedMedia = true;

    final List<_MediaPreviewItem> mediaItems = [];

    if (Platform.isAndroid) {
      try {
        await _mediaChannel.invokeMethod('requestStoragePermission');
        final dynamic rawMedia = await _mediaChannel
            .invokeMethod('getDeviceMedia', {'limit': 120});
        if (rawMedia is List) {
          for (final item in rawMedia) {
            if (item is Map) {
              final path = item['path']?.toString() ?? '';
              final isVideo = item['isVideo'] == true;
              final duration = item['duration']?.toString();
              if (path.isNotEmpty) {
                mediaItems.add(_MediaPreviewItem(
                  path: path,
                  isVideo: isVideo,
                  duration: duration,
                ));
              }
            }
          }
        }
      } catch (e) {
        debugPrint("Native media error: $e");
      }
    }

    if (mounted && mediaItems.isNotEmpty) {
      setState(() {
        _deviceMediaList = mediaItems;
      });
    }
  }

  // 2. Asynchronously Load Files for File Tab (Only when File tab is clicked)
  Future<void> _loadDeviceFilesAsync() async {
    if (_hasLoadedFiles) return;
    _hasLoadedFiles = true;

    final List<_DeviceFileItem> fileItems = [];

    if (Platform.isAndroid) {
      try {
        final dynamic rawFiles = await _mediaChannel
            .invokeMethod('getDeviceFiles', {'limit': 100});
        if (rawFiles is List) {
          for (final item in rawFiles) {
            if (item is Map) {
              final path = item['path']?.toString() ?? '';
              final name = item['name']?.toString() ?? 'File';
              final ext = item['extension']?.toString() ?? 'FILE';
              final size = (item['size'] as num?)?.toInt() ?? 0;
              final dateMod = (item['dateModified'] as num?)?.toInt() ?? 0;
              if (path.isNotEmpty) {
                fileItems.add(_DeviceFileItem(
                  path: path,
                  name: name,
                  extension: ext,
                  sizeFormatted: _formatFileSize(size),
                  lastModified:
                      DateTime.fromMillisecondsSinceEpoch(dateMod * 1000),
                ));
              }
            }
          }
        }
      } catch (e) {
        debugPrint("Native files error: $e");
      }
    }

    if (mounted && fileItems.isNotEmpty) {
      setState(() {
        _deviceFileList = fileItems;
      });
    }
  }

  // 3. Asynchronously Load Contacts for Contact Tab (Only when Contact tab is clicked)
  Future<void> _loadDeviceContactsAsync() async {
    if (_hasLoadedContacts) return;
    _hasLoadedContacts = true;

    if (Platform.isAndroid) {
      try {
        final dynamic rawContacts =
            await _mediaChannel.invokeMethod('getDeviceContacts');
        if (rawContacts is List && rawContacts.isNotEmpty) {
          final List<_ContactItem> realContacts = [];
          final palette = [
            const Color(0xFFF59E0B),
            const Color(0xFFF97316),
            const Color(0xFFA855F7),
            const Color(0xFFEC4899),
            const Color(0xFF6366F1),
            const Color(0xFF22C55E),
            const Color(0xFF06B6D4),
            const Color(0xFF3B82F6),
            const Color(0xFF8B5CF6),
            const Color(0xFFE11D48),
            const Color(0xFF10B981),
            const Color(0xFFEAB308),
          ];
          for (int i = 0; i < rawContacts.length; i++) {
            final item = rawContacts[i];
            if (item is Map) {
              final name = item['name']?.toString() ?? '';
              final phone = item['phone']?.toString() ?? '';
              if (name.isNotEmpty && phone.isNotEmpty) {
                final color = palette[i % palette.length];
                realContacts.add(_createContact(name, phone, color));
              }
            }
          }
          if (realContacts.isNotEmpty && mounted) {
            setState(() {
              _allContacts = realContacts;
              _filteredContacts = List.from(realContacts);
            });
          }
        }
      } catch (e) {
        debugPrint("Native contacts error: $e");
      }
    }
  }

  // 4. Asynchronously Load Audio for Audio Tab (Only when Audio tab is clicked)
  Future<void> _loadDeviceAudioAsync() async {
    if (_hasLoadedAudio) return;
    _hasLoadedAudio = true;

    final List<_AudioItem> audioItems = [];

    if (Platform.isAndroid) {
      try {
        final dynamic rawAudio = await _mediaChannel
            .invokeMethod('getDeviceAudio', {'limit': 100});
        if (rawAudio is List) {
          for (final item in rawAudio) {
            if (item is Map) {
              final path = item['path']?.toString() ?? '';
              final title = item['title']?.toString() ?? 'Audio';
              final duration = item['duration']?.toString() ?? '0:00';
              final size = (item['size'] as num?)?.toInt() ?? 0;
              if (path.isNotEmpty) {
                audioItems.add(_AudioItem(
                  path: path,
                  title: title,
                  duration: duration,
                  sizeFormatted: _formatFileSize(size),
                ));
              }
            }
          }
        }
      } catch (e) {
        debugPrint("Native audio error: $e");
      }
    }

    if (mounted && audioItems.isNotEmpty) {
      setState(() {
        _deviceAudioList = audioItems;
        _filteredAudioList = List.from(audioItems);
      });
    }
  }

  void _toggleSelectPath(String path) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedPaths.contains(path)) {
        _selectedPaths.remove(path);
      } else {
        _selectedPaths.add(path);
      }
      if (_selectedPaths.length != 1) {
        _ephemeralDurationSeconds = 0;
      }
    });
  }

  Future<void> _handlePickFromGalleryMulti() async {
    try {
      final List<XFile> pickedList = await _picker.pickMultiImage(
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (pickedList.isNotEmpty && mounted) {
        setState(() {
          for (final x in pickedList) {
            if (!_selectedPaths.contains(x.path)) {
              _selectedPaths.add(x.path);
            }
            if (!_deviceMediaList.any((it) => it.path == x.path)) {
              _deviceMediaList.insert(0, _MediaPreviewItem(path: x.path));
            }
          }
        });
      }
    } catch (e) {
      debugPrint("Pick multi image error: $e");
    }
  }

  void _handleSendSelected() {
    if (_selectedPaths.isEmpty) return;
    final pathsToSend = List<String>.from(_selectedPaths);
    final caption = _captionController.text.trim();
    final ephemeralSecs = (_selectedPaths.length == 1 && _ephemeralDurationSeconds > 0)
        ? _ephemeralDurationSeconds
        : null;

    Navigator.of(context).pop();
    if (widget.onSendMediaBatch != null) {
      widget.onSendMediaBatch!(
        pathsToSend,
        caption,
        ephemeralViewSeconds: ephemeralSecs,
      );
    }
  }

  void _handleSendSingleFile(String path, String name) {
    Navigator.of(context).pop();
    if (File(path).existsSync()) {
      if (widget.onSendMediaBatch != null) {
        widget.onSendMediaBatch!([path], name);
      }
    } else {
      if (widget.onSendText != null) {
        widget.onSendText!("📄 File: $name");
      }
    }
  }

  void _handleSendContact(_ContactItem contact) {
    Navigator.of(context).pop();
    if (widget.onSendText != null) {
      widget.onSendText!("👤 ${contact.name}\n📞 ${contact.phone}");
    }
  }

  void _handleSendAudio(_AudioItem audio) {
    Navigator.of(context).pop();
    if (File(audio.path).existsSync()) {
      if (widget.onSendMediaBatch != null) {
        widget.onSendMediaBatch!([audio.path], audio.title);
      }
    } else {
      if (widget.onSendText != null) {
        widget.onSendText!("🎵 Audio: ${audio.title} (${audio.duration})");
      }
    }
  }

  void _showComingSoon(String feature) {
    HapticFeedback.lightImpact();
    _inSheetToastTimer?.cancel();
    setState(() {
      _activeTabIndex = 2;
      _inSheetToastMessage = "This feature is coming soon";
    });
    _inSheetToastTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) {
        setState(() {
          _inSheetToastMessage = null;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ChatThemeService.instance,
      builder: (context, _) {
        final currentTheme = ChatThemeService.instance.currentTheme;
        final isLight = currentTheme.isLight;
        final bottomInset = MediaQuery.of(context).viewInsets.bottom;
        final isKeyboardOpen = bottomInset > 0;
        final screenHeight = MediaQuery.of(context).size.height;
        final sheetHeight = isKeyboardOpen
            ? (screenHeight * 0.72).clamp(480.0, 740.0)
            : (screenHeight * 0.60).clamp(420.0, 620.0);

        return Container(
          height: sheetHeight + bottomInset,
          padding: EdgeInsets.only(bottom: bottomInset),
          decoration: BoxDecoration(
            color: isLight ? const Color(0xFFFFFFFF) : currentTheme.podBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.40),
                blurRadius: 16,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Column(
                  children: [
                    // Top Drag Handle Bar
                    const SizedBox(height: 8),
                    Center(
                      child: Container(
                        width: 38,
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: isLight ? Colors.black26 : Colors.white24,
                          borderRadius: BorderRadius.circular(2.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Selection Header Pill Bar (Shown when media items are selected in Gallery)
                    if (_activeTabIndex == 0 && _selectedPaths.isNotEmpty)
                      _buildSelectionHeader(currentTheme, isLight),

                    // Active Tab Content View
                    Expanded(
                      child: _buildCurrentTabView(currentTheme, isLight),
                    ),

                    // Caption & Send Bar (Shown when media items are selected in Gallery tab)
                    if (_activeTabIndex == 0 && _selectedPaths.isNotEmpty)
                      _buildCaptionBar(currentTheme, isLight),

                    // Bottom Category Tab Bar (Shown ONLY when NO media items are selected and keyboard is closed)
                    if (_selectedPaths.isEmpty && !isKeyboardOpen)
                      _buildBottomTabBar(currentTheme, isLight),
                  ],
                ),

                // Floating in-sheet smooth toast notification
                _buildSmoothToastBanner(currentTheme, isLight),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSmoothToastBanner(ChatThemeModel currentTheme, bool isLight) {
    return Positioned(
      top: 14,
      left: 20,
      right: 20,
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          reverseDuration: const Duration(milliseconds: 240),
          transitionBuilder: (child, animation) {
            return SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.6),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutBack,
                  reverseCurve: Curves.easeInCubic,
                ),
              ),
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOut,
                ),
                child: child,
              ),
            );
          },
          child: _inSheetToastMessage != null
              ? Material(
                  color: Colors.transparent,
                  elevation: 8,
                  shadowColor: Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    key: ValueKey(_inSheetToastMessage),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: isLight
                          ? const Color(0xFF0F172A)
                          : const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: currentTheme.accentColor.withValues(alpha: 0.5),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          size: 16,
                          color: currentTheme.accentColor,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _inSheetToastMessage!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _buildSelectionHeader(ChatThemeModel currentTheme, bool isLight) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      margin: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: currentTheme.accentColor.withValues(alpha: isLight ? 0.12 : 0.22),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_rounded,
                    color: currentTheme.accentColor, size: 15),
                const SizedBox(width: 6),
                Text(
                  "${_selectedPaths.length} selected",
                  style: TextStyle(
                    color: currentTheme.accentColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          InkWell(
            onTap: () {
              setState(() {
                _selectedPaths.clear();
                _ephemeralDurationSeconds = 0;
              });
            },
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.close_rounded,
                    color: isLight ? const Color(0xFF64748B) : currentTheme.textSecondary,
                    size: 15,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    "Clear",
                    style: TextStyle(
                      color: isLight ? const Color(0xFF64748B) : currentTheme.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentTabView(ChatThemeModel currentTheme, bool isLight) {
    switch (_activeTabIndex) {
      case 0:
        return _buildGalleryView(currentTheme, isLight);
      case 1:
        return _buildFileView(currentTheme, isLight);
      case 2:
        return _buildLocationView(currentTheme, isLight);
      case 4:
        return _buildContactView(currentTheme, isLight);
      case 5:
        return _buildAudioView(currentTheme, isLight);
      default:
        return _buildGalleryView(currentTheme, isLight);
    }
  }

  // -------------------------------------------------------------
  // TAB 2: LOCATION VIEW (Smooth Coming Soon Empty State)
  // -------------------------------------------------------------
  Widget _buildLocationView(ChatThemeModel currentTheme, bool isLight) {
    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Glowing Pin Icon Circle
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    currentTheme.accentColor.withValues(alpha: 0.22),
                    currentTheme.accentColor.withValues(alpha: 0.05),
                  ],
                ),
                border: Border.all(
                  color: currentTheme.accentColor.withValues(alpha: 0.35),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: currentTheme.accentColor.withValues(alpha: 0.15),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: currentTheme.accentColor,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.location_on_rounded,
                    size: 32,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Feature Name
            Text(
              "Share Location",
              style: TextStyle(
                color: isLight ? const Color(0xFF0F172A) : Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 8),

            // Status Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4.5),
              decoration: BoxDecoration(
                color: currentTheme.accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: currentTheme.accentColor.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.access_time_filled_rounded,
                    size: 13,
                    color: currentTheme.accentColor,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    "This feature is coming soon",
                    style: TextStyle(
                      color: currentTheme.accentColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Description
            Text(
              "Real-time live location and nearby places sharing will be available in an upcoming update.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                fontSize: 13,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 22),

            // Back to gallery button
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _activeTabIndex = 0);
              },
              borderRadius: BorderRadius.circular(24),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8.5),
                decoration: BoxDecoration(
                  color: isLight ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isLight ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.arrow_back_rounded,
                      size: 15,
                      color: isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "Back to Gallery",
                      style: TextStyle(
                        color: isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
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

  // -------------------------------------------------------------
  // TAB 0: GALLERY VIEW (Zero Lag, Fast GPU Texture Cache)
  // -------------------------------------------------------------
  Widget _buildGalleryView(ChatThemeModel currentTheme, bool isLight) {
    final itemCount =
        1 + (_deviceMediaList.isNotEmpty ? _deviceMediaList.length : 0);

    return GridView.builder(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
        childAspectRatio: 1.0,
      ),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        // Tile 0: Live Camera Tile
        if (index == 0) {
          return _buildCameraGridTile(currentTheme, isLight);
        }

        final mediaIdx = index - 1;
        if (mediaIdx < _deviceMediaList.length) {
          final item = _deviceMediaList[mediaIdx];
          final isSelected = _selectedPaths.contains(item.path);
          final selectNum = _selectedPaths.indexOf(item.path) + 1;
          return _buildRealPhotoGridTile(
              item, isSelected, selectNum, currentTheme, isLight);
        }

        return const SizedBox();
      },
    );
  }

  Widget _buildCameraGridTile(ChatThemeModel currentTheme, bool isLight) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).pop();
        widget.onPickCamera();
      },
      child: Container(
        color: isLight ? const Color(0xFFF1F5F9) : const Color(0xFF242F3D),
        child: Stack(
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isLight ? const Color(0xFFE2E8F0) : const Color(0xFF17212B),
                ),
                child: Icon(
                  Icons.camera_alt_rounded,
                  color: isLight ? currentTheme.accentColor : Colors.white,
                  size: 28,
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: Icon(
                Icons.camera_alt_outlined,
                color: isLight ? const Color(0xFF94A3B8) : Colors.white70,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRealPhotoGridTile(_MediaPreviewItem item, bool isSelected,
      int selectNum, ChatThemeModel currentTheme, bool isLight) {
    final isVideo = item.isVideo ||
        ['.mp4', '.mov', '.mkv', '.webm', '.3gp', '.avi']
            .any((ext) => item.path.toLowerCase().endsWith(ext));

    return GestureDetector(
      onTap: () => _toggleSelectPath(item.path),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Ultra-fast Image / Video Card (Zero Lag, Hardware Optimized)
          if (isVideo)
            Stack(
              fit: StackFit.expand,
              children: [
                VideoThumbnailWidget(
                  videoUrl: item.path,
                  fit: BoxFit.cover,
                ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.1),
                        Colors.black.withValues(alpha: 0.4),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ],
            )
          else
            Image.file(
              File(item.path),
              fit: BoxFit.cover,
              cacheWidth: 350,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (ctx, err, stack) => Container(
                color: isLight ? const Color(0xFFF1F5F9) : const Color(0xFF242F3D),
                child: Icon(Icons.image_rounded,
                    color: isLight ? const Color(0xFF94A3B8) : Colors.white24,
                    size: 28),
              ),
            ),

          // 2. Dark dim overlay when selected
          if (isSelected)
            Container(
              color: Colors.black.withValues(alpha: 0.35),
            ),

          // 3. Selection Ring
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? currentTheme.accentColor : Colors.black38,
                border: Border.all(
                  color: Colors.white,
                  width: 1.8,
                ),
              ),
              child: Center(
                child: isSelected
                    ? Text(
                        "$selectNum",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
            ),
          ),

          // 4. Video duration badge
          if (isVideo)
            Positioned(
              bottom: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.play_arrow_rounded,
                        color: Colors.white, size: 12),
                    const SizedBox(width: 2),
                    Text(
                      item.duration != null && item.duration!.isNotEmpty
                          ? item.duration!
                          : "0:10",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCaptionBar(ChatThemeModel currentTheme, bool isLight) {
    final textColor = isLight ? const Color(0xFF0F172A) : Colors.white;
    final hintColor = isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8);
    final inputBg = isLight ? const Color(0xFFF1F5F9) : const Color(0xFF242F3D);
    final borderColor = isLight ? const Color(0xFFE2E8F0) : Colors.white12;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: isLight ? const Color(0xFFFFFFFF) : currentTheme.podBackground,
        border: Border(
          top: BorderSide(
            color: isLight
                ? const Color(0xFFE2E8F0)
                : currentTheme.podBorder.withValues(alpha: 0.6),
            width: 0.8,
          ),
        ),
      ),
      child: Row(
        children: [
          // Emoji button
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () {},
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.sentiment_satisfied_alt_outlined,
                  color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  size: 24,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),

          // Caption Text Field Pill (with explicit filled: false to override global ThemeData)
          Expanded(
            child: Container(
              padding: const EdgeInsets.only(left: 14, right: 6),
              decoration: BoxDecoration(
                color: inputBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderColor, width: 0.8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _captionController,
                      textCapitalization: TextCapitalization.sentences,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                      cursorColor: currentTheme.accentColor,
                      decoration: InputDecoration(
                        hintText: "Add a caption...",
                        hintStyle: TextStyle(
                          color: hintColor,
                          fontSize: 14.5,
                          fontWeight: FontWeight.normal,
                        ),
                        filled: false,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                    ),
                  ),
                  // ⏱️ Ephemeral View Mode (1 View, 10s, 30s) - ONLY shown when EXACTLY 1 image is selected
                  if (_selectedPaths.length == 1)
                    _buildEphemeralViewOptionButton(currentTheme, isLight),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Send Button
          GestureDetector(
            onTap: _handleSendSelected,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: currentTheme.accentColor,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: currentTheme.accentColor.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _selectedPaths.length > 1
                        ? "Send (${_selectedPaths.length})"
                        : "Send",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 5),
                  const Icon(Icons.send_rounded, color: Colors.white, size: 15),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // EPHEMERAL VIEW OPTIONS (1 View, 10s, 30s)
  // -------------------------------------------------------------
  Widget _buildEphemeralViewOptionButton(ChatThemeModel currentTheme, bool isLight) {
    final isSelected = _ephemeralDurationSeconds > 0;
    final activeColor = currentTheme.accentColor;
    final inactiveColor = isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8);

    String label = "";
    if (_ephemeralDurationSeconds == 1) {
      label = "1";
    } else if (_ephemeralDurationSeconds == 10) {
      label = "10s";
    } else if (_ephemeralDurationSeconds == 30) {
      label = "30s";
    }

    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.lightImpact();
            _showEphemeralViewOptionsSheet(currentTheme, isLight);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.symmetric(
              horizontal: isSelected ? 8 : 6,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: isSelected ? activeColor.withValues(alpha: 0.15) : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? activeColor : inactiveColor.withValues(alpha: 0.4),
                width: isSelected ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isSelected ? Icons.timer_outlined : Icons.timer_outlined,
                  size: 17,
                  color: isSelected ? activeColor : inactiveColor,
                ),
                if (label.isNotEmpty) ...[
                  const SizedBox(width: 3),
                  Text(
                    label,
                    style: TextStyle(
                      color: activeColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEphemeralViewOptionsSheet(ChatThemeModel currentTheme, bool isLight) {
    final bgColor = isLight ? Colors.white : const Color(0xFF1E293B);
    final textColor = isLight ? const Color(0xFF0F172A) : Colors.white;
    final subtitleColor = isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          padding: EdgeInsets.only(
            top: 12,
            bottom: MediaQuery.of(ctx).padding.bottom + 16,
            left: 18,
            right: 18,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top drag pill
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: isLight ? const Color(0xFFCBD5E1) : Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: currentTheme.accentColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.timer_rounded,
                      color: currentTheme.accentColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Media View Timer",
                          style: TextStyle(
                            color: textColor,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          "Recipient can only view media for selected duration",
                          style: TextStyle(
                            color: subtitleColor,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, thickness: 0.6),
              const SizedBox(height: 6),
              _buildEphemeralOptionTile(
                title: "Off (Normal)",
                subtitle: "Recipient can view and keep the photo normally",
                icon: Icons.all_inclusive_rounded,
                seconds: 0,
                currentTheme: currentTheme,
                isLight: isLight,
              ),
              _buildEphemeralOptionTile(
                title: "1 View (View Once)",
                subtitle: "Photo closes and disappears right after viewing once",
                icon: Icons.looks_one_rounded,
                seconds: 1,
                currentTheme: currentTheme,
                isLight: isLight,
              ),
              _buildEphemeralOptionTile(
                title: "10 Seconds View",
                subtitle: "Photo auto-closes and expires after 10 seconds",
                icon: Icons.timer_outlined,
                badge: "10s",
                seconds: 10,
                currentTheme: currentTheme,
                isLight: isLight,
              ),
              _buildEphemeralOptionTile(
                title: "30 Seconds View",
                subtitle: "Photo auto-closes and expires after 30 seconds",
                icon: Icons.timer_outlined,
                badge: "30s",
                seconds: 30,
                currentTheme: currentTheme,
                isLight: isLight,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEphemeralOptionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    String? badge,
    required int seconds,
    required ChatThemeModel currentTheme,
    required bool isLight,
  }) {
    final isSelected = _ephemeralDurationSeconds == seconds;
    final textColor = isLight ? const Color(0xFF0F172A) : Colors.white;
    final subtitleColor = isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8);

    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _ephemeralDurationSeconds = seconds;
        });
        Navigator.of(context).pop();
      },
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isSelected
                    ? currentTheme.accentColor.withValues(alpha: 0.15)
                    : (isLight ? const Color(0xFFF1F5F9) : const Color(0xFF334155)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: badge != null
                    ? Text(
                        badge,
                        style: TextStyle(
                          color: isSelected ? currentTheme.accentColor : textColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      )
                    : Icon(
                        icon,
                        color: isSelected ? currentTheme.accentColor : textColor,
                        size: 20,
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 14.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: subtitleColor,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(
                Icons.check_circle_rounded,
                color: currentTheme.accentColor,
                size: 22,
              )
            else
              Icon(
                Icons.radio_button_unchecked_rounded,
                color: subtitleColor.withValues(alpha: 0.5),
                size: 20,
              ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // TAB 1: FILE VIEW
  // -------------------------------------------------------------
  Widget _buildFileView(ChatThemeModel currentTheme, bool isLight) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      children: [
        // 1. Internal Storage Option (Green)
        _buildFileOptionRow(
          icon: Icons.dns_rounded,
          iconBgColor: const Color(0xFF22C55E),
          title: "Internal Storage",
          subtitle: "Browse your file system",
          currentTheme: currentTheme,
          isLight: isLight,
          onTap: () {
            _handlePickFromGalleryMulti();
          },
        ),
        const SizedBox(height: 14),

        // 2. App Storage Option (Cyan)
        _buildFileOptionRow(
          icon: Icons.folder_rounded,
          iconBgColor: currentTheme.accentColor,
          title: "App Storage",
          subtitle: "Browse downloaded & saved files",
          currentTheme: currentTheme,
          isLight: isLight,
          onTap: () {
            _loadDeviceFilesAsync();
          },
        ),
        const SizedBox(height: 14),

        // 3. Gallery Option (Orange)
        _buildFileOptionRow(
          icon: Icons.photo_library_rounded,
          iconBgColor: const Color(0xFFF59E0B),
          title: "Gallery",
          subtitle: "To send images without compression",
          currentTheme: currentTheme,
          isLight: isLight,
          onTap: () {
            _handlePickFromGalleryMulti();
          },
        ),

        const SizedBox(height: 20),

        // Recent Files Section Header
        Text(
          "Recent files",
          style: TextStyle(
            color: currentTheme.accentColor,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),

        // Recent Files List
        if (_deviceFileList.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                "Loading recent files...",
                style: TextStyle(
                  color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                  fontSize: 13.5,
                ),
              ),
            ),
          )
        else
          ..._deviceFileList.map((item) => _buildRecentFileTile(item, currentTheme, isLight)),
      ],
    );
  }

  Widget _buildFileOptionRow({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    required ChatThemeModel currentTheme,
    required bool isLight,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: isLight ? const Color(0xFF0F172A) : Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentFileTile(_DeviceFileItem file, ChatThemeModel currentTheme, bool isLight) {
    Color badgeColor = const Color(0xFF22C55E); // Green default for mp4/media
    if (file.extension == 'PDF') {
      badgeColor = const Color(0xFFEF4444);
    } else if (file.extension == 'DOC' || file.extension == 'DOCX') {
      badgeColor = const Color(0xFF3B82F6);
    } else if (file.extension == 'ZIP' || file.extension == 'RAR') {
      badgeColor = const Color(0xFFA855F7);
    } else if (file.extension == 'APK') {
      badgeColor = const Color(0xFFF97316);
    } else if (file.extension == '?') {
      badgeColor = const Color(0xFF10B981);
    }

    return InkWell(
      onTap: () => _handleSendSingleFile(file.path, file.name),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            // Extension icon badge
            Container(
              width: 42,
              height: 44,
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  file.extension.toLowerCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 11.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    style: TextStyle(
                      color: isLight ? const Color(0xFF0F172A) : Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    file.sizeFormatted,
                    style: TextStyle(
                      color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // TAB 4: CONTACT VIEW
  // -------------------------------------------------------------
  Widget _buildContactView(ChatThemeModel currentTheme, bool isLight) {
    return Column(
      children: [
        // Search Contacts Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isLight ? const Color(0xFFF1F5F9) : const Color(0xFF242F3D),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isLight ? const Color(0xFFE2E8F0) : Colors.white10,
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded,
                    color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                    size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _contactSearchController,
                    style: TextStyle(
                      color: isLight ? const Color(0xFF0F172A) : Colors.white,
                      fontSize: 14.5,
                    ),
                    cursorColor: currentTheme.accentColor,
                    decoration: InputDecoration(
                      hintText: "Search contacts",
                      hintStyle: TextStyle(
                        color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                        fontSize: 14.5,
                      ),
                      filled: false,
                      fillColor: Colors.transparent,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                if (_contactSearchController.text.isNotEmpty)
                  GestureDetector(
                    onTap: () => _contactSearchController.clear(),
                    child: Icon(Icons.close_rounded,
                        color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                        size: 18),
                  ),
              ],
            ),
          ),
        ),

        // Contacts List
        Expanded(
          child: _filteredContacts.isEmpty
              ? Center(
                  child: Text(
                    "No contacts found",
                    style: TextStyle(
                      color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                      fontSize: 14,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: _filteredContacts.length,
                  itemBuilder: (context, index) {
                    final c = _filteredContacts[index];
                    return _buildContactTile(c, currentTheme, isLight);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildContactTile(_ContactItem contact, ChatThemeModel currentTheme, bool isLight) {
    return InkWell(
      onTap: () => _handleSendContact(contact),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            // Circular Avatar with Initials
            CircleAvatar(
              radius: 22,
              backgroundColor: contact.avatarColor,
              child: Text(
                contact.initials,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.name,
                    style: TextStyle(
                      color: isLight ? const Color(0xFF0F172A) : Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    contact.phone,
                    style: TextStyle(
                      color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // TAB 5: AUDIO VIEW
  // -------------------------------------------------------------
  Widget _buildAudioView(ChatThemeModel currentTheme, bool isLight) {
    return Column(
      children: [
        // Search Audio Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isLight ? const Color(0xFFF1F5F9) : const Color(0xFF242F3D),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isLight ? const Color(0xFFE2E8F0) : Colors.white10,
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.search_rounded,
                    color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                    size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _audioSearchController,
                    style: TextStyle(
                      color: isLight ? const Color(0xFF0F172A) : Colors.white,
                      fontSize: 14.5,
                    ),
                    cursorColor: currentTheme.accentColor,
                    decoration: InputDecoration(
                      hintText: "Search audio & music",
                      hintStyle: TextStyle(
                        color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                        fontSize: 14.5,
                      ),
                      filled: false,
                      fillColor: Colors.transparent,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Audio List
        Expanded(
          child: _filteredAudioList.isEmpty
              ? Center(
                  child: Text(
                    "No audio files found",
                    style: TextStyle(
                      color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                      fontSize: 14,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: _filteredAudioList.length,
                  itemBuilder: (context, index) {
                    final audio = _filteredAudioList[index];
                    return InkWell(
                      onTap: () => _handleSendAudio(audio),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: const Color(0xFFA855F7),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.music_note_rounded,
                                  color: Colors.white, size: 24),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    audio.title,
                                    style: TextStyle(
                                      color: isLight ? const Color(0xFF0F172A) : Colors.white,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    "${audio.duration} • ${audio.sizeFormatted}",
                                    style: TextStyle(
                                      color: isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2),
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.send_rounded,
                                  color: currentTheme.accentColor, size: 20),
                              onPressed: () => _handleSendAudio(audio),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------
  // BOTTOM TAB BAR
  // -------------------------------------------------------------
  Widget _buildBottomTabBar(ChatThemeModel currentTheme, bool isLight) {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: isLight ? const Color(0xFFFFFFFF) : currentTheme.podBackground,
        border: Border(
          top: BorderSide(
            color: isLight
                ? const Color(0xFFE2E8F0)
                : currentTheme.podBorder.withValues(alpha: 0.6),
            width: 1.0,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildBottomTab(
            index: 0,
            icon: Icons.photo_library_rounded,
            label: "Gallery",
            currentTheme: currentTheme,
            isLight: isLight,
            onTap: () {
              if (_activeTabIndex == 0) {
                _handlePickFromGalleryMulti();
              } else {
                setState(() => _activeTabIndex = 0);
              }
            },
          ),
          _buildBottomTab(
            index: 1,
            icon: Icons.insert_drive_file_outlined,
            label: "File",
            currentTheme: currentTheme,
            isLight: isLight,
            onTap: () {
              setState(() => _activeTabIndex = 1);
              _loadDeviceFilesAsync();
            },
          ),
          _buildBottomTab(
            index: 2,
            icon: _activeTabIndex == 2
                ? Icons.location_on_rounded
                : Icons.location_on_outlined,
            label: "Location",
            currentTheme: currentTheme,
            isLight: isLight,
            onTap: () {
              _showComingSoon("Location");
            },
          ),
          _buildBottomTab(
            index: 3,
            icon: Icons.live_tv_rounded,
            label: "Watch party",
            hasStarBadge: true,
            currentTheme: currentTheme,
            isLight: isLight,
            onTap: () {
              Navigator.of(context).pop();
              widget.onWatchTogether();
            },
          ),
          _buildBottomTab(
            index: 4,
            icon: Icons.person_outline_rounded,
            label: "Contact",
            currentTheme: currentTheme,
            isLight: isLight,
            onTap: () {
              setState(() => _activeTabIndex = 4);
              _loadDeviceContactsAsync();
            },
          ),
          _buildBottomTab(
            index: 5,
            icon: Icons.headphones_rounded,
            label: "Audio",
            currentTheme: currentTheme,
            isLight: isLight,
            onTap: () {
              setState(() => _activeTabIndex = 5);
              _loadDeviceAudioAsync();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBottomTab({
    required int index,
    required IconData icon,
    required String label,
    required ChatThemeModel currentTheme,
    required bool isLight,
    bool hasStarBadge = false,
    required VoidCallback onTap,
  }) {
    final isSelected = _activeTabIndex == index;
    final color = isSelected
        ? currentTheme.accentColor
        : (isLight ? const Color(0xFF64748B) : const Color(0xFF7E90A2));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, color: color, size: 22),
                if (hasStarBadge)
                  Positioned(
                    top: -3,
                    right: -5,
                    child: Container(
                      padding: const EdgeInsets.all(1.5),
                      decoration: const BoxDecoration(
                        color: Color(0xFFA855F7),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.star_rounded,
                          color: Colors.white, size: 8),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

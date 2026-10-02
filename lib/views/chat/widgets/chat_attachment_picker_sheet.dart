import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../services/video_thumbnail_service.dart';

class ChatAttachmentPickerSheet extends StatefulWidget {
  final VoidCallback onPickGallery;
  final VoidCallback onPickCamera;
  final VoidCallback onPickVideo;
  final VoidCallback onWatchTogether;
  final Function(List<String> paths, String caption)? onSendMediaBatch;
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
    Function(List<String> paths, String caption)? onSendMediaBatch,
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

    Navigator.of(context).pop();
    if (widget.onSendMediaBatch != null) {
      widget.onSendMediaBatch!(pathsToSend, caption);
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("📍 $feature is coming soon!"),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final sheetHeight = (screenHeight * 0.60).clamp(420.0, 620.0);

    return Container(
      height: sheetHeight + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Color(0xFF17212B),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Top Drag Handle Bar
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 38,
                height: 4.5,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2.5),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Active Tab Content View
            Expanded(
              child: _buildCurrentTabView(),
            ),

            // Caption & Send Bar (Shown when media items are selected in Gallery tab)
            if (_activeTabIndex == 0 && _selectedPaths.isNotEmpty)
              _buildCaptionBar(),

            // Bottom Category Tab Bar
            _buildBottomTabBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentTabView() {
    switch (_activeTabIndex) {
      case 0:
        return _buildGalleryView();
      case 1:
        return _buildFileView();
      case 4:
        return _buildContactView();
      case 5:
        return _buildAudioView();
      default:
        return _buildGalleryView();
    }
  }

  // -------------------------------------------------------------
  // TAB 0: GALLERY VIEW (Zero Lag, Fast GPU Texture Cache)
  // -------------------------------------------------------------
  Widget _buildGalleryView() {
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
          return _buildCameraGridTile();
        }

        final mediaIdx = index - 1;
        if (mediaIdx < _deviceMediaList.length) {
          final item = _deviceMediaList[mediaIdx];
          final isSelected = _selectedPaths.contains(item.path);
          final selectNum = _selectedPaths.indexOf(item.path) + 1;
          return _buildRealPhotoGridTile(item, isSelected, selectNum);
        }

        return const SizedBox();
      },
    );
  }

  Widget _buildCameraGridTile() {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).pop();
        widget.onPickCamera();
      },
      child: Container(
        color: const Color(0xFF242F3D),
        child: Stack(
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF17212B),
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
            const Positioned(
              top: 6,
              right: 6,
              child: Icon(
                Icons.camera_alt_outlined,
                color: Colors.white70,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRealPhotoGridTile(
      _MediaPreviewItem item, bool isSelected, int selectNum) {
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
                  videoPath: item.path,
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
                color: const Color(0xFF242F3D),
                child: const Icon(Icons.image_rounded,
                    color: Colors.white24, size: 28),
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
                color: isSelected ? const Color(0xFF2AABEE) : Colors.black38,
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

  Widget _buildCaptionBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      decoration: BoxDecoration(
        color: const Color(0xFF242F3D),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          const Icon(Icons.sentiment_satisfied_alt_outlined,
              color: Color(0xFF7E90A2), size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _captionController,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(color: Colors.white, fontSize: 15),
              decoration: const InputDecoration(
                hintText: "Add a caption...",
                hintStyle: TextStyle(
                  color: Color(0xFF7E90A2),
                  fontSize: 15,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: _handleSendSelected,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF2AABEE),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "Send ${_selectedPaths.length > 1 ? '(${_selectedPaths.length})' : ''}",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.send_rounded, color: Colors.white, size: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // TAB 1: FILE VIEW
  // -------------------------------------------------------------
  Widget _buildFileView() {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      children: [
        // 1. Internal Storage Option (Green)
        _buildFileOptionRow(
          icon: Icons.dns_rounded,
          iconBgColor: const Color(0xFF22C55E),
          title: "Internal Storage",
          subtitle: "Browse your file system",
          onTap: () {
            _handlePickFromGalleryMulti();
          },
        ),
        const SizedBox(height: 14),

        // 2. App Storage Option (Cyan)
        _buildFileOptionRow(
          icon: Icons.folder_rounded,
          iconBgColor: const Color(0xFF2AABEE),
          title: "App Storage",
          subtitle: "Browse downloaded & saved files",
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
          onTap: () {
            _handlePickFromGalleryMulti();
          },
        ),

        const SizedBox(height: 20),

        // Recent Files Section Header (Cyan text)
        const Text(
          "Recent files",
          style: TextStyle(
            color: Color(0xFF539EE2),
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),

        // Recent Files List
        if (_deviceFileList.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                "Loading recent files...",
                style: TextStyle(color: Color(0xFF7E90A2), fontSize: 13.5),
              ),
            ),
          )
        else
          ..._deviceFileList.map((item) => _buildRecentFileTile(item)),
      ],
    );
  }

  Widget _buildFileOptionRow({
    required IconData icon,
    required Color iconBgColor,
    required String title,
    required String subtitle,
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
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFF7E90A2),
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

  Widget _buildRecentFileTile(_DeviceFileItem file) {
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
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    file.sizeFormatted,
                    style: const TextStyle(
                      color: Color(0xFF7E90A2),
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
  Widget _buildContactView() {
    return Column(
      children: [
        // Search Contacts Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF242F3D),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded,
                    color: Color(0xFF7E90A2), size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _contactSearchController,
                    style: const TextStyle(color: Colors.white, fontSize: 14.5),
                    decoration: const InputDecoration(
                      hintText: "Search contacts",
                      hintStyle: TextStyle(
                        color: Color(0xFF7E90A2),
                        fontSize: 14.5,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                if (_contactSearchController.text.isNotEmpty)
                  GestureDetector(
                    onTap: () => _contactSearchController.clear(),
                    child: const Icon(Icons.close_rounded,
                        color: Color(0xFF7E90A2), size: 18),
                  ),
              ],
            ),
          ),
        ),

        // Contacts List
        Expanded(
          child: _filteredContacts.isEmpty
              ? const Center(
                  child: Text(
                    "No contacts found",
                    style: TextStyle(color: Color(0xFF7E90A2), fontSize: 14),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: _filteredContacts.length,
                  itemBuilder: (context, index) {
                    final c = _filteredContacts[index];
                    return _buildContactTile(c);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildContactTile(_ContactItem contact) {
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
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    contact.phone,
                    style: const TextStyle(
                      color: Color(0xFF7E90A2),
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
  Widget _buildAudioView() {
    return Column(
      children: [
        // Search Audio Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF242F3D),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                const Icon(Icons.search_rounded,
                    color: Color(0xFF7E90A2), size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _audioSearchController,
                    style: const TextStyle(color: Colors.white, fontSize: 14.5),
                    decoration: const InputDecoration(
                      hintText: "Search audio & music",
                      hintStyle: TextStyle(
                        color: Color(0xFF7E90A2),
                        fontSize: 14.5,
                      ),
                      border: InputBorder.none,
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
              ? const Center(
                  child: Text(
                    "No audio files found",
                    style: TextStyle(color: Color(0xFF7E90A2), fontSize: 14),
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
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    "${audio.duration} • ${audio.sizeFormatted}",
                                    style: const TextStyle(
                                      color: Color(0xFF7E90A2),
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.send_rounded,
                                  color: Color(0xFF2AABEE), size: 20),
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
  Widget _buildBottomTabBar() {
    return Container(
      height: 56,
      decoration: const BoxDecoration(
        color: Color(0xFF17212B),
        border: Border(
          top: BorderSide(color: Color(0xFF1C2733), width: 1.0),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildBottomTab(
            index: 0,
            icon: Icons.photo_library_rounded,
            label: "Gallery",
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
            onTap: () {
              setState(() => _activeTabIndex = 1);
              _loadDeviceFilesAsync();
            },
          ),
          _buildBottomTab(
            index: 2,
            icon: Icons.location_on_outlined,
            label: "Location",
            onTap: () {
              _showComingSoon("Location");
            },
          ),
          _buildBottomTab(
            index: 3,
            icon: Icons.live_tv_rounded,
            label: "Watch party",
            hasStarBadge: true,
            onTap: () {
              Navigator.of(context).pop();
              widget.onWatchTogether();
            },
          ),
          _buildBottomTab(
            index: 4,
            icon: Icons.person_outline_rounded,
            label: "Contact",
            onTap: () {
              setState(() => _activeTabIndex = 4);
              _loadDeviceContactsAsync();
            },
          ),
          _buildBottomTab(
            index: 5,
            icon: Icons.headphones_rounded,
            label: "Audio",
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
    bool hasStarBadge = false,
    required VoidCallback onTap,
  }) {
    final isSelected = _activeTabIndex == index;
    final color =
        isSelected ? const Color(0xFF2AABEE) : const Color(0xFF7E90A2);

    return InkWell(
      onTap: onTap,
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

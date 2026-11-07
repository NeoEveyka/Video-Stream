import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../../../services/chat_theme_service.dart';

class ChatAttachmentPickerSheet extends StatefulWidget {
  final VoidCallback onPickGallery;
  final VoidCallback onPickCamera;
  final VoidCallback onPickVideo;
  final VoidCallback onWatchTogether;
  final Function(List<String> paths, String caption, {int? ephemeralViewSeconds})? onSendMediaBatch;
  final Function(String text)? onSendText;
  final Function(double latitude, double longitude, {String? address, String? locationName})? onSendLocation;

  const ChatAttachmentPickerSheet({
    super.key,
    required this.onPickGallery,
    required this.onPickCamera,
    required this.onPickVideo,
    required this.onWatchTogether,
    this.onSendMediaBatch,
    this.onSendText,
    this.onSendLocation,
  });

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onPickGallery,
    required VoidCallback onPickCamera,
    required VoidCallback onPickVideo,
    required VoidCallback onWatchTogether,
    Function(List<String> paths, String caption, {int? ephemeralViewSeconds})? onSendMediaBatch,
    Function(String text)? onSendText,
    Function(double latitude, double longitude, {String? address, String? locationName})? onSendLocation,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => ChatAttachmentPickerSheet(
        onPickGallery: onPickGallery,
        onPickCamera: onPickCamera,
        onPickVideo: onPickVideo,
        onWatchTogether: onWatchTogether,
        onSendMediaBatch: onSendMediaBatch,
        onSendText: onSendText,
        onSendLocation: onSendLocation,
      ),
    );
  }

  /// ⚡ Preload media in the background so opening the sheet has 0ms latency
  static Future<void> preloadMedia() async {
    await _ChatAttachmentPickerSheetState.preloadMedia();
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

  // ⚡ Static in-memory cache for 0ms instant warm-start without jank
  static List<_MediaPreviewItem> _cachedDeviceMediaList = [];
  static bool _isPreloading = false;
  static final Map<String, Uint8List?> _videoThumbnailCache = {};

  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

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

  // 📍 Location State
  Position? _currentPosition;
  String? _currentLocationName;
  String? _currentAddress;
  bool _isFetchingLocation = false;
  String? _locationError;

  // Active Tab: 0: Gallery, 1: File, 2: Location, 3: Watch party, 4: Contact, 5: Audio
  int _activeTabIndex = 0;

  // Smooth in-sheet toast for coming soon / notifications
  String? _inSheetToastMessage;
  Timer? _inSheetToastTimer;

  static Future<void> preloadMedia() async {
    if (_cachedDeviceMediaList.isNotEmpty || _isPreloading) return;
    _isPreloading = true;
    if (Platform.isAndroid) {
      try {
        final dynamic rawMedia = await _mediaChannel
            .invokeMethod('getDeviceMedia', {'limit': 120});
        if (rawMedia is List) {
          final List<_MediaPreviewItem> items = [];
          for (final item in rawMedia) {
            if (item is Map) {
              final path = item['path']?.toString() ?? '';
              final isVideo = item['isVideo'] == true;
              final duration = item['duration']?.toString();
              if (path.isNotEmpty) {
                items.add(_MediaPreviewItem(
                  path: path,
                  isVideo: isVideo,
                  duration: duration,
                ));
              }
            }
          }
          if (items.isNotEmpty) {
            _cachedDeviceMediaList = items;
          }
        }
      } catch (_) {}
    }
    _isPreloading = false;
  }

  @override
  void initState() {
    super.initState();
    _contactSearchController.addListener(_onFilterContacts);
    _audioSearchController.addListener(_onFilterAudio);

    // ⚡ 0ms INSTANT WARM SEED: If already preloaded or previously loaded, use cache immediately
    if (_cachedDeviceMediaList.isNotEmpty) {
      _deviceMediaList = List.from(_cachedDeviceMediaList);
      _hasLoadedMedia = true;
    }

    // Run background refresh AFTER slide animation completes (320ms) so no frames are dropped
    Future.delayed(const Duration(milliseconds: 320), () {
      if (mounted) {
        _loadDeviceMediaAsync();
      }
    });
  }

  @override
  void dispose() {
    _sheetController.dispose();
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
    if (_hasLoadedMedia && _deviceMediaList.isNotEmpty) return;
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

    if (mediaItems.isNotEmpty) {
      _cachedDeviceMediaList = mediaItems;
      if (mounted) {
        setState(() {
          _deviceMediaList = mediaItems;
          _hasLoadedMedia = true;
        });
      }
    }
  }

  Widget _buildVideoTileThumbnail(String path, bool isLight) {
    if (_videoThumbnailCache.containsKey(path)) {
      final bytes = _videoThumbnailCache[path];
      if (bytes != null && bytes.isNotEmpty) {
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        );
      }
      return Container(
        color: isLight ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B),
        child: const Icon(Icons.videocam_rounded, color: Colors.white38, size: 28),
      );
    }

    return FutureBuilder<Uint8List?>(
      future: _fetchNativeVideoThumbnail(path),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes != null && bytes.isNotEmpty) {
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          );
        }
        return Container(
          color: isLight ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B),
          child: const Icon(Icons.videocam_rounded, color: Colors.white38, size: 28),
        );
      },
    );
  }

  static Future<Uint8List?> _fetchNativeVideoThumbnail(String path) async {
    if (_videoThumbnailCache.containsKey(path)) {
      return _videoThumbnailCache[path];
    }
    if (!Platform.isAndroid) return null;
    try {
      final dynamic raw = await _mediaChannel
          .invokeMethod('getVideoThumbnail', {'path': path});
      if (raw is Uint8List) {
        _videoThumbnailCache[path] = raw;
        return raw;
      }
    } catch (_) {}
    _videoThumbnailCache[path] = null;
    return null;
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

  Future<void> _fetchCurrentLocation() async {
    if (_isFetchingLocation) return;
    setState(() {
      _isFetchingLocation = true;
      _locationError = null;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _isFetchingLocation = false;
            _locationError = "Location services (GPS) are turned off. Please enable GPS in device settings.";
          });
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _isFetchingLocation = false;
              _locationError = "Location permission was denied. Please allow location access to share.";
            });
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _isFetchingLocation = false;
            _locationError = "Location permission is permanently denied. Please enable it in device settings.";
          });
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

      String? locName = 'Current Location';
      String? addressStr;

      try {
        final placemarks = await Geocoding().placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        ).timeout(const Duration(seconds: 4));

        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          final parts = <String>[];

          final isPlusCode = p.name != null && p.name!.contains('+');
          final realName = (p.name != null && p.name!.isNotEmpty && !isPlusCode) ? p.name : null;
          final bestLocality = p.subLocality?.isNotEmpty == true
              ? p.subLocality
              : (p.locality?.isNotEmpty == true
                  ? p.locality
                  : (p.thoroughfare?.isNotEmpty == true ? p.thoroughfare : null));

          locName = realName ?? bestLocality ?? p.administrativeArea ?? 'Current Location';

          if (realName != null && realName != p.street) parts.add(realName);
          if (p.street != null && p.street!.isNotEmpty && p.street != realName && !p.street!.contains('+')) {
            parts.add(p.street!);
          }
          if (p.subLocality != null && p.subLocality!.isNotEmpty && p.subLocality != realName) {
            parts.add(p.subLocality!);
          }
          if (p.locality != null && p.locality!.isNotEmpty && !parts.contains(p.locality)) {
            parts.add(p.locality!);
          }
          if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty && !parts.contains(p.administrativeArea)) {
            parts.add(p.administrativeArea!);
          }
          if (p.postalCode != null && p.postalCode!.isNotEmpty) {
            parts.add(p.postalCode!);
          }

          if (parts.isNotEmpty) {
            addressStr = parts.join(', ');
          }
        }
      } catch (e) {
        debugPrint("Geocoding lookup notice: $e");
        addressStr = "${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}";
      }

      if (mounted) {
        setState(() {
          _currentPosition = position;
          _currentLocationName = locName;
          _currentAddress = addressStr ?? "${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}";
          _isFetchingLocation = false;
          _locationError = null;
        });
      }
    } catch (e) {
      debugPrint("Error fetching location: $e");
      if (mounted) {
        setState(() {
          _isFetchingLocation = false;
          _locationError = "Unable to get current GPS location. Please check your signal and try again.";
        });
      }
    }
  }

  void _handleSendLocation() {
    if (_currentPosition == null) return;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop();

    if (widget.onSendLocation != null) {
      widget.onSendLocation!(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        address: _currentAddress,
        locationName: _currentLocationName,
      );
    } else if (widget.onSendText != null) {
      final name = _currentLocationName ?? 'Current Location';
      final addr = _currentAddress ?? '';
      final mapsUrl = 'https://www.google.com/maps/search/?api=1&query=${_currentPosition!.latitude},${_currentPosition!.longitude}';
      widget.onSendText!("📍 $name\n$addr\n$mapsUrl");
    }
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

        return DraggableScrollableSheet(
          controller: _sheetController,
          initialChildSize: isKeyboardOpen ? 0.78 : 0.58,
          minChildSize: 0.35,
          maxChildSize: 0.94,
          snap: true,
          snapSizes: const [0.58, 0.94],
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: isLight ? const Color(0xFFFFFFFF) : currentTheme.podBackground,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isLight ? 0.10 : 0.45),
                    blurRadius: 20,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                bottom: true,
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    Column(
                      children: [
                        // Top Drag Handle Bar (Tappable & Draggable)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (_sheetController.isAttached) {
                              final current = _sheetController.size;
                              if (current > 0.7) {
                                _sheetController.animateTo(
                                  0.58,
                                  duration: const Duration(milliseconds: 250),
                                  curve: Curves.easeOutCubic,
                                );
                              } else {
                                _sheetController.animateTo(
                                  0.94,
                                  duration: const Duration(milliseconds: 250),
                                  curve: Curves.easeOutCubic,
                                );
                              }
                            }
                          },
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Center(
                              child: Container(
                                width: 42,
                                height: 4.5,
                                decoration: BoxDecoration(
                                  color: isLight ? Colors.black26 : Colors.white24,
                                  borderRadius: BorderRadius.circular(2.5),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Selection Header Pill Bar (Shown when media items are selected in Gallery)
                        if (_activeTabIndex == 0 && _selectedPaths.isNotEmpty)
                          _buildSelectionHeader(currentTheme, isLight),

                        // Active Tab Content View
                        Expanded(
                          child: _buildCurrentTabView(currentTheme, isLight, scrollController),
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

  Widget _buildCurrentTabView(
      ChatThemeModel currentTheme, bool isLight, ScrollController scrollController) {
    switch (_activeTabIndex) {
      case 0:
        return _buildGalleryView(currentTheme, isLight, scrollController);
      case 1:
        return _buildFileView(currentTheme, isLight, scrollController);
      case 2:
        return _buildLocationView(currentTheme, isLight, scrollController);
      case 4:
        return _buildContactView(currentTheme, isLight, scrollController);
      case 5:
        return _buildAudioView(currentTheme, isLight, scrollController);
      default:
        return _buildGalleryView(currentTheme, isLight, scrollController);
    }
  }

  // -------------------------------------------------------------
  // TAB 2: LOCATION VIEW (Interactive Live & Current GPS Sharing)
  // -------------------------------------------------------------
  Widget _buildLocationView(ChatThemeModel currentTheme, bool isLight,
      [ScrollController? scrollController]) {
    final bool hasLocation = _currentPosition != null;
    final bool hasError = _locationError != null;

    return Center(
      child: SingleChildScrollView(
        controller: scrollController,
        physics: const ClampingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 1. Glowing Pin / Status Icon Circle
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    hasError
                        ? Colors.redAccent.withValues(alpha: 0.22)
                        : currentTheme.accentColor.withValues(alpha: 0.22),
                    hasError
                        ? Colors.redAccent.withValues(alpha: 0.05)
                        : currentTheme.accentColor.withValues(alpha: 0.05),
                  ],
                ),
                border: Border.all(
                  color: hasError
                      ? Colors.redAccent.withValues(alpha: 0.35)
                      : currentTheme.accentColor.withValues(alpha: 0.35),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: hasError
                        ? Colors.redAccent.withValues(alpha: 0.15)
                        : currentTheme.accentColor.withValues(alpha: 0.15),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: hasError ? Colors.redAccent : currentTheme.accentColor,
                    shape: BoxShape.circle,
                  ),
                  child: _isFetchingLocation
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : Icon(
                          hasError
                              ? Icons.location_off_rounded
                              : Icons.location_on_rounded,
                          size: 30,
                          color: Colors.white,
                        ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 2. Feature Title
            Text(
              "Share Location",
              style: TextStyle(
                color: isLight ? const Color(0xFF0F172A) : Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 6),

            // 3. Status Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4.5),
              decoration: BoxDecoration(
                color: hasError
                    ? Colors.redAccent.withValues(alpha: 0.12)
                    : (hasLocation
                        ? const Color(0xFF10B981).withValues(alpha: 0.14)
                        : currentTheme.accentColor.withValues(alpha: 0.12)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: hasError
                      ? Colors.redAccent.withValues(alpha: 0.3)
                      : (hasLocation
                          ? const Color(0xFF10B981).withValues(alpha: 0.4)
                          : currentTheme.accentColor.withValues(alpha: 0.3)),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    hasError
                        ? Icons.error_outline_rounded
                        : (_isFetchingLocation
                            ? Icons.sensors_rounded
                            : (hasLocation
                                ? Icons.check_circle_rounded
                                : Icons.my_location_rounded)),
                    size: 13,
                    color: hasError
                        ? Colors.redAccent
                        : (hasLocation
                            ? const Color(0xFF10B981)
                            : currentTheme.accentColor),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    hasError
                        ? "GPS Attention Required"
                        : (_isFetchingLocation
                            ? "Acquiring GPS Signal..."
                            : (hasLocation
                                ? "GPS Location Ready"
                                : "Tap to Detect Location")),
                    style: TextStyle(
                      color: hasError
                          ? Colors.redAccent
                          : (hasLocation
                              ? const Color(0xFF10B981)
                              : currentTheme.accentColor),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 4. Content Area (Details Card or Error Notice)
            if (hasError) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isLight
                      ? const Color(0xFFFEF2F2)
                      : const Color(0xFF3B1818).withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      _locationError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isLight ? const Color(0xFFB91C1C) : const Color(0xFFFCA5A5),
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Geolocator.openLocationSettings();
                          },
                          icon: const Icon(Icons.settings_rounded, size: 14),
                          label: const Text("Open GPS Settings", style: TextStyle(fontSize: 12)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: currentTheme.accentColor,
                            side: BorderSide(color: currentTheme.accentColor.withValues(alpha: 0.5)),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _fetchCurrentLocation,
                          icon: const Icon(Icons.refresh_rounded, size: 14),
                          label: const Text("Try Again", style: TextStyle(fontSize: 12)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: currentTheme.accentColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else if (hasLocation) ...[
              // Location Details Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isLight ? const Color(0xFFF8FAFC) : const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isLight ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isLight ? 0.03 : 0.2),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: currentTheme.accentColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.place_rounded,
                            size: 18,
                            color: currentTheme.accentColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _currentLocationName ?? "Current Location",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: isLight ? const Color(0xFF0F172A) : Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _currentAddress ?? "Coordinates detected",
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: isLight ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Lat: ${_currentPosition!.latitude.toStringAsFixed(4)}, Lng: ${_currentPosition!.longitude.toStringAsFixed(4)}",
                          style: TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            color: isLight ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            "±${_currentPosition!.accuracy.round()}m accuracy",
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Primary CTA: Send This Location
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _handleSendLocation,
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text(
                    "Send Current Location",
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: currentTheme.accentColor,
                    foregroundColor: Colors.white,
                    elevation: 3,
                    shadowColor: currentTheme.accentColor.withValues(alpha: 0.4),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
            ] else ...[
              // Prompt to detect
              Text(
                "Share your current GPS location directly with this contact. Tap below to detect your current position.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isLight ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: _fetchCurrentLocation,
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    _isFetchingLocation ? "Locating..." : "Detect My Location",
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: currentTheme.accentColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 14),

            // Secondary Actions Row
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (hasLocation && !_isFetchingLocation) ...[
                  TextButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      _fetchCurrentLocation();
                    },
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 15,
                      color: isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                    ),
                    label: Text(
                      "Refresh GPS",
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text("•", style: TextStyle(color: isLight ? const Color(0xFFCBD5E1) : const Color(0xFF475569))),
                  const SizedBox(width: 8),
                ],
                TextButton.icon(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() => _activeTabIndex = 0);
                  },
                  icon: Icon(
                    Icons.arrow_back_rounded,
                    size: 15,
                    color: isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                  ),
                  label: Text(
                    "Back to Gallery",
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isLight ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // TAB 0: GALLERY VIEW (Zero Lag, Fast GPU Texture Cache)
  // -------------------------------------------------------------
  Widget _buildGalleryView(ChatThemeModel currentTheme, bool isLight,
      [ScrollController? scrollController]) {
    final itemCount =
        1 + (_deviceMediaList.isNotEmpty ? _deviceMediaList.length : 0);

    return GridView.builder(
      controller: scrollController,
      physics: const ClampingScrollPhysics(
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
                _buildVideoTileThumbnail(item.path, isLight),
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
              cacheWidth: 320,
              filterQuality: FilterQuality.low,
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
  Widget _buildFileView(ChatThemeModel currentTheme, bool isLight,
      [ScrollController? scrollController]) {
    return ListView(
      controller: scrollController,
      physics: const ClampingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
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
  Widget _buildContactView(ChatThemeModel currentTheme, bool isLight,
      [ScrollController? scrollController]) {
    if (_allContacts.isEmpty) {
      _initSampleContacts();
    }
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
                  controller: scrollController,
                  physics: const ClampingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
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
  Widget _buildAudioView(ChatThemeModel currentTheme, bool isLight,
      [ScrollController? scrollController]) {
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
                  controller: scrollController,
                  physics: const ClampingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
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
              HapticFeedback.selectionClick();
              setState(() => _activeTabIndex = 2);
              if (_currentPosition == null && !_isFetchingLocation) {
                _fetchCurrentLocation();
              }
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

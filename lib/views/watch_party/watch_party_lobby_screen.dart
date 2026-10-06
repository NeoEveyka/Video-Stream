import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/watch_party_provider.dart';
import '../../utils/constants.dart';
import 'watch_party_room_screen.dart';
import 'widgets/watch_party_lobby_media_picker_sheet.dart';

class WatchPartyLobbyScreen extends StatefulWidget {
  final String? prefillUrl;
  final String? prefillTitle;

  const WatchPartyLobbyScreen({
    super.key,
    this.prefillUrl,
    this.prefillTitle,
  });

  @override
  State<WatchPartyLobbyScreen> createState() => _WatchPartyLobbyScreenState();
}

class _WatchPartyLobbyScreenState extends State<WatchPartyLobbyScreen> {
  int _selectedTabIndex = 0; // 0 = Host, 1 = Join
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  final FocusNode _codeFocusNode = FocusNode();

  String _detectedUrlType = '';
  Color _detectedUrlColor = const Color(0xFF10B981);
  IconData _detectedUrlIcon = Icons.check_circle_rounded;

  // Preset demo streams for quick 1-tap testing
  final List<Map<String, String>> _quickPresets = [
    {
      'title': 'Big Buck Bunny (HLS)',
      'url': 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
      'type': 'HLS Live',
      'icon': '🎬',
    },
    {
      'title': 'Sintel 4K (MP4)',
      'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
      'type': 'Direct MP4',
      'icon': '🍿',
    },
    {
      'title': 'Tears of Steel (MP4)',
      'url': 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
      'type': 'Direct MP4',
      'icon': '🚀',
    },
  ];

  @override
  void initState() {
    super.initState();
    if (widget.prefillUrl != null) {
      _urlController.text = widget.prefillUrl!;
      _titleController.text = widget.prefillTitle ?? '';
      _detectUrlType(widget.prefillUrl!);
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _titleController.dispose();
    _codeController.dispose();
    _codeFocusNode.dispose();
    super.dispose();
  }

  void _detectUrlType(String text) {
    final lower = text.toLowerCase().trim();
    setState(() {
      if (lower.isEmpty) {
        _detectedUrlType = '';
      } else if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
        _detectedUrlType = 'YouTube Stream';
        _detectedUrlColor = const Color(0xFFEF4444);
        _detectedUrlIcon = Icons.play_circle_filled_rounded;
      } else if (lower.contains('.m3u8')) {
        _detectedUrlType = 'HLS Live Stream (.m3u8)';
        _detectedUrlColor = const Color(0xFF10B981);
        _detectedUrlIcon = Icons.live_tv_rounded;
      } else if (lower.contains('.mp4') || lower.contains('.mkv') || lower.contains('.webm')) {
        _detectedUrlType = 'Direct Video File';
        _detectedUrlColor = const Color(0xFF38BDF8);
        _detectedUrlIcon = Icons.video_file_rounded;
      } else if (lower.startsWith('http://') || lower.startsWith('https://')) {
        _detectedUrlType = 'Web Video Stream';
        _detectedUrlColor = const Color(0xFF8B5CF6);
        _detectedUrlIcon = Icons.language_rounded;
      } else {
        _detectedUrlType = 'Custom Stream Link';
        _detectedUrlColor = const Color(0xFFF59E0B);
        _detectedUrlIcon = Icons.link_rounded;
      }
    });
  }

  Future<void> _handleCreateRoom() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      _showToast('Please enter or pick a video URL first!', isError: true);
      return;
    }

    final auth = context.read<AuthProvider>();
    final partyProvider = context.read<WatchPartyProvider>();

    final success = await partyProvider.createRoom(
      hostUser: auth.userModel,
      rawUrl: url,
      customTitle: _titleController.text.trim(),
    );

    if (success && mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const WatchPartyRoomScreen()),
      );
    } else if (mounted) {
      _showToast('Failed to create room. Please check your connection.', isError: true);
    }
  }

  Future<void> _handleJoinRoom() async {
    final code = _codeController.text.trim();
    if (code.length != 6) {
      _showToast('Please enter the complete 6-digit room PIN', isWarning: true);
      return;
    }

    final auth = context.read<AuthProvider>();
    final partyProvider = context.read<WatchPartyProvider>();

    final success = await partyProvider.joinRoom(
      guestUser: auth.userModel,
      roomCode: code,
    );

    if (success && mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const WatchPartyRoomScreen()),
      );
    } else if (mounted) {
      _showToast('Room not found or expired. Check PIN with host!', isError: true);
    }
  }

  void _showToast(String message, {bool isError = false, bool isWarning = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError
            ? const Color(0xFFEF4444)
            : isWarning
                ? const Color(0xFFF59E0B)
                : const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        elevation: 6,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : isWarning
                      ? Icons.warning_amber_rounded
                      : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMediaLibraryPicker() async {
    final selected = await showWatchPartyLobbyMediaPicker(context);
    if (selected != null && mounted) {
      setState(() {
        _urlController.text = selected.url;
        if (selected.title.isNotEmpty) {
          _titleController.text = selected.title;
        }
        _detectUrlType(selected.url);
      });
      _showToast(
        selected.title.isNotEmpty
            ? 'Loaded: ${selected.title}'
            : 'Stream URL loaded from library!',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final partyProvider = context.watch<WatchPartyProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFF090D16),
      appBar: _buildCustomAppBar(),
      body: partyProvider.isLoading
          ? _buildLoadingState()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Structured Hero Banner
                      _buildHeroBanner(),
                      const SizedBox(height: 14),

                      // 2. High-Tech Segmented Tab Switcher
                      _buildSegmentedSwitcher(),
                      const SizedBox(height: 14),

                      // 3. Dynamic Host or Join Form
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: _selectedTabIndex == 0
                            ? KeyedSubtree(
                                key: const ValueKey('host_tab'),
                                child: _buildHostSection(),
                              )
                            : KeyedSubtree(
                                key: const ValueKey('join_tab'),
                                child: _buildJoinSection(),
                              ),
                      ),

                      const SizedBox(height: 18),

                      // 4. How It Works Timeline Guide
                      _buildHowItWorksCard(),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  PreferredSizeWidget _buildCustomAppBar() {
    return AppBar(
      backgroundColor: const Color(0xFF090D16),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      leading: Padding(
        padding: const EdgeInsets.only(left: 14, top: 8, bottom: 8),
        child: InkWell(
          onTap: () => Navigator.of(context).pop(),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B).withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 15,
            ),
          ),
        ),
      ),
      title: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF8B5CF6).withValues(alpha: 0.25),
              const Color(0xFFEC4899).withValues(alpha: 0.2),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF8B5CF6).withValues(alpha: 0.2),
              blurRadius: 10,
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('🎬', style: TextStyle(fontSize: 14)),
            SizedBox(width: 6),
            Text(
              'Watch Party',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 14, top: 8, bottom: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.wifi_tethering_rounded, color: Color(0xFF10B981), size: 13),
                SizedBox(width: 4),
                Text(
                  'P2P Ready',
                  style: TextStyle(
                    color: Color(0xFF10B981),
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF131B2E),
              border: Border.all(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.3),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: const CircularProgressIndicator(
              color: Color(0xFFA78BFA),
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Creating Synchronized Room...',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Initializing WebRTC audio & live video signaling',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // 1. Sleek Hero Feature Banner Card
  Widget _buildHeroBanner() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF1E1B4B).withValues(alpha: 0.85),
            const Color(0xFF0F172A).withValues(alpha: 0.95),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF8B5CF6).withValues(alpha: 0.3),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8B5CF6).withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                      blurRadius: 6,
                    ),
                  ],
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 16),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stream Together In Perfect Sync',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Zero-lag multi-user playback & low-latency voice audio',
                      style: TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 3 Feature Badges Row
          Row(
            children: [
              _buildHeroFeatureChip(
                icon: Icons.bolt_rounded,
                label: '100% Synced',
                color: const Color(0xFF10B981),
              ),
              const SizedBox(width: 6),
              _buildHeroFeatureChip(
                icon: Icons.phone_in_talk_rounded,
                label: 'Voice Chat',
                color: const Color(0xFF38BDF8),
              ),
              const SizedBox(width: 6),
              _buildHeroFeatureChip(
                icon: Icons.chat_bubble_rounded,
                label: 'Live Chat',
                color: const Color(0xFFEC4899),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroFeatureChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 12),
            const SizedBox(width: 4),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 2. High-Tech Segmented Tab Switcher
  Widget _buildSegmentedSwitcher() {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: const Color(0xFF131B2E),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          Expanded(
            child: _buildSegmentButton(
              title: "Host Party 👑",
              icon: Icons.add_to_queue_rounded,
              isSelected: _selectedTabIndex == 0,
              onTap: () => setState(() => _selectedTabIndex = 0),
            ),
          ),
          Expanded(
            child: _buildSegmentButton(
              title: "Join Room 🎟️",
              icon: Icons.key_rounded,
              isSelected: _selectedTabIndex == 1,
              onTap: () => setState(() => _selectedTabIndex = 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentButton({
    required String title,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.translucent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          borderRadius: BorderRadius.circular(21),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF94A3B8),
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 3A. Host Party Section
  Widget _buildHostSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF131B2E).withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title + Pick From Library (Responsive layout to avoid overflow)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Left: Title indicator & label
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 3,
                      height: 14,
                      decoration: BoxDecoration(
                        color: const Color(0xFF8B5CF6),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Flexible(
                      child: Text(
                        'STREAM SOURCE',
                        style: TextStyle(
                          color: Color(0xFF94A3B8),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'Req',
                        style: TextStyle(
                          color: Color(0xFFF87171),
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 6),

              // Right: Pick from Library Button
              InkWell(
                onTap: _openMediaLibraryPicker,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                        const Color(0xFF6366F1).withValues(alpha: 0.25),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.video_library_rounded, size: 12, color: Color(0xFFA78BFA)),
                      SizedBox(width: 4),
                      Text(
                        'Pick Library',
                        style: TextStyle(
                          color: Color(0xFFA78BFA),
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // URL Input Box
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0B0F19),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _detectedUrlType.isNotEmpty
                    ? _detectedUrlColor.withValues(alpha: 0.5)
                    : const Color(0xFF1E293B),
                width: 1.1,
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.link_rounded,
                    color: _detectedUrlType.isNotEmpty
                        ? _detectedUrlColor
                        : const Color(0xFFA78BFA),
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _urlController,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    onChanged: _detectUrlType,
                    decoration: InputDecoration(
                      hintText: 'Paste YouTube, MP4, HLS (.m3u8)...',
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.35),
                        fontSize: 12,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
                if (_urlController.text.isNotEmpty)
                  IconButton(
                    icon: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.clear_rounded, color: Colors.white70, size: 13),
                    ),
                    onPressed: () {
                      _urlController.clear();
                      _detectUrlType('');
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.content_paste_rounded, color: Color(0xFFA78BFA), size: 16),
                  tooltip: 'Paste from clipboard',
                  onPressed: () async {
                    final data = await Clipboard.getData('text/plain');
                    if (data != null && data.text != null) {
                      _urlController.text = data.text!.trim();
                      _detectUrlType(_urlController.text);
                    }
                  },
                ),
              ],
            ),
          ),

          // Detected URL Type Pill
          if (_detectedUrlType.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: _detectedUrlColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _detectedUrlColor.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(_detectedUrlIcon, color: _detectedUrlColor, size: 12),
                      const SizedBox(width: 5),
                      Text(
                        'Format: $_detectedUrlType',
                        style: TextStyle(
                          color: _detectedUrlColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],

          // Quick Presets Chip List
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Quick Presets:',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: _quickPresets.map((preset) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _urlController.text = preset['url']!;
                        _titleController.text = preset['title']!;
                        _detectUrlType(_urlController.text);
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0B0F19),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1E293B)),
                      ),
                      child: Row(
                        children: [
                          Text(preset['icon']!, style: const TextStyle(fontSize: 11)),
                          const SizedBox(width: 5),
                          Text(
                            preset['title']!,
                            style: const TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 14),

          // Custom Title Input Box
          Row(
            children: [
              Container(
                width: 3,
                height: 14,
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'ROOM TITLE',
                style: TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Text(
                  'Opt',
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0B0F19),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF1E293B), width: 1.1),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.title_rounded,
                    color: Color(0xFF38BDF8),
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _titleController,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'e.g. Anime Night 🍿 or Marvel Marathon 🦸‍♂️',
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.35),
                        fontSize: 12,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Primary Host Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _handleCreateRoom,
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 6,
                shadowColor: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
              ),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFF3B82F6)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.play_circle_filled_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Create Room & Invite Friend',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 3B. Join Room Section with Segmented PIN Box
  Widget _buildJoinSection() {
    final code = _codeController.text;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF131B2E).withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 3,
                height: 14,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'ENTER 6-DIGIT ROOM PIN',
                style: TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Ask the room host for their 6-digit access PIN.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 16),

          // Segmented 6-Digit PIN Display (Fully Responsive Width)
          GestureDetector(
            onTap: () {
              FocusScope.of(context).requestFocus(_codeFocusNode);
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Hidden native textfield to capture input
                Opacity(
                  opacity: 0.0,
                  child: SizedBox(
                    height: 50,
                    child: TextField(
                      controller: _codeController,
                      focusNode: _codeFocusNode,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (val) {
                        setState(() {});
                        if (val.length == 6) {
                          _handleJoinRoom();
                        }
                      },
                    ),
                  ),
                ),

                // Responsive 6 PIN Boxes
                LayoutBuilder(
                  builder: (context, constraints) {
                    final boxWidth = ((constraints.maxWidth - 40) / 6).clamp(38.0, 52.0);

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(6, (index) {
                        final isFilled = index < code.length;
                        final isFocused = index == code.length && _codeFocusNode.hasFocus;
                        final char = isFilled ? code[index] : '';

                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: boxWidth,
                          height: 50,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0B0F19),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isFocused
                                  ? const Color(0xFF8B5CF6)
                                  : isFilled
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF1E293B),
                              width: isFocused || isFilled ? 1.6 : 1.1,
                            ),
                            boxShadow: isFocused
                                ? [
                                    BoxShadow(
                                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.3),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            char.isNotEmpty ? char : (isFocused ? '|' : '•'),
                            style: TextStyle(
                              color: char.isNotEmpty
                                  ? Colors.white
                                  : isFocused
                                      ? const Color(0xFF8B5CF6)
                                      : Colors.white24,
                              fontSize: char.isNotEmpty ? 20 : 16,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Quick Paste PIN Button
          Center(
            child: InkWell(
              onTap: () async {
                final data = await Clipboard.getData('text/plain');
                if (data != null && data.text != null) {
                  final clean = data.text!.replaceAll(RegExp(r'\D'), '');
                  if (clean.isNotEmpty) {
                    final pin = clean.length >= 6 ? clean.substring(0, 6) : clean;
                    setState(() {
                      _codeController.text = pin;
                    });
                    if (pin.length == 6) {
                      _handleJoinRoom();
                    }
                  }
                }
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.content_paste_rounded, color: Color(0xFFA78BFA), size: 13),
                    SizedBox(width: 5),
                    Text(
                      'Paste PIN from Clipboard',
                      style: TextStyle(
                        color: Color(0xFFA78BFA),
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 18),

          // Primary Join Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _handleJoinRoom,
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 6,
                shadowColor: const Color(0xFF10B981).withValues(alpha: 0.35),
              ),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF10B981), Color(0xFF059669)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.login_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 7),
                      Text(
                        'Join Watch Party 🚀',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 4. Structured How It Works Timeline Guide
  Widget _buildHowItWorksCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101726).withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Text('💡', style: TextStyle(fontSize: 15)),
              SizedBox(width: 6),
              Text(
                'HOW WATCH PARTY WORKS',
                style: TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildStructuredStepRow(
            stepNum: '01',
            title: 'Create or Join Room',
            subtitle: 'Host pastes any stream link or selects from library, or guest enters PIN.',
            color: const Color(0xFF8B5CF6),
          ),
          const SizedBox(height: 10),
          _buildStructuredStepRow(
            stepNum: '02',
            title: 'Auto-Synchronized Stream',
            subtitle: 'Play, pause, seek, and buffer events stay 100% in sync for everyone.',
            color: const Color(0xFF38BDF8),
          ),
          const SizedBox(height: 10),
          _buildStructuredStepRow(
            stepNum: '03',
            title: 'HD Voice & Live Reactions',
            subtitle: 'Talk in real-time with WebRTC P2P audio and share instant emoji vibes.',
            color: const Color(0xFF10B981),
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildStructuredStepRow({
    required String stepNum,
    required String title,
    required String subtitle,
    required Color color,
    bool isLast = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.15),
                border: Border.all(color: color.withValues(alpha: 0.5), width: 1.2),
              ),
              child: Center(
                child: Text(
                  stepNum,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            if (!isLast) ...[
              Container(
                width: 1.2,
                height: 14,
                margin: const EdgeInsets.symmetric(vertical: 2),
                color: color.withValues(alpha: 0.25),
              ),
            ],
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

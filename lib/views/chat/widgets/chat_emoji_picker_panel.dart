import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/sticker_pack_model.dart';
import '../../../services/sticker_service.dart';
import '../../../utils/constants.dart';

class ChatEmojiPickerPanel extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback? onEmojiSelected;
  final Function(StickerMediaModel sticker)? onStickerSelected;
  final Function(GifItemModel gif)? onGifSelected;

  const ChatEmojiPickerPanel({
    super.key,
    required this.controller,
    this.onEmojiSelected,
    this.onStickerSelected,
    this.onGifSelected,
  });

  @override
  State<ChatEmojiPickerPanel> createState() => _ChatEmojiPickerPanelState();
}

class _ChatEmojiPickerPanelState extends State<ChatEmojiPickerPanel> {
  static const String _keyRecentEmojis = 'chat_recent_emojis_list';
  static List<String> _cachedRecentEmojis = [];

  int _selectedCategoryIndex = 0; // Default to Recent (WhatsApp/Telegram standard)
  int _bottomTabIndex = 0; // 0: Emoji, 1: GIFs, 2: Stickers
  int _selectedStickerPackIndex = 0;
  String _selectedGifCategory = 'All';
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _gifSearchController = TextEditingController();
  String _searchQuery = '';
  final String _gifSearchQuery = '';

  static const List<Map<String, dynamic>> _categories = [
    {
      'icon': Icons.access_time_rounded,
      'name': 'Recent',
      'emojis': [
        '😂', '😘', '❤️', '😍', '😊', '🥰', '👍', '😋',
        '😔', '😁', '😭', '💋', '😏', '😳', '😜', '🙈',
        '😉', '😃', '😢', '😝', '😱', '😡', '😎', '😞',
        '😅', '😚', '🥺', '🥳', '🔥', '🎉', '💯', '✨',
      ]
    },
    {
      'icon': Icons.sentiment_satisfied_alt_rounded,
      'name': 'Smileys',
      'emojis': [
        '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣',
        '🥲', '🥹', '☺️', '😊', '😇', '🙂', '🙃', '😉',
        '😌', '😍', '🥰', '😘', '😗', '😙', '😚', '😋',
        '😛', '😝', '😜', '🤪', '🤨', '🧐', '🤓', '😎',
        '🥸', '🤩', '🥳', '😏', '😒', '😞', '😔', '😟',
        '😕', '🙁', '☹️', '😣', '😖', '😫', '😩', '🥺',
        '😢', '😭', '😮‍💨', '😤', '😠', '😡', '🤬', '🤯',
        '😳', '🥵', '🥶', '😱', '😨', '😰', '😥', '😓',
      ]
    },
    {
      'icon': Icons.pets_rounded,
      'name': 'Animals',
      'emojis': [
        '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼',
        '🐻‍❄️', '🐨', '🐯', '🦁', '🐮', '🐷', '🐸', '🐵',
        '🐔', '🐧', '🐦', '🐤', '🦆', '🦅', '🦉', '🦇',
        '🐺', '🐗', '🐴', '🦄', '🐝', '🪱', '🐛', '🦋',
        '🐌', '🐞', '🐜', '🪰', '🪲', '🪳', '🦟', '🦗',
        '🕷️', '🦂', '🐢', '🐍', '🦎', '🦖', '🦕', '🐙',
      ]
    },
    {
      'icon': Icons.fastfood_rounded,
      'name': 'Food',
      'emojis': [
        '🍏', '🍎', '🍐', '🍊', '🍋', '🍌', '🍉', '🍇',
        '🍓', '🫐', '🍈', '🍒', '🍑', '🥭', '🍍', '🥥',
        '🥝', '🍅', '🍆', '🥑', '🥦', '🥬', '🥒', '🌶️',
        '🌽', '🥕', '🫒', '🧄', '🧅', '🥔', '🍠', '🥐',
        '🥯', '🍞', '🥖', '🥨', '🧀', '🥚', '🍳', '🧈',
        '🥞', '🧇', '🥓', '🥩', '🍗', '🍖', '🦴', '🌭',
        '🍔', '🍟', '🍕', '🫓', '🥪', '🥙', '🧆', '🌮',
        '🌯', '🫔', '🥗', '🥘', '🫕', '🍲', '🫗', '🍿',
      ]
    },
    {
      'icon': Icons.sports_soccer_rounded,
      'name': 'Activities',
      'emojis': [
        '⚽', '🏀', '🏈', '⚾', '🥎', '🎾', '🏐', '🏉',
        '🥏', '🎱', '🪀', '🏓', '🏸', '🏒', '🏑', '🥍',
        '🏏', '🪃', '🥅', '⛳', '🪁', '🏹', '🎣', '🤿',
        '🥊', '🥋', '🎽', '🛹', '🛼', '🛷', '⛸️', '🥌',
        '🎿', '⛷️', '🏂', '🪂', '🏋️', '🤼', '🤸', '🤺',
      ]
    },
    {
      'icon': Icons.directions_car_rounded,
      'name': 'Travel',
      'emojis': [
        '🚗', '🚕', '🚙', '🚌', '🚎', '🏎️', '🚓', '🚑',
        '🚒', '🚐', '🛻', '🚚', '🚛', '🚜', '🛵', '🏍️',
        '🛺', '🚲', '🛴', '🚏', '🛣️', '🛤️', '⛽', '🛞',
        '🚨', '🚥', '🚦', '🛑', '🚧', '⚓', '⛵', '🛶',
        '🚤', '🛳️', '⛴️', '🛥️', '🚢', '✈️', '🛫', '🛬',
        '🪂', '💺', '🚁', '🚟', '🚠', '🚡', '🛰️', '🚀',
      ]
    },
    {
      'icon': Icons.lightbulb_outline_rounded,
      'name': 'Objects',
      'emojis': [
        '💡', '🔦', '🏮', '🪔', '📱', '📲', '💻', '⌨️',
        '🖥️', '🖨️', '🖱️', '🕹️', '🗜️', '💽', '💾', '💿',
        '📀', '📼', '📷', '📸', '📹', '🎥', '📽️', '🎞️',
        '📞', '☎️', '📟', '📠', '📺', '📻', '🎙️', '🎚️',
        '🎛️', '⏱️', '⏲️', '⏰', '🕰️', '⌛', '⏳', '📡',
      ]
    },
    {
      'icon': Icons.favorite_rounded,
      'name': 'Symbols',
      'emojis': [
        '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍',
        '🤎', '💔', '❣️', '💕', '💞', '💓', '💗', '💖',
        '💘', '💝', '💟', '☮️', '✝️', '☪️', '🕉️', '☸️',
        '✡️', '🔯', '🕎', '☯️', '☦️', '🛐', '⛎', '♈',
        '♉', '♊', '♋', '♌', '♍', '♎', '♏', '♐',
        '♑', '♒', '♓', '🆔', '⚛️', '🉑', '☢️', '☣️',
      ]
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadRecentEmojis();
  }

  Future<void> _loadRecentEmojis() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final list = sp.getStringList(_keyRecentEmojis);
      if (list != null && list.isNotEmpty) {
        if (mounted) {
          setState(() {
            _cachedRecentEmojis = List.from(list);
          });
        } else {
          _cachedRecentEmojis = List.from(list);
        }
      } else if (_cachedRecentEmojis.isEmpty) {
        // Pre-populate with default popular emojis if no recent history exists yet
        _cachedRecentEmojis = [
          '😂', '❤️', '😍', '😊', '🥰', '👍', '🔥', '✨',
          '😭', '🥺', '🙏', '🎉', '💯', '😘', '😁', '😎',
          '👏', '🤣', '💖', '🙌', '😉', '😋', '🥳', '👀',
          '🔥', '🤤', '😴', '🙄', '🤔', '💪', '🌸', '☕',
        ];
        if (mounted) {
          setState(() {});
        }
      }
    } catch (_) {}
  }

  void _recordRecentEmoji(String emoji) {
    if (emoji.trim().isEmpty) return;
    _cachedRecentEmojis.remove(emoji);
    _cachedRecentEmojis.insert(0, emoji);
    if (_cachedRecentEmojis.length > 40) {
      _cachedRecentEmojis.removeRange(40, _cachedRecentEmojis.length);
    }
    if (_selectedCategoryIndex == 0 && mounted) {
      setState(() {});
    }
    unawaited(Future(() async {
      try {
        final sp = await SharedPreferences.getInstance();
        await sp.setStringList(_keyRecentEmojis, _cachedRecentEmojis);
      } catch (_) {}
    }));
  }

  @override
  void dispose() {
    _searchController.dispose();
    _gifSearchController.dispose();
    super.dispose();
  }

  void _insertEmoji(String emoji) {
    HapticFeedback.lightImpact();
    _recordRecentEmoji(emoji);
    final text = widget.controller.text;
    final selection = widget.controller.selection;

    if (selection.start >= 0 && selection.end >= 0) {
      final newText = text.replaceRange(selection.start, selection.end, emoji);
      widget.controller.value = TextEditingValue(
        text: newText,
        selection:
            TextSelection.collapsed(offset: selection.start + emoji.length),
      );
    } else {
      widget.controller.text = text + emoji;
      widget.controller.selection =
          TextSelection.collapsed(offset: widget.controller.text.length);
    }

    widget.onEmojiSelected?.call();
  }

  void _backspace() {
    HapticFeedback.lightImpact();
    final text = widget.controller.text;
    final selection = widget.controller.selection;

    if (text.isEmpty) return;

    if (selection.start > 0) {
      final runes = text.runes.toList();
      runes.removeLast();
      final newText = String.fromCharCodes(runes);
      widget.controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      );
    } else if (text.isNotEmpty) {
      final runes = text.runes.toList();
      runes.removeLast();
      final newText = String.fromCharCodes(runes);
      widget.controller.text = newText;
      widget.controller.selection =
          TextSelection.collapsed(offset: newText.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 310,
      decoration: const BoxDecoration(
        color: Color(0xFF131A24),
        border: Border(
          top: BorderSide(color: Color(0xFF1C2733), width: 1.0),
        ),
      ),
      child: Column(
        children: [
          // 1. Top Category Bar (For Emojis)
          if (_bottomTabIndex == 0) _buildCategoryIconsBar(),

          // 2. Search Bar (For Emojis)
          if (_bottomTabIndex == 0) _buildSearchBar(),

          // 3. Main Content Grid (Emoji / GIFs / Stickers)
          Expanded(
            child: _bottomTabIndex == 0
                ? _buildEmojiGrid()
                : (_bottomTabIndex == 1
                    ? _buildGifsView()
                    : _buildStickersView()),
          ),

          // 4. Bottom Tab Bar: [Emoji] [GIFs] [Stickers] + Backspace button
          _buildBottomNavBar(),
        ],
      ),
    );
  }

  // ── 1. EMOJIS VIEW ─────────────────────────────────────────────────────────

  Widget _buildCategoryIconsBar() {
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        color: Color(0xFF17212B),
        border: Border(bottom: BorderSide(color: Color(0xFF1F2B38), width: 0.8)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: List.generate(_categories.length, (idx) {
            final isSelected = _selectedCategoryIndex == idx;
            return IconButton(
              icon: Icon(
                _categories[idx]['icon'] as IconData,
                size: 20,
                color: isSelected
                    ? const Color(0xFF2AABEE)
                    : const Color(0xFF7E90A2),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              constraints: const BoxConstraints(minWidth: 38, minHeight: 36),
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectedCategoryIndex = idx;
                  _searchQuery = '';
                  _searchController.clear();
                });
              },
            );
          }),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 38,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2938),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, color: Color(0xFF7E90A2), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: const InputDecoration(
                hintText: "Search emojis...",
                hintStyle: TextStyle(color: Color(0xFF7E90A2), fontSize: 13),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (val) {
                setState(() {
                  _searchQuery = val.trim().toLowerCase();
                });
              },
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
              child: const Icon(Icons.clear_rounded,
                  color: Color(0xFF7E90A2), size: 16),
            ),
        ],
      ),
    );
  }

  Widget _buildEmojiGrid() {
    List<String> emojisToShow = [];

    if (_searchQuery.isNotEmpty) {
      for (final cat in _categories) {
        final list = cat['emojis'] as List<String>;
        emojisToShow.addAll(list);
      }
      emojisToShow.addAll(_cachedRecentEmojis);
      emojisToShow = emojisToShow.toSet().toList();
    } else if (_selectedCategoryIndex == 0) {
      emojisToShow = _cachedRecentEmojis.isNotEmpty
          ? _cachedRecentEmojis
          : (_categories[0]['emojis'] as List<String>);
    } else {
      emojisToShow =
          _categories[_selectedCategoryIndex]['emojis'] as List<String>;
    }

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
        childAspectRatio: 1.0,
      ),
      itemCount: emojisToShow.length,
      itemBuilder: (ctx, i) {
        final emoji = emojisToShow[i];
        return InkWell(
          onTap: () => _insertEmoji(emoji),
          borderRadius: BorderRadius.circular(8),
          child: Center(
            child: Text(
              emoji,
              style: const TextStyle(fontSize: 26),
            ),
          ),
        );
      },
    );
  }

  // ── 2. STICKERS VIEW (Loaded from Admin Cloudflare D1) ─────────────────────

  Widget _buildStickersView() {
    return ValueListenableBuilder<List<StickerPackModel>>(
      valueListenable: StickerService.instance.stickerPacksNotifier,
      builder: (context, packs, _) {
        if (packs.isEmpty) {
          return _buildEmptyState(
            icon: Icons.sticky_note_2_rounded,
            title: "No Stickers Yet",
            subtitle: "Stickers uploaded by Admin will appear here.",
          );
        }

        if (_selectedStickerPackIndex >= packs.length) {
          _selectedStickerPackIndex = 0;
        }

        final activePack = packs[_selectedStickerPackIndex];

        return Column(
          children: [
            // Sticker Pack Selector Bar (WhatsApp style pack icons)
            Container(
              height: 42,
              decoration: const BoxDecoration(
                color: Color(0xFF17212B),
                border: Border(
                    bottom: BorderSide(color: Color(0xFF1F2B38), width: 0.8)),
              ),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                itemCount: packs.length,
                itemBuilder: (ctx, pIdx) {
                  final pack = packs[pIdx];
                  final isSelected = _selectedStickerPackIndex == pIdx;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _selectedStickerPackIndex = pIdx;
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF242F3D)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF2AABEE)
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (pack.iconUrl.isNotEmpty)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: pack.iconUrl.startsWith('assets/')
                                  ? Image.asset(
                                      pack.iconUrl,
                                      width: 22,
                                      height: 22,
                                      fit: BoxFit.contain,
                                      errorBuilder: (context, error, stackTrace) =>
                                          const Icon(Icons.sticky_note_2_rounded,
                                              size: 16, color: Colors.white54),
                                    )
                                  : CachedNetworkImage(
                                      imageUrl: pack.iconUrl,
                                      width: 22,
                                      height: 22,
                                      fit: BoxFit.contain,
                                      errorWidget: (context, url, error) =>
                                          const Icon(Icons.sticky_note_2_rounded,
                                              size: 16, color: Colors.white54),
                                    ),
                            )
                          else
                            const Icon(Icons.sticky_note_2_rounded,
                                size: 16, color: Colors.white54),
                          const SizedBox(width: 6),
                          Text(
                            pack.name,
                            style: TextStyle(
                              color: isSelected ? Colors.white : Colors.white60,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              fontSize: 12,
                            ),
                          ),
                          if (pack.isAnimated) ...[
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEC4899)
                                    .withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                "GIF",
                                style: TextStyle(
                                    color: Color(0xFFEC4899),
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // Active Pack Stickers Grid
            Expanded(
              child: activePack.stickers.isEmpty
                  ? const Center(
                      child: Text(
                        "This pack has no stickers yet.",
                        style: TextStyle(color: Colors.white54, fontSize: 13),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(10),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.0,
                      ),
                      itemCount: activePack.stickers.length,
                      itemBuilder: (ctx, sIdx) {
                        final stk = activePack.stickers[sIdx];
                        return InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            widget.onStickerSelected?.call(stk);
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E2938),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.05)),
                            ),
                            padding: const EdgeInsets.all(6),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: stk.url.startsWith('assets/')
                                  ? Image.asset(
                                      stk.url,
                                      fit: BoxFit.contain,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              const Center(
                                        child: Icon(Icons.broken_image_rounded,
                                            color: Colors.white38, size: 24),
                                      ),
                                    )
                                  : CachedNetworkImage(
                                      imageUrl: stk.url,
                                      fit: BoxFit.contain,
                                      placeholder: (context, url) =>
                                          const Center(
                                        child: SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white38),
                                        ),
                                      ),
                                      errorWidget: (context, url, error) =>
                                          const Center(
                                        child: Icon(Icons.broken_image_rounded,
                                            color: Colors.white38, size: 24),
                                      ),
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  // ── 3. GIFS VIEW (Loaded from Admin Cloudflare D1) ─────────────────────────

  Widget _buildGifsView() {
    return ValueListenableBuilder<List<GifItemModel>>(
      valueListenable: StickerService.instance.gifsNotifier,
      builder: (context, gifs, _) {
        if (gifs.isEmpty) {
          return _buildEmptyState(
            icon: Icons.gif_box_rounded,
            title: "No GIFs Yet",
            subtitle: "GIFs uploaded by Admin will appear here.",
          );
        }

        final categories = {'All', ...gifs.map((g) => g.category)};
        final filtered = gifs.where((g) {
          final matchesCategory = _selectedGifCategory == 'All' ||
              g.category.toLowerCase() == _selectedGifCategory.toLowerCase();
          final matchesQuery = _gifSearchQuery.isEmpty ||
              g.title.toLowerCase().contains(_gifSearchQuery) ||
              g.category.toLowerCase().contains(_gifSearchQuery);
          return matchesCategory && matchesQuery;
        }).toList();

        return Column(
          children: [
            // GIF Category Tags
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: categories.map((cat) {
                  final isSelected = _selectedGifCategory == cat;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedGifCategory = cat);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary
                            : const Color(0xFF1E2938),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: isSelected
                                ? Colors.transparent
                                : Colors.white10),
                      ),
                      child: Center(
                        child: Text(
                          cat,
                          style: TextStyle(
                            color: isSelected ? Colors.white : Colors.white70,
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

            // GIFs Grid
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        "No GIFs found matching search.",
                        style: TextStyle(color: Colors.white54, fontSize: 13),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(8),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 1.4,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final gif = filtered[i];
                        return InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            widget.onGifSelected?.call(gif);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E2938),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.08)),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CachedNetworkImage(
                                    imageUrl: gif.url,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) => const Center(
                                      child: SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white38),
                                      ),
                                    ),
                                    errorWidget: (context, url, error) => const Center(
                                      child: Icon(Icons.broken_image_rounded,
                                          color: Colors.white38),
                                    ),
                                  ),
                                  if (gif.title.isNotEmpty)
                                    Positioned(
                                      bottom: 0,
                                      left: 0,
                                      right: 0,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Colors.transparent,
                                              Colors.black
                                                  .withValues(alpha: 0.75),
                                            ],
                                          ),
                                        ),
                                        child: Text(
                                          gif.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  // ── 4. BOTTOM BAR & HELPERS ───────────────────────────────────────────────

  Widget _buildBottomNavBar() {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        color: Color(0xFF10161E),
        border: Border(top: BorderSide(color: Color(0xFF1C2733), width: 1.0)),
      ),
      child: Row(
        children: [
          // Emoji Tab
          _buildPillTab(
            index: 0,
            label: "Emoji",
            icon: Icons.sentiment_satisfied_alt_rounded,
          ),
          const SizedBox(width: 8),

          // GIFs Tab
          _buildPillTab(
            index: 1,
            label: "GIFs",
            icon: Icons.gif_box_rounded,
          ),
          const SizedBox(width: 8),

          // Stickers Tab
          _buildPillTab(
            index: 2,
            label: "Stickers",
            icon: Icons.sticky_note_2_rounded,
          ),

          const Spacer(),

          // Backspace Delete Button
          IconButton(
            icon: const Icon(
              Icons.backspace_outlined,
              color: Color(0xFF7E90A2),
              size: 21,
            ),
            onPressed: _backspace,
          ),
        ],
      ),
    );
  }

  Widget _buildPillTab({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final isSelected = _bottomTabIndex == index;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _bottomTabIndex = index;
        });
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF242F3D) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? const Color(0xFF2AABEE)
                  : const Color(0xFF7E90A2),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF7E90A2),
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E2938),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white10),
              ),
              child: Icon(icon, color: Colors.white38, size: 36),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

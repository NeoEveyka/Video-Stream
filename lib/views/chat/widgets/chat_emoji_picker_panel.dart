import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ChatEmojiPickerPanel extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback? onEmojiSelected;

  const ChatEmojiPickerPanel({
    super.key,
    required this.controller,
    this.onEmojiSelected,
  });

  @override
  State<ChatEmojiPickerPanel> createState() => _ChatEmojiPickerPanelState();
}

class _ChatEmojiPickerPanelState extends State<ChatEmojiPickerPanel> {
  int _selectedCategoryIndex = 1; // Default to Smileys
  int _bottomTabIndex = 0; // 0: Emoji, 1: GIFs, 2: Stickers
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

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

  static const List<Map<String, String>> _stickers = [
    {'name': 'Love', 'emoji': '❤️'},
    {'name': 'Laugh', 'emoji': '😂'},
    {'name': 'Party', 'emoji': '🎉'},
    {'name': 'Fire', 'emoji': '🔥'},
    {'name': 'Cool', 'emoji': '😎'},
    {'name': 'Kiss', 'emoji': '😘'},
    {'name': 'Cinema', 'emoji': '🍿'},
    {'name': 'TV', 'emoji': '📺'},
    {'name': 'Music', 'emoji': '🎵'},
    {'name': 'Cry', 'emoji': '😭'},
    {'name': 'Hug', 'emoji': '🫂'},
    {'name': 'Crown', 'emoji': '👑'},
  ];

  static const List<String> _gifTags = [
    'Trending', 'Happy', 'Sad', 'Love', 'Party', 'Dance', 'Movie', 'Cat', 'Dog', 'Laugh'
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _insertEmoji(String emoji) {
    HapticFeedback.lightImpact();
    final text = widget.controller.text;
    final selection = widget.controller.selection;

    if (selection.start >= 0 && selection.end >= 0) {
      final newText = text.replaceRange(selection.start, selection.end, emoji);
      widget.controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: selection.start + emoji.length),
      );
    } else {
      widget.controller.text = text + emoji;
      widget.controller.selection = TextSelection.collapsed(offset: widget.controller.text.length);
    }

    widget.onEmojiSelected?.call();
  }

  void _backspace() {
    HapticFeedback.lightImpact();
    final text = widget.controller.text;
    final selection = widget.controller.selection;

    if (text.isEmpty) return;

    if (selection.start > 0) {
      // Handle surrogate pairs (such as emojis which take 2 runes)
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
      widget.controller.selection = TextSelection.collapsed(offset: newText.length);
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
          // 1. Top Category Bar (Recent, Smileys, Animals, Food, etc.)
          if (_bottomTabIndex == 0) _buildCategoryIconsBar(),

          // 2. Search Bar
          if (_bottomTabIndex == 0) _buildSearchBar(),

          // 3. Main Content Grid (Emoji / GIFs / Stickers)
          Expanded(
            child: _bottomTabIndex == 0
                ? _buildEmojiGrid()
                : (_bottomTabIndex == 1 ? _buildGifsView() : _buildStickersView()),
          ),

          // 4. Bottom Tab Bar: [Emoji] [GIFs] [Stickers] + Backspace button
          _buildBottomNavBar(),
        ],
      ),
    );
  }

  Widget _buildCategoryIconsBar() {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF17212B),
        border: Border(bottom: BorderSide(color: Color(0xFF1F2B38), width: 0.8)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(_categories.length, (idx) {
          final isSelected = _selectedCategoryIndex == idx;
          return IconButton(
            icon: Icon(
              _categories[idx]['icon'] as IconData,
              size: 21,
              color: isSelected ? const Color(0xFF2AABEE) : const Color(0xFF7E90A2),
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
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
                hintText: "Search",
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
                setState(() {
                  _searchQuery = '';
                  _searchController.clear();
                });
              },
              child: const Icon(Icons.cancel_rounded,
                  color: Color(0xFF7E90A2), size: 16),
            ),
        ],
      ),
    );
  }

  Widget _buildEmojiGrid() {
    List<String> emojisToShow;
    if (_searchQuery.isNotEmpty) {
      // Search across all categories
      final all = <String>[];
      for (final cat in _categories) {
        all.addAll(List<String>.from(cat['emojis']));
      }
      emojisToShow = all.toSet().toList();
    } else {
      emojisToShow = List<String>.from(_categories[_selectedCategoryIndex]['emojis']);
    }

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 1.0,
      ),
      itemCount: emojisToShow.length,
      itemBuilder: (ctx, idx) {
        final emoji = emojisToShow[idx];
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _insertEmoji(emoji),
            child: Center(
              child: Text(
                emoji,
                style: const TextStyle(fontSize: 26),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGifsView() {
    return Column(
      children: [
        // GIF category tags
        SizedBox(
          height: 38,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: _gifTags.length,
            itemBuilder: (ctx, i) {
              return Container(
                margin: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2938),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Center(
                  child: Text(
                    _gifTags[i],
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w500),
                  ),
                ),
              );
            },
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.4,
            ),
            itemCount: 6,
            itemBuilder: (ctx, i) {
              final tags = ['Party Time! 🎬', 'Watching Movie 🍿', 'LOL 😂', 'Love ❤️', 'Dance 🕺', 'Mindblown 🤯'];
              final colors = [
                const Color(0xFF8B5CF6),
                const Color(0xFF3B82F6),
                const Color(0xFF10B981),
                const Color(0xFFEC4899),
                const Color(0xFFF59E0B),
                const Color(0xFF6366F1),
              ];
              return InkWell(
                onTap: () {
                  _insertEmoji("🎬");
                  Navigator.of(context).maybePop();
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(
                      colors: [
                        colors[i % colors.length].withValues(alpha: 0.35),
                        colors[i % colors.length].withValues(alpha: 0.65),
                      ],
                    ),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Center(
                    child: Text(
                      tags[i],
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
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
  }

  Widget _buildStickersView() {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.0,
      ),
      itemCount: _stickers.length,
      itemBuilder: (ctx, i) {
        final sticker = _stickers[i];
        return InkWell(
          onTap: () => _insertEmoji(sticker['emoji']!),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1E2938),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  sticker['emoji']!,
                  style: const TextStyle(fontSize: 34),
                ),
                const SizedBox(height: 4),
                Text(
                  sticker['name']!,
                  style: const TextStyle(color: Colors.white60, fontSize: 10.5),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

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

          // Backspace Delete Button (matching Screenshot 5 on far right)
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
          color: isSelected
              ? const Color(0xFF242F3D)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? const Color(0xFF2AABEE) : const Color(0xFF7E90A2),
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
}

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../models/sticker_pack_model.dart';
import '../../../services/sticker_service.dart';

/// 🎨 WhatsApp-Identical Custom Sticker Icon (Folded Corner, NOT a Document Note)
class WhatsAppStickerIcon extends StatelessWidget {
  final double size;
  final Color color;

  const WhatsAppStickerIcon({
    super.key,
    this.size = 20,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _WhatsAppStickerPainter(color: color),
    );
  }
}

class _WhatsAppStickerPainter extends CustomPainter {
  final Color color;
  _WhatsAppStickerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;
    final fold = w * 0.32;
    final r = w * 0.18;

    // Outer contour with folded bottom-right corner
    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, h - fold)
      ..lineTo(w - fold, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();

    canvas.drawPath(path, paint);

    // Inner fold line
    final foldPath = Path()
      ..moveTo(w, h - fold)
      ..lineTo(w - fold, h - fold)
      ..lineTo(w - fold, h);

    canvas.drawPath(foldPath, paint);
  }

  @override
  bool shouldRepaint(covariant _WhatsAppStickerPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 🎨 Ultra-Smooth & Systematic WhatsApp Sticker, Emoji & GIF Picker Panel
class ChatEmojiPickerPanel extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback? onEmojiSelected;
  final Function(StickerMediaModel sticker)? onStickerSelected;
  final Function(GifItemModel gif)? onGifSelected;
  final int initialTab; // 0: Emoji, 1: GIF, 2: Sticker

  const ChatEmojiPickerPanel({
    super.key,
    required this.controller,
    this.onEmojiSelected,
    this.onStickerSelected,
    this.onGifSelected,
    this.initialTab = 0, // Default to Emoji
  });

  @override
  State<ChatEmojiPickerPanel> createState() => _ChatEmojiPickerPanelState();
}

class _ChatEmojiPickerPanelState extends State<ChatEmojiPickerPanel> {
  static const String _keyRecentEmojis = 'chat_recent_emojis_list_v2';
  static const String _keyFavoriteEmojis = 'chat_favorite_emojis_list_v2';

  static List<String> _cachedRecentEmojis = [];
  static List<String> _cachedFavoriteEmojis = [];

  // Top Tab: 0: Emoji, 1: GIF, 2: Sticker (Defaults to Emoji)
  late int _currentTopTab;

  // Sticker Sub-tab:
  // -2: Recents (Clock)
  // -1: Favorites (Star)
  //  0: "My Stickers" (User's private phone storage folder)
  // 1..N: Built-in & Cloud Packs
  int _selectedStickerSubTab = 0;

  // Sticker Scroll Controller & Section Keys for Continuous Vertical Scrolling
  final ScrollController _stickerScrollController = ScrollController();
  final Map<String, GlobalKey> _stickerSectionKeys = {};

  GlobalKey _getStickerSectionKey(String id) {
    return _stickerSectionKeys.putIfAbsent(id, () => GlobalKey());
  }

  // Emoji Scroll Controller
  final ScrollController _emojiScrollController = ScrollController();
  int _activeEmojiCategoryIndex = 0;

  // GIF state
  String _selectedGifCategory = 'All';

  // Search state
  bool _isSearchActive = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  Timer? _backspaceTimer;

  static final Map<String, List<String>> _emojiKeywords = {
    'smile': ['😀', '😃', '😄', '😁', '😊', '🙂', '😇', '🥰', '😍', '🤩'],
    'happy': ['😀', '😃', '😄', '😁', '😊', '🙂', '😇', '🥳', '🙌'],
    'laugh': ['😂', '🤣', '😆', '😅', '😹'],
    'lol': ['😂', '🤣', '😆', '😹'],
    'cry': ['😭', '😢', '🥺', '😿', '😥', '😓'],
    'sad': ['😔', '😞', '😟', '🙁', '☹️', '🥺', '😢', '😭'],
    'love': ['❤️', '💖', '💕', '💗', '💓', '💞', '💘', '😍', '🥰', '😘', '💌'],
    'heart': ['❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💖', '💔'],
    'kiss': ['😘', '😗', '😙', '😚', '💋'],
    'fire': ['🔥', '🥵', '💥', '🧨'],
    'hot': ['🔥', '🥵', '🌶️', '☀️'],
    'cool': ['😎', '🥶', '❄️', '🧊', '🤩'],
    'thumbs': ['👍', '👎', '👌'],
    'ok': ['👌', '👍', '🆗', '✅'],
    'yes': ['👍', '🙌', '👌', '✅'],
    'no': ['👎', '🙅', '❌', '🚫'],
    'pray': ['🙏', '🤲', '🛐'],
    'namaste': ['🙏'],
    'hand': ['👋', '✋', '🖐️', '👌', '🤌', '🤏', '✌️', '🤞', '👏', '🙌', '🤝', '🙏'],
    'party': ['🥳', '🎉', '🎊', '🍾', '🥂', '🎈'],
    'sleep': ['😴', '🥱', '😪', '💤'],
    'angry': ['😠', '😡', '🤬', '👿', '😤'],
    'shock': ['😱', '😳', '🤯', '😲', '😮', '😯'],
    'think': ['🤔', '🧐', '🤨'],
    'money': ['🤑', '💰', '💵', '💸', '💳'],
    'star': ['⭐', '🌟', '✨', '💫', '🤩'],
    'food': ['🍕', '🍔', '🍟', '🌭', '🥪', '🌮', '🌯', '🥗', '🍲', '🍜', '🍱'],
    'pizza': ['🍕'],
    'burger': ['🍔', '🍟'],
    'tea': ['☕', '🫖', '🍵'],
    'coffee': ['☕'],
    'drink': ['🍷', '🍸', '🍹', '🍺', '🍻', '🥂', '🥤', '🧃'],
    'fruit': ['🍎', '🍐', '🍊', '🍋', '🍌', '🍉', '🍇', '🍓', '🫐', '🍒', '🍑', '🥭', '🍍'],
    'dog': ['🐶', '🐕', '🦮', '🐩', '🐾'],
    'cat': ['🐱', '🐈', '😺', '😸', '😻', '😼', '😽', '🙀', '😿', '😾'],
    'car': ['🚗', '🚕', '🚙', '🏎️', '🚓', '🚑', '🚒', '🚌'],
    'music': ['🎵', '🎶', '🎧', '🎤', '🎸', '🎹', '🎷', '🥁'],
    'flower': ['🌸', '🌺', '🌹', '🌻', '🌷', '🌼', '💐', '🥀'],
    'sun': ['☀️', '🌞', '🌅', '🌄'],
    'moon': ['🌙', '🌛', '🌜', '🌚', '🌕', '🌑'],
  };

  static const List<Map<String, dynamic>> _emojiCategories = [
    {
      'icon': Icons.access_time_rounded,
      'name': 'Recent',
      'emojis': <String>[],
    },
    {
      'icon': Icons.star_rounded,
      'name': 'Favorites',
      'emojis': <String>[],
    },
    {
      'icon': Icons.sentiment_satisfied_alt_rounded,
      'name': 'Smileys & People',
      'emojis': [
        '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣',
        '🥲', '🥹', '☺️', '😊', '😇', '🙂', '🙃', '😉',
        '😌', '😍', '🥰', '😘', '😗', '😙', '😚', '😋',
        '😛', '😝', '😜', '🤪', '🤨', '🧐', '🤓', '😎',
        '🥸', '🤩', '🥳', '😏', '😒', '😞', '😔', '😟',
        '😕', '🙁', '☹️', '😣', '😖', '😫', '😩', '🥺',
        '😢', '😭', '😮‍💨', '😤', '😠', '😡', '🤬', '🤯',
        '😳', '🥵', '🥶', '😱', '😨', '😰', '😥', '😓',
        '🤗', '🤔', '🫣', '🤭', '🫢', '🫡', '🤫', '🫠',
        '🤥', '😶', '😐', '😑', '🫨', '😬', '😮', '😯',
        '😴', '🤤', '😪', '😵', '😵‍💫', '🤐', '🥴', '🤢',
        '🤮', '🤧', '😷', '🤒', '🤕', '🤑', '🤠', '😈',
        '👿', '👹', '👺', '🤡', '💩', '👻', '💀', '☠️',
        '👽', '👾', '🤖', '🎃', '😺', '😸', '😹', '😻',
        '😼', '😽', '🙀', '😿', '😾', '👋', '🤚', '🖐️',
        '✋', '🖖', '🫱', '🫲', '🫳', '🫴', '👌', '🤌',
        '🤏', '✌️', '🤞', '🫰', '🤟', '🤘', '🤙', '👈',
        '👉', '👆', '🖕', '👇', '☝️', '🫵', '👍', '👎',
        '✊', '👊', '🤛', '🤜', '👏', '🙌', '🫶', '👐',
        '🤲', '🤝', '🙏', '✍️', '💅', '🤳', '💪', '🦾',
      ]
    },
    {
      'icon': Icons.pets_rounded,
      'name': 'Animals & Nature',
      'emojis': [
        '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼',
        '🐻‍❄️', '🐨', '🐯', '🦁', '🐮', '🐷', '🐽', '🐸',
        '🐵', '🙈', '🙉', '🙊', '🐒', '🐔', '🐧', '🐦',
        '🐤', '🐣', '🐥', '🦆', '🦅', '🦉', '🦇', '🐺',
        '🐗', '🐴', '🦄', '🐝', '🪱', '🐛', '🦋', '🐌',
        '🐞', '🐜', '🪰', '🪲', '🪳', '🦟', '🦗', '🕷️',
        '🦂', '🐢', '🐍', '🦎', '🦖', '🦕', '🐙', '🦑',
        '🦐', '🦞', '🦀', '🐡', '🐠', '🐟', '🐬', '🐳',
        '🐋', '🦈', '🦭', '🐊', '🐅', '🐆', '🦓', '🦍',
        '🦧', '🦣', '🐘', '🦛', '🦏', '🐪', '🐫', '🦒',
        '🦘', '🦬', '🐃', '🐂', '🐄', '🐎', '🐖', '🐏',
        '🐑', '🦙', '🐐', '🦌', '🐕', '🐩', '🦮', '🐕‍🦺',
        '🐈', '🐈‍⬛', '🐓', '🦃', '🦚', '🦜', '🦢', '🦩',
        '🕊️', '🐇', '🦝', '🦨', '🦡', '🦫', '🦦', '🦥',
        '🐁', '🐀', '🐿️', '🦔', '🐾', '🐉', '🐲', '🌵',
        '🎄', '🌲', '🌳', '🌴', '🪵', '🌱', '🌿', '☘️',
        '🍀', '🎍', '🪴', '🎋', '🍃', '🍂', '🍁', '🍄',
        '🌾', '💐', '🌷', '🌹', '🥀', '🪷', '🌺', '🌸',
        '🌼', '🌻', '🌞', '🌝', '🌛', '🌜', '🌚', '🌕',
      ]
    },
    {
      'icon': Icons.fastfood_rounded,
      'name': 'Food & Drink',
      'emojis': [
        '🍏', '🍎', '🍐', '🍊', '🍋', '🍌', '🍉', '🍇',
        '🍓', '🫐', '🍈', '🍒', '🍑', '🥭', '🍍', '🥥',
        '🥝', '🍅', '🍆', '🥑', '🥦', '🥬', '🥒', '🌶️',
        '🫑', '🌽', '🥕', '🫒', '🧄', '🧅', '🥔', '🍠',
        '🥐', '🥯', '🍞', '🥖', '🥨', '🧀', '🥚', '🍳',
        '🧈', '🥞', '🧇', '🥓', '🥩', '🍗', '🍖', '🦴',
        '🌭', '🍔', '🍟', '🍕', '🫓', '🥪', '🥙', '🧆',
        '🌮', '🌯', '🫔', '🥗', '🥘', '🫕', '🍲', '🫗',
        '🍿', '🧂', '🥫', '🍱', '🍘', '🍙', '🍚', '🍛',
        '🍜', '🍝', '🍢', '🍣', '🍤', '🍥', '🥮', '🍡',
        '🥟', '🥠', '🥡', '🍦', '🍧', '🍨', '🍩', '🍪',
        '🎂', '🍰', '🧁', '🥧', '🍫', '🍬', '🍭', '🍮',
        '🍯', '🍼', '🥛', '☕', '🫖', '🍵', '🍶', '🍾',
        '🍷', '🍸', '🍹', '🍺', '🍻', '🥂',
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
        '⛹️', '🏇', '🧘', '🏄', '🏊', '🤽', '🚣', '🧗',
        '🚵', '🚴', '🏆', '🥇', '🥈', '🥉', '🏅', '🎖️',
        '🏵️', '🎗️', '🎫', '🎟️', '🎪', '🤹', '🎭', '🎨',
        '🎬', '🎤', '🎧', '🎼', '🎹', '🥁', '🎷', '🎺',
        '🎸', '🪕', '🎻', '🎲', '♟️', '🎯', '🎳', '🎮',
        '🎰', '🧩', '👾',
      ]
    },
    {
      'icon': Icons.directions_car_rounded,
      'name': 'Travel & Places',
      'emojis': [
        '🚗', '🚕', '🚙', '🚌', '🚎', '🏎️', '🚓', '🚑',
        '🚒', '🚐', '🛻', '🚚', '🚛', '🚜', '🛵', '🏍️',
        '🛺', '🚲', '🛴', '🚏', '🛣️', '🛤️', '⛽', '🛞',
        '🚨', '🚥', '🚦', '🛑', '🚧', '⚓', '⛵', '🛶',
        '🚤', '🛳️', '⛴️', '🛥️', '🚢', '✈️', '🛫', '🛬',
        '🪂', '💺', '🚁', '🚟', '🚠', '🚡', '🛰️', '🚀',
        '🛸', '🪐', '🌠', '🌌', '⛱️', '🏖️', '🏝️', '🏜️',
        '🌋', '⛰️', '🏔️', '🗻', '🏕️', '⛺', '🛖', '🏠',
        '🏡', '🏘️', '🏚️', '🏗️', '🏭', '🏢', '🏬', '🏣',
        '🏤', '🏥', '🏦', '🏨', '🏪', '🏫', '🏩', '💒',
        '🏛️', '⛪', '🕌', '🛕', '🕍', '⛩️', '🕋', '⛲',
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
        '🔋', '🪫', '🔌', '💰', '🪙', '💴', '💵', '💶',
        '💷', '💸', '💳', '💎', '⚖️', '🪜', '🧰', '🪛',
        '🔧', '🔨', '⚒️', '⛏️', '🪓', '🪚', '🔩', '⚙️',
        '🪤', '🧱', '⛓️', '🧲', '🔫', '💣', '🧨', '🔪',
        '🗡️', '⚔️', '🛡️', '🚬', '⚰️', '🪦', '⚱️', '🏺',
        '🔮', '📿', '🧿', '💈', '⚗️', '🔭', '🔬', '🕳️',
        '🩹', '🩺', '💊', '💉', '🩸', '🧬', '🦠',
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
        '📴', '📳', '🈶', '🈚', '🈸', '🈺', '🈷️', '✴️',
        '🆚', '💮', '🉐', '㊙️', '㊗️', '🈴', '🈵', '🈹',
        '🈲', '🅰️', '🅱️', '🆎', '🆑', '🅾️', '🆘', '❌',
        '⭕', '🛑', '⛔', '📛', '🚫', '💯', '💢', '♨️',
        '🚷', '🚯', '🚳', '🚱', '🔞', '📵', '🚭', '❗️',
        '❕', '❓', '❔', '‼️', '⁉️', '🔅', '🔆', '〽️',
        '⚠️', '🚸', '🔱', '⚜️', '🔰', '♻️', '✅', '🈯',
        '💹', '❇️', '✳️', '❎', '🌐', '💠', 'Ⓜ️', '🌀',
        '💤', '🏧', '🚾', '♿', '🅿️', '🈳', '🈂️', '🛂',
        '🛃', '🛄', '🛅', '🚹', '🚺', '🚼', '⚧️', '🚻',
      ]
    },
    {
      'icon': Icons.flag_rounded,
      'name': 'Flags',
      'emojis': [
        '🏁', '🚩', '🎌', '🏴', '🏳️', '🏳️‍🌈', '🏳️‍⚧️', '🏴‍☠️',
        '🇮🇳', '🇺🇸', '🇬🇧', '🇨🇦', '🇦🇺', '🇩🇪', '🇫🇷', '🇯🇵',
        '🇧🇷', '🇷🇺', '🇰🇷', '🇮🇹', '🇪🇸', '🇿🇦', '🇦🇪', '🇸🇦',
        '🇨🇳', '🇲🇽', '🇮🇩', '🇳🇬', '🇵🇰', '🇧🇩', '🇹🇷', '🇳🇱',
        '🇸🇪', '🇨🇭', '🇸🇬', '🇳🇿', '🇵🇭', '🇪🇬', '🇻🇳', '🇦🇷',
      ]
    },
  ];

  @override
  void initState() {
    super.initState();
    _currentTopTab = widget.initialTab; // 0: Emoji opens first!
    _loadRecentAndFavoriteEmojis();
    _stickerScrollController.addListener(_onStickerScroll);

    // Default sticker sub-tab to "My Stickers" (0) if has any, or Recents (-2)
    if (StickerService.instance.userCreatedStickersNotifier.value.isNotEmpty) {
      _selectedStickerSubTab = 0;
    } else if (StickerService.instance.recentStickersNotifier.value.isNotEmpty) {
      _selectedStickerSubTab = -2;
    } else {
      _selectedStickerSubTab = 0;
    }
  }

  void _onStickerScroll() {
    if (!_stickerScrollController.hasClients) return;
    final currentOffset = _stickerScrollController.offset;
    final recents = StickerService.instance.recentStickersNotifier.value;
    final favs = StickerService.instance.favoriteStickersNotifier.value;
    final userStk = StickerService.instance.userCreatedStickersNotifier.value;
    final packs = StickerService.instance.stickerPacksNotifier.value;

    double cumOffset = 50.0;
    int activeSubTab = -2;

    if (recents.isNotEmpty) {
      final sectionH = 36.0 + ((recents.length + 4) ~/ 5) * 72.0 + 8.0;
      if (currentOffset < cumOffset + sectionH * 0.6) {
        activeSubTab = -2;
      }
      cumOffset += sectionH;
    }

    if (favs.isNotEmpty) {
      final sectionH = 36.0 + ((favs.length + 4) ~/ 5) * 72.0 + 8.0;
      if (activeSubTab == -2 && currentOffset >= cumOffset - sectionH * 0.4) {
        activeSubTab = -1;
      }
      cumOffset += sectionH;
    }

    final userH = 36.0 + (((userStk.length + 1) + 4) ~/ 5) * 72.0 + 8.0;
    if (currentOffset >= cumOffset - userH * 0.4) {
      activeSubTab = 0;
    }
    cumOffset += userH;

    for (int i = 0; i < packs.length; i++) {
      final packH = 36.0 + ((packs[i].stickers.length + 4) ~/ 5) * 72.0 + 8.0;
      if (currentOffset >= cumOffset - packH * 0.4) {
        activeSubTab = i + 1;
      }
      cumOffset += packH;
    }

    if (activeSubTab != _selectedStickerSubTab) {
      setState(() {
        _selectedStickerSubTab = activeSubTab;
      });
    }
  }

  void _scrollToStickerSection(String sectionKeyId, int subTabIndex) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedStickerSubTab = subTabIndex;
    });

    final key = _stickerSectionKeys[sectionKeyId];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    if (!_stickerScrollController.hasClients) return;

    final recents = StickerService.instance.recentStickersNotifier.value;
    final favs = StickerService.instance.favoriteStickersNotifier.value;
    final userStk = StickerService.instance.userCreatedStickersNotifier.value;
    final packs = StickerService.instance.stickerPacksNotifier.value;

    double offset = 94.0; // "Create sticker" card sliver

    if (subTabIndex == -2) {
      _stickerScrollController.animateTo(
        offset.clamp(0.0, _stickerScrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    if (recents.isNotEmpty) {
      offset += 36.0 + ((recents.length + 4) ~/ 5) * 72.0 + 8.0;
    }

    if (subTabIndex == -1) {
      _stickerScrollController.animateTo(
        offset.clamp(0.0, _stickerScrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    if (favs.isNotEmpty) {
      offset += 36.0 + ((favs.length + 4) ~/ 5) * 72.0 + 8.0;
    }

    if (subTabIndex == 0) {
      _stickerScrollController.animateTo(
        offset.clamp(0.0, _stickerScrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    offset += 36.0 + (((userStk.length + 1) + 4) ~/ 5) * 72.0 + 8.0;

    for (int i = 0; i < packs.length; i++) {
      if (subTabIndex == i + 1) {
        _stickerScrollController.animateTo(
          offset.clamp(0.0, _stickerScrollController.position.maxScrollExtent),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      offset += 36.0 + ((packs[i].stickers.length + 4) ~/ 5) * 72.0 + 8.0;
    }
  }

  Future<void> _loadRecentAndFavoriteEmojis() async {
    try {
      final sp = await SharedPreferences.getInstance();

      final recentList = sp.getStringList(_keyRecentEmojis);
      if (recentList != null && recentList.isNotEmpty) {
        _cachedRecentEmojis = List.from(recentList);
      } else if (_cachedRecentEmojis.isEmpty) {
        _cachedRecentEmojis = [
          '😂', '❤️', '😍', '😊', '🥰', '👍', '🔥', '✨',
          '😭', '🥺', '🙏', '🎉', '💯', '😘', '😁', '😎',
          '👏', '🤣', '💖', '🙌', '😉', '😋', '🥳', '👀',
          '🤤', '😴', '🙄', '🤔', '💪', '🌸', '☕', '💋',
        ];
      }

      final favList = sp.getStringList(_keyFavoriteEmojis);
      if (favList != null && favList.isNotEmpty) {
        _cachedFavoriteEmojis = List.from(favList);
      } else if (_cachedFavoriteEmojis.isEmpty) {
        _cachedFavoriteEmojis = ['❤️', '😂', '🔥', '✨', '👍', '😍', '🥰', '🙏'];
      }

      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _recordRecentEmoji(String emoji) {
    if (emoji.trim().isEmpty) return;
    _cachedRecentEmojis.remove(emoji);
    _cachedRecentEmojis.insert(0, emoji);
    if (_cachedRecentEmojis.length > 40) {
      _cachedRecentEmojis.removeRange(40, _cachedRecentEmojis.length);
    }
    if (mounted) setState(() {});
    unawaited(Future(() async {
      try {
        final sp = await SharedPreferences.getInstance();
        await sp.setStringList(_keyRecentEmojis, _cachedRecentEmojis);
      } catch (_) {}
    }));
  }

  Future<void> _toggleFavoriteEmoji(String emoji) async {
    HapticFeedback.selectionClick();
    final isFav = _cachedFavoriteEmojis.contains(emoji);
    if (isFav) {
      _cachedFavoriteEmojis.remove(emoji);
    } else {
      _cachedFavoriteEmojis.insert(0, emoji);
    }
    setState(() {});
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setStringList(_keyFavoriteEmojis, _cachedFavoriteEmojis);
    } catch (_) {}

    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            isFav ? "Removed from Favorite Emojis" : "Added to Favorite Emojis ⭐",
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: const Color(0xFF00A884),
        ),
      );
    }
  }

  @override
  void dispose() {
    _backspaceTimer?.cancel();
    _searchController.dispose();
    _emojiScrollController.dispose();
    _stickerScrollController.removeListener(_onStickerScroll);
    _stickerScrollController.dispose();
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

  void _startContinuousBackspace() {
    _backspace();
    _backspaceTimer?.cancel();
    _backspaceTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (widget.controller.text.isEmpty) {
        _backspaceTimer?.cancel();
      } else {
        _backspace();
      }
    });
  }

  void _stopContinuousBackspace() {
    _backspaceTimer?.cancel();
  }

  // ── "Create Sticker" Organized & Systematic Flow ─────────────────────────
  Future<void> _pickAndCreateSticker() async {
    try {
      HapticFeedback.selectionClick();
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 88,
      );

      if (picked == null) return;
      final sourceFile = File(picked.path);

      if (!mounted) return;

      // Show systematic preview dialog before saving & sending
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: const Color(0xFF1F2C34),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            "Create Custom Sticker",
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF00A884), width: 1.5),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(sourceFile, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                "Save this photo as your custom sticker in 'My Stickers' and send to chat?",
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF8696A0), fontSize: 12.5),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text("Cancel", style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(dialogCtx, true),
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text("Create & Send"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00A884),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      // 📁 Save to user's private phone storage folder!
      final customSticker = await StickerService.instance
          .saveUserCreatedSticker(sourceFile, name: "My Sticker");

      // Switch to User's "My Stickers" folder tab and scroll smoothly to it
      setState(() {
        _currentTopTab = 2; // Sticker
      });
      _scrollToStickerSection('section_user_created', 0);

      // 🚀 Dispatch EXACTLY ONCE to chat
      widget.onStickerSelected?.call(customSticker);

      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text("Sticker saved to My Stickers & sent 🎨"),
            duration: Duration(seconds: 2),
            backgroundColor: Color(0xFF00A884),
          ),
        );
      }
    } catch (e) {
      debugPrint("Create sticker error: $e");
    }
  }

  // ── Long-Press Emoji Context Sheet: Add to Favorites ⭐ ───────────────────
  void _showEmojiOptionsSheet(BuildContext ctx, String emoji) {
    HapticFeedback.heavyImpact();
    final isFav = _cachedFavoriteEmojis.contains(emoji);

    showModalBottomSheet(
      context: ctx,
      backgroundColor: const Color(0xFF1F2C34),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(
                  emoji,
                  style: const TextStyle(fontSize: 54),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Icon(
                    isFav ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: isFav ? const Color(0xFFFFC107) : Colors.white,
                    size: 26,
                  ),
                  title: Text(
                    isFav ? "Remove from Favorites" : "Add to Favorites ⭐",
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                  ),
                  onTap: () {
                    Navigator.pop(bottomCtx);
                    _toggleFavoriteEmoji(emoji);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: Color(0xFF00A884),
                    size: 24,
                  ),
                  title: const Text(
                    "Insert into Message",
                    style: TextStyle(color: Colors.white, fontSize: 15),
                  ),
                  onTap: () {
                    Navigator.pop(bottomCtx);
                    _insertEmoji(emoji);
                  },
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Sticker Long-Press Context Bottom Sheet ──────────────────────────────
  void _showStickerOptionsSheet(BuildContext ctx, StickerMediaModel sticker) {
    HapticFeedback.heavyImpact();
    final isUserCreated = sticker.id.startsWith('user_stk_');

    showModalBottomSheet(
      context: ctx,
      backgroundColor: const Color(0xFF1F2C34),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bottomCtx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final currentFav = StickerService.instance.isFavoriteSticker(sticker.id, sticker.url);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: _buildStickerImage(sticker.url),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      sticker.name.isNotEmpty ? sticker.name : "Sticker",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 18),
                    ListTile(
                      leading: Icon(
                        currentFav ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: currentFav ? const Color(0xFFFFC107) : Colors.white,
                        size: 26,
                      ),
                      title: Text(
                        currentFav ? "Remove from Favorites" : "Add to Favorites ⭐",
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                      ),
                      onTap: () async {
                        HapticFeedback.selectionClick();
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        final isNowFav = await StickerService.instance.toggleFavoriteSticker(sticker);
                        setSheetState(() {});
                        if (mounted) setState(() {});
                        if (bottomCtx.mounted) Navigator.pop(bottomCtx);
                        messenger?.showSnackBar(
                          SnackBar(
                            content: Text(
                              isNowFav
                                  ? "Added to Favorites ⭐"
                                  : "Removed from Favorites",
                            ),
                            duration: const Duration(seconds: 2),
                            backgroundColor: const Color(0xFF00A884),
                          ),
                        );
                      },
                    ),
                    if (isUserCreated)
                      ListTile(
                        leading: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.redAccent,
                          size: 24,
                        ),
                        title: const Text(
                          "Delete from My Stickers",
                          style: TextStyle(color: Colors.redAccent, fontSize: 15),
                        ),
                        onTap: () async {
                          Navigator.pop(bottomCtx);
                          await StickerService.instance.deleteUserCreatedSticker(sticker.id);
                          setState(() {});
                        },
                      ),
                    ListTile(
                      leading: const Icon(
                        Icons.send_rounded,
                        color: Color(0xFF00A884),
                        size: 24,
                      ),
                      title: const Text(
                        "Send Sticker",
                        style: TextStyle(color: Colors.white, fontSize: 15),
                      ),
                      onTap: () {
                        Navigator.pop(bottomCtx);
                        HapticFeedback.lightImpact();
                        StickerService.instance.addRecentSticker(sticker);
                        widget.onStickerSelected?.call(sticker);
                      },
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isKeyboardOpen = bottomInset > 50;
    final double panelHeight = isKeyboardOpen ? 250 : 335;

    return Container(
      height: panelHeight,
      decoration: const BoxDecoration(
        color: Color(0xFF0B141B),
        border: Border(
          top: BorderSide(color: Color(0xFF1F2C34), width: 1.0),
        ),
      ),
      child: Column(
        children: [
          // ── TOP NAVIGATION BAR ───────────────────────────────────────────
          _buildTopNavigationBar(),

          // ── SEARCH BAR (if search active) ────────────────────────────────
          if (_isSearchActive) _buildInlineSearchBar(),

          // ── MAIN CONTENT (IndexedStack keeps tabs warm in memory) ────────
          Expanded(
            child: _searchQuery.isNotEmpty
                ? _buildSearchResultsView()
                : IndexedStack(
                    index: _currentTopTab,
                    children: [
                      _buildEmojiContinuousScrollView(), // 0: Emoji (Default)
                      _buildGifsContentView(),            // 1: GIF
                      _buildStickerContentView(),         // 2: Sticker
                    ],
                  ),
          ),

          // ── BOTTOM CATEGORY BAR ──────────────────────────────────────────
          if (!_isSearchActive) ...[
            if (_currentTopTab == 0)
              _buildEmojiBottomCategoriesBar()
            else if (_currentTopTab == 2)
              _buildStickerBottomPacksBar(),
          ],
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // 1. TOP NAVIGATION BAR (Exact WhatsApp Structure)
  // ═════════════════════════════════════════════════════════════════════════

  Widget _buildTopNavigationBar() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF0B141B),
        border: Border(bottom: BorderSide(color: Color(0xFF1F2C34), width: 0.8)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              _isSearchActive ? Icons.arrow_back_rounded : Icons.search_rounded,
              color: const Color(0xFF8696A0),
              size: 24,
            ),
            splashRadius: 20,
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() {
                _isSearchActive = !_isSearchActive;
                if (!_isSearchActive) {
                  _searchController.clear();
                  _searchQuery = '';
                  FocusScope.of(context).unfocus();
                }
              });
            },
          ),

          const Spacer(),

          // Center: Segmented Pill Switcher [ Emoji | GIF | Sticker ]
          _buildSegmentedPillSwitcher(),

          const Spacer(),

          if (_currentTopTab == 0)
            GestureDetector(
              onTap: _backspace,
              onLongPressStart: (_) => _startContinuousBackspace(),
              onLongPressEnd: (_) => _stopContinuousBackspace(),
              onLongPressCancel: () => _stopContinuousBackspace(),
              child: Container(
                padding: const EdgeInsets.all(10),
                child: const Icon(
                  Icons.backspace_outlined,
                  color: Color(0xFF8696A0),
                  size: 22,
                ),
              ),
            )
          else if (_currentTopTab == 2)
            IconButton(
              icon: const Icon(
                Icons.edit_outlined,
                color: Color(0xFF8696A0),
                size: 22,
              ),
              splashRadius: 20,
              tooltip: "Create sticker",
              onPressed: _pickAndCreateSticker,
            )
          else
            const SizedBox(width: 44),
        ],
      ),
    );
  }

  Widget _buildSegmentedPillSwitcher() {
    return Container(
      height: 34,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2C34),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF2A3942), width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildPillSegment(
            tabIndex: 0,
            child: const Icon(Icons.sentiment_satisfied_rounded, size: 20),
          ),
          _buildPillSegment(
            tabIndex: 1,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                "GIF",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          _buildPillSegment(
            tabIndex: 2,
            child: WhatsAppStickerIcon(
              size: 19,
              color: _currentTopTab == 2 ? Colors.white : const Color(0xFF8696A0),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillSegment({
    required int tabIndex,
    required Widget child,
  }) {
    final isSelected = _currentTopTab == tabIndex;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _currentTopTab = tabIndex;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2A3942) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: isSelected
              ? Border.all(color: Colors.white, width: 1.2)
              : Border.all(color: Colors.transparent, width: 1.2),
        ),
        child: Center(
          child: IconTheme(
            data: IconThemeData(
              color: isSelected ? Colors.white : const Color(0xFF8696A0),
              size: 20,
            ),
            child: DefaultTextStyle(
              style: TextStyle(
                color: isSelected ? Colors.white : const Color(0xFF8696A0),
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInlineSearchBar() {
    return Container(
      height: 38,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2C34),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF2A3942)),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, color: Color(0xFF8696A0), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: _currentTopTab == 0
                    ? "Search emojis..."
                    : (_currentTopTab == 1 ? "Search GIFs..." : "Search stickers..."),
                hintStyle: const TextStyle(color: Color(0xFF8696A0), fontSize: 13),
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
                  color: Color(0xFF8696A0), size: 16),
            ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // 2. EMOJI VIEW (120FPS Butter-Smooth CustomScrollView with Slivers)
  // ═════════════════════════════════════════════════════════════════════════

  Widget _buildEmojiContinuousScrollView() {
    final sections = <Map<String, dynamic>>[];

    // 1. Recent Section
    if (_cachedRecentEmojis.isNotEmpty) {
      sections.add({
        'name': 'Recent',
        'emojis': _cachedRecentEmojis,
      });
    }

    // 2. Favorites Section ⭐
    if (_cachedFavoriteEmojis.isNotEmpty) {
      sections.add({
        'name': 'Favorites ⭐',
        'emojis': _cachedFavoriteEmojis,
      });
    }

    // 3. All standard categories (Smileys, Animals, Food, etc.)
    for (final cat in _emojiCategories) {
      if (cat['name'] == 'Recent' || cat['name'] == 'Favorites') continue;
      sections.add(cat);
    }

    return CustomScrollView(
      controller: _emojiScrollController,
      physics: const BouncingScrollPhysics(),
      slivers: [
        for (final section in sections) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
              child: Text(
                section['name'] as String,
                style: const TextStyle(
                  color: Color(0xFF8696A0),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
                childAspectRatio: 1.0,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final emojis = section['emojis'] as List<String>;
                  final emoji = emojis[index];
                  return RepaintBoundary(
                    child: InkWell(
                      onTap: () => _insertEmoji(emoji),
                      onLongPress: () => _showEmojiOptionsSheet(context, emoji),
                      borderRadius: BorderRadius.circular(8),
                      child: Center(
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 26),
                        ),
                      ),
                    ),
                  );
                },
                childCount: (section['emojis'] as List<String>).length,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmojiBottomCategoriesBar() {
    return Container(
      height: 44,
      decoration: const BoxDecoration(
        color: Color(0xFF0B141B),
        border: Border(top: BorderSide(color: Color(0xFF1F2C34), width: 0.8)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(_emojiCategories.length, (idx) {
          final isSelected = _activeEmojiCategoryIndex == idx;
          return IconButton(
            icon: Icon(
              _emojiCategories[idx]['icon'] as IconData,
              size: 20,
              color: isSelected
                  ? const Color(0xFF00A884)
                  : const Color(0xFF8696A0),
            ),
            splashRadius: 18,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() {
                _activeEmojiCategoryIndex = idx;
              });
              final targetOffset = idx * 240.0;
              if (_emojiScrollController.hasClients) {
                _emojiScrollController.animateTo(
                  targetOffset.clamp(0.0, _emojiScrollController.position.maxScrollExtent),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                );
              }
            },
          );
        }),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // 3. STICKER VIEW (Continuous WhatsApp Vertical Scroll Across All Packs)
  // ═════════════════════════════════════════════════════════════════════════

  Widget _buildStickerContentView() {
    return AnimatedBuilder(
      animation: Listenable.merge([
        StickerService.instance.recentStickersNotifier,
        StickerService.instance.favoriteStickersNotifier,
        StickerService.instance.userCreatedStickersNotifier,
        StickerService.instance.stickerPacksNotifier,
      ]),
      builder: (context, _) {
        final recents = StickerService.instance.recentStickersNotifier.value;
        final favorites = StickerService.instance.favoriteStickersNotifier.value;
        final userStickers = StickerService.instance.userCreatedStickersNotifier.value;
        final packs = StickerService.instance.stickerPacksNotifier.value;

        final slivers = <Widget>[];

        // 1. TOP SLIVER: WhatsApp "Create sticker" Action Card (Scrolls with stickers!)
        slivers.add(
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(left: 14, top: 10, bottom: 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: _pickAndCreateSticker,
                    child: Container(
                      width: 68,
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131D24),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF1F2C34), width: 1.0),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: Color(0xFF00A884),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.edit_rounded,
                                color: Colors.black,
                                size: 19,
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            "Create\nsticker",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF00A884),
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        // 2. Recent Stickers Section (if any)
        if (recents.isNotEmpty) {
          slivers.add(
            SliverToBoxAdapter(
              key: _getStickerSectionKey('section_recents'),
              child: _buildStickerSectionHeader(
                "Recent",
                recents.length,
                subTabIndex: -2,
              ),
            ),
          );
          slivers.add(
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  childAspectRatio: 1.0,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _buildStickerCell(recents[i]),
                  childCount: recents.length,
                ),
              ),
            ),
          );
        }

        // 3. Starred Stickers ⭐ Section (if any)
        if (favorites.isNotEmpty) {
          slivers.add(
            SliverToBoxAdapter(
              key: _getStickerSectionKey('section_favorites'),
              child: _buildStickerSectionHeader(
                "Starred Stickers ⭐",
                favorites.length,
                subTabIndex: -1,
              ),
            ),
          );
          slivers.add(
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  childAspectRatio: 1.0,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _buildStickerCell(favorites[i]),
                  childCount: favorites.length,
                ),
              ),
            ),
          );
        }

        // 4. "My Stickers" Folder Section
        slivers.add(
          SliverToBoxAdapter(
            key: _getStickerSectionKey('section_user_created'),
            child: _buildStickerSectionHeader(
              "My Stickers",
              userStickers.length,
              subTabIndex: 0,
            ),
          ),
        );
        slivers.add(
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
                childAspectRatio: 1.0,
              ),
              delegate: SliverChildBuilderDelegate(
                (ctx, sIdx) {
                  if (sIdx == 0) {
                    return GestureDetector(
                      onTap: _pickAndCreateSticker,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F2C34),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: const Color(0xFF00A884), width: 1.2),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_photo_alternate_rounded,
                                color: Color(0xFF00A884), size: 20),
                            SizedBox(height: 2),
                            Text(
                              "New",
                              style: TextStyle(
                                color: Color(0xFF00A884),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final stk = userStickers[sIdx - 1];
                  return _buildStickerCell(stk);
                },
                childCount: userStickers.length + 1,
              ),
            ),
          ),
        );

        // 5..N Built-in & Cloud Packs (Continuous Vertical Scroll across ALL packs!)
        for (int pIdx = 0; pIdx < packs.length; pIdx++) {
          final pack = packs[pIdx];
          slivers.add(
            SliverToBoxAdapter(
              key: _getStickerSectionKey('section_pack_${pack.id}'),
              child: _buildStickerSectionHeader(
                pack.name,
                pack.stickers.length,
                subTabIndex: pIdx + 1,
              ),
            ),
          );
          slivers.add(
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5, // 5 across compact layout
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  childAspectRatio: 1.0,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _buildStickerCell(pack.stickers[i]),
                  childCount: pack.stickers.length,
                ),
              ),
            ),
          );
        }

        // Bottom padding spacer
        slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 24)));

        return CustomScrollView(
          controller: _stickerScrollController,
          physics: const BouncingScrollPhysics(),
          slivers: slivers,
        );
      },
    );
  }

  Widget _buildStickerSectionHeader(String title, int count, {required int subTabIndex}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF8696A0),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_horiz_rounded,
              color: Color(0xFF8696A0),
              size: 20,
            ),
            padding: EdgeInsets.zero,
            color: const Color(0xFF1F2C34),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (val) {
              if (val == 'clear_recents') {
                StickerService.instance.clearRecentStickers();
                setState(() {});
              } else if (val == 'create') {
                _pickAndCreateSticker();
              }
            },
            itemBuilder: (ctx) => [
              if (subTabIndex == -2)
                const PopupMenuItem(
                  value: 'clear_recents',
                  child: Text("Clear recent stickers",
                      style: TextStyle(color: Colors.white, fontSize: 13)),
                ),
              PopupMenuItem(
                value: 'info',
                enabled: false,
                child: Text(
                  "$title • $count stickers",
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ),
              const PopupMenuItem(
                value: 'create',
                child: Text("Create new sticker",
                    style: TextStyle(color: Colors.white, fontSize: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 5x2 (5 Columns) Sticker Grid
  Widget _buildStickerGridView(List<StickerMediaModel> stickers) {
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5, // 5 columns across (Compact 5x2 view)
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 1.0,
      ),
      itemCount: stickers.length,
      itemBuilder: (ctx, sIdx) {
        final stk = stickers[sIdx];
        return _buildStickerCell(stk);
      },
    );
  }

  Widget _buildStickerCell(StickerMediaModel stk) {
    final isFav = StickerService.instance.isFavoriteSticker(stk.id, stk.url);
    return RepaintBoundary(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          StickerService.instance.addRecentSticker(stk);
          widget.onStickerSelected?.call(stk);
        },
        onLongPress: () {
          _showStickerOptionsSheet(context, stk);
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.all(3),
              child: _buildStickerImage(stk.url),
            ),
            if (isFav)
              const Positioned(
                top: 2,
                right: 2,
                child: Icon(
                  Icons.star_rounded,
                  color: Color(0xFFFFC107),
                  size: 13,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStickerImage(String url) {
    if (url.startsWith('assets/')) {
      return Image.asset(
        url,
        fit: BoxFit.contain,
        cacheWidth: 140,
        cacheHeight: 140,
        errorBuilder: (context, error, stackTrace) =>
            const WhatsAppStickerIcon(size: 24, color: Colors.white38),
      );
    }
    if (url.startsWith('/') || url.contains('\\')) {
      return Image.file(
        File(url),
        fit: BoxFit.contain,
        cacheWidth: 140,
        cacheHeight: 140,
        errorBuilder: (context, error, stackTrace) =>
            const WhatsAppStickerIcon(size: 24, color: Colors.white38),
      );
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.contain,
      memCacheWidth: 140,
      memCacheHeight: 140,
      placeholder: (context, url) => const Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white24),
        ),
      ),
      errorWidget: (context, url, error) =>
          const Icon(Icons.broken_image_rounded, size: 24, color: Colors.white38),
    );
  }

  Widget _buildStickerBottomPacksBar() {
    return Container(
      height: 46,
      decoration: const BoxDecoration(
        color: Color(0xFF0B141B),
        border: Border(top: BorderSide(color: Color(0xFF1F2C34), width: 0.8)),
      ),
      child: ValueListenableBuilder<List<StickerPackModel>>(
        valueListenable: StickerService.instance.stickerPacksNotifier,
        builder: (context, packs, _) {
          return Row(
            children: [
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  children: [
                    // 1. Clock (Recents)
                    _buildStickerBottomIconTab(
                      subTabIndex: -2,
                      iconWidget: const Icon(Icons.access_time_rounded, size: 20),
                      onTap: () => _scrollToStickerSection('section_recents', -2),
                    ),

                    // 2. Star (Favorites) ⭐
                    _buildStickerBottomIconTab(
                      subTabIndex: -1,
                      iconWidget: const Icon(Icons.star_rounded, size: 20),
                      onTap: () => _scrollToStickerSection('section_favorites', -1),
                    ),

                    // 3. "My Stickers" (Authentic WhatsApp Sticker shape)
                    _buildStickerBottomIconTab(
                      subTabIndex: 0,
                      iconWidget: WhatsAppStickerIcon(
                        size: 20,
                        color: _selectedStickerSubTab == 0
                            ? const Color(0xFF00A884)
                            : const Color(0xFF8696A0),
                      ),
                      onTap: () => _scrollToStickerSection('section_user_created', 0),
                    ),

                    const VerticalDivider(
                      color: Color(0xFF1F2C34),
                      thickness: 1,
                      indent: 8,
                      endIndent: 8,
                    ),

                    // 4..N Built-in & Cloud Packs (1..N)
                    ...List.generate(packs.length, (pIdx) {
                      final pack = packs[pIdx];
                      final isSelected = _selectedStickerSubTab == (pIdx + 1);
                      return GestureDetector(
                        onTap: () => _scrollToStickerSection(
                            'section_pack_${pack.id}', pIdx + 1),
                        child: Container(
                          width: 38,
                          height: 38,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFF1F2C34)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: isSelected
                                ? Border.all(
                                    color: const Color(0xFF00A884), width: 1.5)
                                : null,
                          ),
                          padding: const EdgeInsets.all(5),
                          child: pack.iconUrl.isNotEmpty
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: _buildStickerImage(pack.iconUrl),
                                )
                              : WhatsAppStickerIcon(
                                  size: 18,
                                  color: isSelected
                                      ? Colors.white
                                      : const Color(0xFF8696A0),
                                ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.add_rounded,
                  color: Color(0xFF8696A0),
                  size: 22,
                ),
                splashRadius: 18,
                tooltip: "Create custom sticker",
                onPressed: _pickAndCreateSticker,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStickerBottomIconTab({
    required int subTabIndex,
    required Widget iconWidget,
    VoidCallback? onTap,
  }) {
    final isSelected = _selectedStickerSubTab == subTabIndex;
    return GestureDetector(
      onTap: onTap ??
          () {
            HapticFeedback.selectionClick();
            setState(() {
              _selectedStickerSubTab = subTabIndex;
            });
          },
      child: Container(
        width: 38,
        height: 38,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1F2C34) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isSelected
              ? Border.all(
                  color: subTabIndex == -1
                      ? const Color(0xFFFFC107)
                      : const Color(0xFF00A884),
                  width: 1.5,
                )
              : null,
        ),
        child: Center(
          child: IconTheme(
            data: IconThemeData(
              size: 20,
              color: isSelected
                  ? (subTabIndex == -1
                      ? const Color(0xFFFFC107)
                      : (subTabIndex == 0 ? const Color(0xFF00A884) : Colors.white))
                  : const Color(0xFF8696A0),
            ),
            child: iconWidget,
          ),
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════════════
  // 4. GIF VIEW (Image 3 Reference)
  // ═════════════════════════════════════════════════════════════════════════

  Widget _buildGifsContentView() {
    return ValueListenableBuilder<List<GifItemModel>>(
      valueListenable: StickerService.instance.gifsNotifier,
      builder: (context, adminGifs, _) {
        final allGifs = [...adminGifs, ..._curatedGifs];
        final categories = {'All', 'Trending', 'Funny', 'Love', 'Dancing', 'Shocked', ...allGifs.map((g) => g.category)};

        final filtered = allGifs.where((g) {
          final matchesCategory = _selectedGifCategory == 'All' ||
              g.category.toLowerCase() == _selectedGifCategory.toLowerCase();
          return matchesCategory;
        }).toList();

        return Column(
          children: [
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
                            ? const Color(0xFF00A884)
                            : const Color(0xFF1F2C34),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? Colors.transparent
                              : const Color(0xFF2A3942),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          cat,
                          style: TextStyle(
                            color: isSelected ? Colors.black : Colors.white70,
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
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        "No GIFs found.",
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
                        childAspectRatio: 1.35,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final gif = filtered[i];
                        return RepaintBoundary(
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              widget.onGifSelected?.call(gif);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CachedNetworkImage(
                                    imageUrl: gif.previewUrl.isNotEmpty
                                        ? gif.previewUrl
                                        : gif.url,
                                    fit: BoxFit.cover,
                                    memCacheWidth: 240,
                                    memCacheHeight: 180,
                                    placeholder: (context, url) => const Center(
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white24),
                                      ),
                                    ),
                                    errorWidget: (context, url, error) =>
                                        const Icon(Icons.broken_image_rounded,
                                            color: Colors.white38),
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
                                              Colors.black.withValues(alpha: 0.75),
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

  // ═════════════════════════════════════════════════════════════════════════
  // 5. UNIFIED SEARCH
  // ═════════════════════════════════════════════════════════════════════════

  Widget _buildSearchResultsView() {
    if (_currentTopTab == 0) {
      final query = _searchQuery.toLowerCase().trim();
      final List<String> matching = [];

      if (query.isNotEmpty) {
        // 1. Direct match in emoji keywords
        for (final entry in _emojiKeywords.entries) {
          if (entry.key.contains(query) || query.contains(entry.key)) {
            matching.addAll(entry.value);
          }
        }

        // 2. Category name match
        for (final cat in _emojiCategories) {
          final catName = (cat['name'] as String? ?? '').toLowerCase();
          if (catName.contains(query)) {
            final list = cat['emojis'] as List<String>;
            matching.addAll(list);
          }
        }

        // 3. Direct emoji match (if user pasted or typed unicode)
        for (final cat in _emojiCategories) {
          final list = cat['emojis'] as List<String>;
          for (final e in list) {
            if (e == query) {
              matching.add(e);
            }
          }
        }
      }

      final unique = matching.toSet().toList();

      if (unique.isEmpty) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.search_off_rounded, color: Color(0xFF8696A0), size: 36),
                const SizedBox(height: 8),
                Text(
                  "No emojis found for \"$_searchQuery\"",
                  style: const TextStyle(color: Color(0xFF8696A0), fontSize: 13),
                ),
              ],
            ),
          ),
        );
      }

      return GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
          childAspectRatio: 1.0,
        ),
        itemCount: unique.length,
        itemBuilder: (ctx, i) {
          final emoji = unique[i];
          return InkWell(
            onTap: () => _insertEmoji(emoji),
            onLongPress: () => _showEmojiOptionsSheet(context, emoji),
            borderRadius: BorderRadius.circular(8),
            child: Center(
              child: Text(emoji, style: const TextStyle(fontSize: 26)),
            ),
          );
        },
      );
    }

    if (_currentTopTab == 1) {
      final all = [...StickerService.instance.gifsNotifier.value, ..._curatedGifs];
      final filtered = all
          .where((g) =>
              g.title.toLowerCase().contains(_searchQuery) ||
              g.category.toLowerCase().contains(_searchQuery))
          .toList();

      if (filtered.isEmpty) {
        return const Center(
          child: Text("No GIFs found matching search.",
              style: TextStyle(color: Colors.white54, fontSize: 13)),
        );
      }

      return GridView.builder(
        padding: const EdgeInsets.all(8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: 1.35,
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
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CachedNetworkImage(
                imageUrl: gif.previewUrl.isNotEmpty ? gif.previewUrl : gif.url,
                fit: BoxFit.cover,
                memCacheWidth: 240,
                memCacheHeight: 180,
                errorWidget: (context, url, error) =>
                    const Icon(Icons.broken_image_rounded, color: Colors.white38),
              ),
            ),
          );
        },
      );
    }

    // Sticker Search (Includes User Created, Favorites & Packs)
    final allStickers = <StickerMediaModel>[];
    allStickers.addAll(StickerService.instance.userCreatedStickersNotifier.value);
    for (final pack in StickerService.instance.stickerPacksNotifier.value) {
      allStickers.addAll(pack.stickers);
    }
    allStickers.addAll(StickerService.instance.favoriteStickersNotifier.value);
    final filtered = allStickers
        .where((s) => s.name.toLowerCase().contains(_searchQuery))
        .toSet()
        .toList();

    if (filtered.isEmpty) {
      return const Center(
        child: Text("No stickers found matching search.",
            style: TextStyle(color: Colors.white54, fontSize: 13)),
      );
    }

    return _buildStickerGridView(filtered);
  }

  static final List<GifItemModel> _curatedGifs = [
    GifItemModel(
      id: 'gif_ronaldo',
      title: 'Celebration Siuuu',
      category: 'Trending',
      url: 'https://media.giphy.com/media/r1IMdmkhUcpUXEYOtY/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/r1IMdmkhUcpUXEYOtY/200w.gif',
    ),
    GifItemModel(
      id: 'gif_high_five',
      title: 'Let\'s Bash High Five',
      category: 'Trending',
      url: 'https://media.giphy.com/media/3oEjHV0z8S7WM4MwnK/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/3oEjHV0z8S7WM4MwnK/200w.gif',
    ),
    GifItemModel(
      id: 'gif_cat_vibing',
      title: 'Cat Vibing Jam',
      category: 'Dancing',
      url: 'https://media.giphy.com/media/jpbnoe3UIa8TU8LM13/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/jpbnoe3UIa8TU8LM13/200w.gif',
    ),
    GifItemModel(
      id: 'gif_mind_blown',
      title: 'Mind Blown',
      category: 'Shocked',
      url: 'https://media.giphy.com/media/26ufdipQqU2lhNA4g/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/26ufdipQqU2lhNA4g/200w.gif',
    ),
    GifItemModel(
      id: 'gif_laughing',
      title: 'ROFL Laughing',
      category: 'Funny',
      url: 'https://media.giphy.com/media/10JhviFuU2gWD6/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/10JhviFuU2gWD6/200w.gif',
    ),
    GifItemModel(
      id: 'gif_thumbs_up',
      title: 'Thumbs Up Cool',
      category: 'Trending',
      url: 'https://media.giphy.com/media/111ebonMs90YLu/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/111ebonMs90YLu/200w.gif',
    ),
    GifItemModel(
      id: 'gif_applause',
      title: 'Round of Applause',
      category: 'Trending',
      url: 'https://media.giphy.com/media/BPJmthQ3YRwD6QqcVD/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/BPJmthQ3YRwD6QqcVD/200w.gif',
    ),
    GifItemModel(
      id: 'gif_love_hug',
      title: 'Warm Hug Love',
      category: 'Love',
      url: 'https://media.giphy.com/media/PHZ7vmgzWLnjq/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/PHZ7vmgzWLnjq/200w.gif',
    ),
    GifItemModel(
      id: 'gif_dancing',
      title: 'Party Dance',
      category: 'Dancing',
      url: 'https://media.giphy.com/media/blSTtZehjAZ8I/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/blSTtZehjAZ8I/200w.gif',
    ),
    GifItemModel(
      id: 'gif_shocked',
      title: 'Shocked Face',
      category: 'Shocked',
      url: 'https://media.giphy.com/media/5VKbvrjxpVJCM/giphy.gif',
      previewUrl: 'https://media.giphy.com/media/5VKbvrjxpVJCM/200w.gif',
    ),
  ];
}

class StickerMediaModel {
  final String id;
  final String url;
  final String name;
  final bool isAnimated;
  final int width;
  final int height;

  StickerMediaModel({
    required this.id,
    required this.url,
    this.name = '',
    this.isAnimated = false,
    this.width = 512,
    this.height = 512,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'url': url,
      'name': name,
      'isAnimated': isAnimated,
      'width': width,
      'height': height,
    };
  }

  factory StickerMediaModel.fromMap(Map<String, dynamic> map) {
    return StickerMediaModel(
      id: map['id']?.toString() ?? '',
      url: map['url']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      isAnimated: map['isAnimated'] == true ||
          (map['url']?.toString().toLowerCase().endsWith('.gif') ?? false) ||
          (map['url']?.toString().toLowerCase().endsWith('.webp') ?? false),
      width: int.tryParse(map['width']?.toString() ?? '512') ?? 512,
      height: int.tryParse(map['height']?.toString() ?? '512') ?? 512,
    );
  }
}

class StickerPackModel {
  final String id;
  final String name;
  final String category;
  final String iconUrl;
  final bool isAnimated;
  final List<StickerMediaModel> stickers;
  final DateTime createdAt;

  StickerPackModel({
    required this.id,
    required this.name,
    this.category = 'General',
    this.iconUrl = '',
    this.isAnimated = false,
    this.stickers = const [],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'iconUrl': iconUrl,
      'isAnimated': isAnimated,
      'stickers': stickers.map((s) => s.toMap()).toList(),
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }

  factory StickerPackModel.fromMap(Map<String, dynamic> map) {
    final rawStickers = map['stickers'] as List<dynamic>? ?? [];
    return StickerPackModel(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      category: map['category']?.toString() ?? 'General',
      iconUrl: map['iconUrl']?.toString() ?? '',
      isAnimated: map['isAnimated'] == true,
      stickers: rawStickers
          .map((s) => StickerMediaModel.fromMap(Map<String, dynamic>.from(s)))
          .toList(),
      createdAt: map['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              int.tryParse(map['createdAt'].toString()) ?? 0)
          : DateTime.now(),
    );
  }
}

class GifItemModel {
  final String id;
  final String title;
  final String category;
  final String url;
  final String previewUrl;
  final int width;
  final int height;
  final DateTime createdAt;

  GifItemModel({
    required this.id,
    required this.title,
    this.category = 'Trending',
    required this.url,
    this.previewUrl = '',
    this.width = 300,
    this.height = 200,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'category': category,
      'url': url,
      'previewUrl': previewUrl.isNotEmpty ? previewUrl : url,
      'width': width,
      'height': height,
      'createdAt': createdAt.millisecondsSinceEpoch,
    };
  }

  factory GifItemModel.fromMap(Map<String, dynamic> map) {
    final url = map['url']?.toString() ?? '';
    final preview = map['previewUrl']?.toString() ?? '';
    return GifItemModel(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      category: map['category']?.toString() ?? 'Trending',
      url: url,
      previewUrl: preview.isNotEmpty ? preview : url,
      width: int.tryParse(map['width']?.toString() ?? '300') ?? 300,
      height: int.tryParse(map['height']?.toString() ?? '200') ?? 200,
      createdAt: map['createdAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              int.tryParse(map['createdAt'].toString()) ?? 0)
          : DateTime.now(),
    );
  }
}

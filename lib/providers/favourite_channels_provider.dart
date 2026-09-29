import 'package:flutter/material.dart';
import '../models/channel_model.dart';
import '../services/favourite_channels_service.dart';

class FavouriteChannelsProvider extends ChangeNotifier {
  List<ChannelModel> _favourites = [];
  bool _isLoaded = false;

  List<ChannelModel> get favourites => _favourites;
  bool get isLoaded => _isLoaded;

  bool isFavourite(ChannelModel channel) {
    return _favourites.any((f) => f.streamUrl == channel.streamUrl);
  }

  /// Load from local cache
  Future<void> load(String userId) async {
    final local = await FavouriteChannelsService.loadLocal();
    _favourites = local;
    _isLoaded = true;
    notifyListeners();
  }

  /// Toggle favourite — add or remove
  Future<void> toggle(String userId, ChannelModel channel) async {
    final isCurrentlyFav = isFavourite(channel);

    if (isCurrentlyFav) {
      _favourites.removeWhere((f) => f.streamUrl == channel.streamUrl);
    } else {
      _favourites.insert(0, channel);
    }

    notifyListeners();

    // Persist locally
    await FavouriteChannelsService.saveLocal(_favourites);
  }
}

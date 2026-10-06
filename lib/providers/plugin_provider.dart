import 'package:flutter/material.dart';
import '../models/plugin_model.dart';
import '../services/plugin_service.dart';

class PluginProvider extends ChangeNotifier {
  final PluginService _service = PluginService.instance;

  bool _isLoading = false;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  List<PluginModel> get installedPlugins => _service.installedPlugins;
  List<PluginModel> get activePlugins => _service.activePlugins;
  List<PluginModel> get disabledPlugins => _service.disabledPlugins;
  int get activeCount => activePlugins.length;
  int get installedCount => installedPlugins.length;
  bool isPluginActive(String id) => _service.isPluginActive(id);
  bool isInstalled(String id) => _service.isPluginInstalled(id);
  List<PluginModel> get availablePlugins => _service.getAvailablePlugins();
  List<PluginRepositoryModel> get repositories => _service.loadedRepositories;
  List<String> get repositoryUrls => _service.repositoryUrls;

  PluginProvider() {
    init();
  }

  Future<void> init() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _service.init();
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _service.refreshRepositories();
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> installPlugin(PluginModel plugin) async {
    _isLoading = true;
    notifyListeners();
    final res = await _service.installPlugin(plugin);
    _isLoading = false;
    notifyListeners();
    return res;
  }

  Future<void> uninstallPlugin(String pluginId) async {
    await _service.uninstallPlugin(pluginId);
    notifyListeners();
  }

  Future<void> togglePlugin(String pluginId, bool enabled) async {
    await _service.togglePlugin(pluginId, enabled);
    notifyListeners();
  }

  Future<bool> addRepository(String url) async {
    _isLoading = true;
    notifyListeners();
    final success = await _service.addRepository(url);
    _isLoading = false;
    notifyListeners();
    return success;
  }

  Future<void> removeRepository(String url) async {
    await _service.removeRepository(url);
    notifyListeners();
  }

  Future<bool> importFromJson(String json) async {
    _isLoading = true;
    notifyListeners();
    final success = await _service.importPluginFromJson(json);
    _isLoading = false;
    notifyListeners();
    return success;
  }

  Future<bool> importFromUrl(String url) async {
    _isLoading = true;
    notifyListeners();
    final success = await _service.importPluginFromUrl(url);
    _isLoading = false;
    notifyListeners();
    return success;
  }

  // ── Admin Controls ────────────────────────────────────────────────────────

  Set<String> get verifiedPluginIds => _service.verifiedPluginIds;
  Set<String> get featuredPluginIds => _service.featuredPluginIds;
  Set<String> get blacklistedPluginIds => _service.blacklistedPluginIds;
  List<PluginModel> get adminCustomPlugins => _service.adminCustomPlugins;

  Future<void> setPluginVerified(String id, bool verify) async {
    await _service.setPluginVerified(id, verify);
    notifyListeners();
  }

  Future<void> setPluginFeatured(String id, bool feature) async {
    await _service.setPluginFeatured(id, feature);
    notifyListeners();
  }

  Future<void> setPluginBlacklisted(String id, bool blacklist) async {
    await _service.setPluginBlacklisted(id, blacklist);
    notifyListeners();
  }

  Future<void> saveAdminCustomPlugin(PluginModel plugin) async {
    _isLoading = true;
    notifyListeners();
    await _service.saveAdminCustomPlugin(plugin);
    _isLoading = false;
    notifyListeners();
  }

  Future<void> deleteAdminCustomPlugin(String id) async {
    _isLoading = true;
    notifyListeners();
    await _service.deleteAdminCustomPlugin(id);
    _isLoading = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>> dryRunTestPlugin(PluginModel plugin, String input) async {
    return await _service.dryRunTestPlugin(plugin, input);
  }
}

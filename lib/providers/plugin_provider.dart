import 'package:flutter/material.dart';
import '../models/plugin_model.dart';
import '../services/plugin_service.dart';

class PluginProvider extends ChangeNotifier {
  final PluginService _service = PluginService.instance;

  bool _isLoading = false;
  String? _errorMessage;

  final Set<String> _installingPluginIds = {};
  final Set<String> _uninstallingPluginIds = {};
  final Set<String> _removingRepoUrls = {};

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  bool isPluginInstalling(String id) => _installingPluginIds.contains(id);
  bool isPluginUninstalling(String id) => _uninstallingPluginIds.contains(id);
  bool isPluginBusy(String id) =>
      _installingPluginIds.contains(id) || _uninstallingPluginIds.contains(id);
  bool isRepoRemoving(String url) => _removingRepoUrls.contains(url);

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
    if (_installingPluginIds.contains(plugin.id)) return false;
    _installingPluginIds.add(plugin.id);
    notifyListeners();
    try {
      final res = await _service.installPlugin(plugin);
      return res;
    } finally {
      _installingPluginIds.remove(plugin.id);
      notifyListeners();
    }
  }

  Future<void> uninstallPlugin(String pluginId) async {
    if (_uninstallingPluginIds.contains(pluginId)) return;
    _uninstallingPluginIds.add(pluginId);
    notifyListeners();
    try {
      await _service.uninstallPlugin(pluginId);
    } finally {
      _uninstallingPluginIds.remove(pluginId);
      notifyListeners();
    }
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
    if (_removingRepoUrls.contains(url)) return;
    _removingRepoUrls.add(url);
    notifyListeners();
    try {
      await _service.removeRepository(url);
    } finally {
      _removingRepoUrls.remove(url);
      notifyListeners();
    }
  }

  Future<bool> importFromJson(String json) async {
    final success = await _service.importPluginFromJson(json);
    notifyListeners();
    return success;
  }

  Future<bool> importFromUrl(String url) async {
    final success = await _service.importPluginFromUrl(url);
    notifyListeners();
    return success;
  }

  /// Adds a custom website plugin using only its Name and URL
  Future<PluginModel?> addQuickWebsitePlugin({
    required String name,
    required String url,
    String? category,
    bool is18Plus = false,
  }) async {
    _isLoading = true;
    notifyListeners();
    try {
      final plugin = await _service.createAndInstallWebsitePlugin(
        name: name,
        url: url,
        category: category,
        is18Plus: is18Plus,
      );
      return plugin;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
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

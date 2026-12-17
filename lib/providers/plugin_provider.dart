import 'package:flutter/material.dart';
import '../models/plugin_model.dart';
import '../services/plugin_service.dart';

class PluginProvider extends ChangeNotifier {
  final PluginService _service;

  bool _isLoading = false;
  String? _errorMessage;
  bool _disposed = false;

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

  PluginProvider({PluginService? service, bool autoInit = true})
      : _service = service ?? PluginService.instance {
    if (autoInit) {
      Future.microtask(init);
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> init() async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      await _service.init();
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> refresh() async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      await _service.refreshRepositories();
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<bool> installPlugin(PluginModel plugin) async {
    if (_installingPluginIds.contains(plugin.id)) return false;
    _errorMessage = null;
    _installingPluginIds.add(plugin.id);
    _safeNotify();
    try {
      final res = await _service.installPlugin(plugin);
      return res;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _installingPluginIds.remove(plugin.id);
      _safeNotify();
    }
  }

  Future<void> uninstallPlugin(String pluginId) async {
    if (_uninstallingPluginIds.contains(pluginId)) return;
    _errorMessage = null;
    _uninstallingPluginIds.add(pluginId);
    _safeNotify();
    try {
      await _service.uninstallPlugin(pluginId);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _uninstallingPluginIds.remove(pluginId);
      _safeNotify();
    }
  }

  Future<void> togglePlugin(String pluginId, bool enabled) async {
    _errorMessage = null;
    try {
      await _service.togglePlugin(pluginId, enabled);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _safeNotify();
    }
  }

  Future<bool> addRepository(String url) async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      final success = await _service.addRepository(url);
      return success;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> removeRepository(String url) async {
    if (_removingRepoUrls.contains(url)) return;
    _errorMessage = null;
    _removingRepoUrls.add(url);
    _safeNotify();
    try {
      await _service.removeRepository(url);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _removingRepoUrls.remove(url);
      _safeNotify();
    }
  }

  Future<bool> importFromJson(String json) async {
    _errorMessage = null;
    try {
      final success = await _service.importPluginFromJson(json);
      return success;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _safeNotify();
    }
  }

  Future<bool> importFromUrl(String url) async {
    _errorMessage = null;
    try {
      final success = await _service.importPluginFromUrl(url);
      return success;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    } finally {
      _safeNotify();
    }
  }

  /// Adds a custom website plugin using only its Name and URL
  Future<PluginModel?> addQuickWebsitePlugin({
    required String name,
    required String url,
    String? category,
    bool is18Plus = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      final plugin = await _service.createAndInstallWebsitePlugin(
        name: name,
        url: url,
        category: category,
        is18Plus: is18Plus,
      );
      return plugin;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  // ── Admin Controls ────────────────────────────────────────────────────────

  Set<String> get verifiedPluginIds => _service.verifiedPluginIds;
  Set<String> get featuredPluginIds => _service.featuredPluginIds;
  Set<String> get blacklistedPluginIds => _service.blacklistedPluginIds;
  List<PluginModel> get adminCustomPlugins => _service.adminCustomPlugins;

  Future<void> setPluginVerified(String id, bool verify) async {
    _errorMessage = null;
    try {
      await _service.setPluginVerified(id, verify);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _safeNotify();
    }
  }

  Future<void> setPluginFeatured(String id, bool feature) async {
    _errorMessage = null;
    try {
      await _service.setPluginFeatured(id, feature);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _safeNotify();
    }
  }

  Future<void> setPluginBlacklisted(String id, bool blacklist) async {
    _errorMessage = null;
    try {
      await _service.setPluginBlacklisted(id, blacklist);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _safeNotify();
    }
  }

  Future<void> saveAdminCustomPlugin(PluginModel plugin) async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      await _service.saveAdminCustomPlugin(plugin);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> deleteAdminCustomPlugin(String id) async {
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      await _service.deleteAdminCustomPlugin(id);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<Map<String, dynamic>> dryRunTestPlugin(PluginModel plugin, String input) async {
    return await _service.dryRunTestPlugin(plugin, input);
  }
}

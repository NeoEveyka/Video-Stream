import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../services/domain_resolver_service.dart';
import '../../services/cloudflare_db_service.dart';
import '../../utils/constants.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';

class AdminHotPicCdnScreen extends StatefulWidget {
  const AdminHotPicCdnScreen({super.key});

  @override
  State<AdminHotPicCdnScreen> createState() => _AdminHotPicCdnScreenState();
}

class _AdminHotPicCdnScreenState extends State<AdminHotPicCdnScreen> {
  final TextEditingController _cdnDomainController = TextEditingController();
  final TextEditingController _webDomainController = TextEditingController();

  bool _autoDiscoveryEnabled = true;
  bool _isSaving = false;
  bool _isScanning = false;
  List<MirrorProbeResult> _probeResults = [];

  @override
  void initState() {
    super.initState();
    _loadCurrentConfig();
  }

  void _loadCurrentConfig() {
    _cdnDomainController.text = DomainResolverService.activeCdnDomain;
    _webDomainController.text = DomainResolverService.activeWebDomain;
    _autoDiscoveryEnabled = DomainResolverService.isAutoDiscoveryEnabled;
  }

  @override
  void dispose() {
    _cdnDomainController.dispose();
    _webDomainController.dispose();
    super.dispose();
  }

  Future<void> _saveConfig() async {
    final cdn = _cdnDomainController.text.trim();
    final web = _webDomainController.text.trim();

    if (cdn.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("⚠️ CDN Domain cannot be empty"),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await DomainResolverService.saveDiscoveredDomain(
        cdn,
        updatedBy: 'admin',
        webDomain: web.isNotEmpty ? web : null,
      );

      await CloudflareDbService.instance.updateHotPicCdnConfig(
        activeCdnDomain: cdn,
        activeWebDomain: web.isNotEmpty ? web : null,
        autoDiscoveryEnabled: _autoDiscoveryEnabled,
        updatedBy: 'admin',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("✅ Domain updated & broadcast to all users: $cdn"),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("❌ Failed to save domain: $e"),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _runMirrorScan() async {
    setState(() {
      _isScanning = true;
      _probeResults.clear();
    });

    try {
      final results = await DomainResolverService.probeAllMirrors();
      if (mounted) {
        setState(() {
          _probeResults = results;
          _isScanning = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isScanning = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Scan error: $e"),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  void _applyMirror(String mirrorUrl) {
    setState(() {
      _cdnDomainController.text = mirrorUrl;
    });
    _saveConfig();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(
          "HotPic CDN & Domain Manager",
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 17,
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14, top: 12, bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_tethering_rounded, color: AppColors.success, size: 14),
                const SizedBox(width: 5),
                Text(
                  "CLOUD SYNC",
                  style: TextStyle(
                    color: AppColors.success,
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: StreamBuilder<Map<String, dynamic>>(
        stream: CloudflareDbService.instance.getHotPicCdnConfigStream(),
        builder: (context, snapshot) {
          final cloudData = snapshot.data ?? {};
          final currentCloudCdn = cloudData['activeCdnDomain'] ?? DomainResolverService.activeCdnDomain;
          final updatedBy = cloudData['updatedBy'] ?? DomainResolverService.lastUpdatedBy;
          final lastUpdatedTimestamp = cloudData['lastUpdated'];

          String formattedTime = "Recently";
          if (lastUpdatedTimestamp != null && lastUpdatedTimestamp is DateTime) {
            formattedTime = DateFormat('dd MMM, hh:mm a').format(lastUpdatedTimestamp);
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── 1. Active Live Domain Status Card ────────────────────────
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF0D9488).withValues(alpha: 0.25),
                        AppColors.surface,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF0D9488).withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D9488).withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.bolt_rounded, color: Color(0xFF2DD4BF), size: 22),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Current Active Playing CDN",
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  "All user video streams use this domain",
                                  style: TextStyle(
                                    color: Colors.white38,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              "LIVE ACTIVE",
                              style: TextStyle(
                                color: AppColors.success,
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.link_rounded, color: Color(0xFF2DD4BF), size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: SelectableText(
                                currentCloudCdn,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy_rounded, color: Colors.white54, size: 18),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: currentCloudCdn));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text("Domain copied to clipboard")),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            updatedBy == 'admin' ? Icons.admin_panel_settings_rounded : Icons.auto_awesome_rounded,
                            color: updatedBy == 'admin' ? Colors.amber : const Color(0xFF2DD4BF),
                            size: 14,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            updatedBy == 'admin'
                                ? "Manually set by Superadmin ($formattedTime)"
                                : "Auto-discovered & synced from active user stream ($formattedTime)",
                            style: const TextStyle(color: Colors.white60, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // ── 2. Configuration Settings Form ───────────────────────────
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Set Playing Domain (Manual Override)",
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Videos saved as /uploads/YYYY/MM/DD/... will be prefixed with this domain during playback.",
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                      ),
                      const SizedBox(height: 16),
                      CustomTextField(
                        label: "HotPic CDN Domain (e.g. https://cdn1.kiwi100.space)",
                        hint: "https://cdn1.kiwi100.space",
                        controller: _cdnDomainController,
                        prefixIcon: Icons.dns_rounded,
                      ),
                      const SizedBox(height: 14),
                      CustomTextField(
                        label: "HotPic Web Album Domain (e.g. https://hotpic1.cc)",
                        hint: "https://hotpic1.cc",
                        controller: _webDomainController,
                        prefixIcon: Icons.language_rounded,
                      ),
                      const SizedBox(height: 14),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          "Auto-Discover & Save Live Mirror",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          "When any user extracts or plays a video on a working mirror, automatically save & update all users.",
                          style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                        ),
                        value: _autoDiscoveryEnabled,
                        activeThumbColor: AppColors.primary,
                        onChanged: (val) {
                          setState(() => _autoDiscoveryEnabled = val);
                        },
                      ),
                      const SizedBox(height: 16),
                      PrimaryGradientButton(
                        text: _isSaving ? "Broadcasting Domain..." : "Save & Sync to All Users",
                        icon: Icons.cloud_upload_rounded,
                        isLoading: _isSaving,
                        onPressed: _saveConfig,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // ── 3. Live Mirror Health & Latency Scanner ──────────────────
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Live Mirror Speed Scanner",
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                "Ping all candidate CDN domains in real-time",
                                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                              ),
                            ],
                          ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: _isScanning
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.radar_rounded, size: 16, color: Colors.white),
                            label: Text(
                              _isScanning ? "Scanning..." : "Scan Now",
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                            onPressed: _isScanning ? null : _runMirrorScan,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (_probeResults.isEmpty && !_isScanning)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: const Center(
                            child: Column(
                              children: [
                                Icon(Icons.speed_rounded, color: Colors.white30, size: 36),
                                SizedBox(height: 8),
                                Text(
                                  "Tap 'Scan Now' to test ping latency for all CDN mirrors",
                                  style: TextStyle(color: Colors.white54, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _probeResults.length,
                          separatorBuilder: (context, index) => const Divider(color: Colors.white10, height: 1),
                          itemBuilder: (context, idx) {
                            final probe = _probeResults[idx];
                            final isCurrent = probe.domain == currentCloudCdn;

                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              leading: Icon(
                                probe.isReachable ? Icons.check_circle_rounded : Icons.cancel_rounded,
                                color: probe.isReachable ? AppColors.success : AppColors.danger,
                                size: 22,
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      probe.domain,
                                      style: TextStyle(
                                        color: isCurrent ? AppColors.primaryLight : AppColors.textPrimary,
                                        fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  if (isCurrent)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        "CURRENT",
                                        style: TextStyle(
                                          color: AppColors.primaryLight,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              subtitle: Text(
                                probe.isReachable
                                    ? "⚡ Latency: ${probe.latencyMs} ms  (HTTP ${probe.statusCode})"
                                    : "Offline / Blocked",
                                style: TextStyle(
                                  color: probe.isReachable ? Colors.white60 : AppColors.danger,
                                  fontSize: 11,
                                ),
                              ),
                              trailing: probe.isReachable && !isCurrent
                                  ? OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF2DD4BF),
                                        side: const BorderSide(color: Color(0xFF2DD4BF)),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      onPressed: () => _applyMirror(probe.domain),
                                      child: const Text("Use This", style: TextStyle(fontSize: 11)),
                                    )
                                  : null,
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

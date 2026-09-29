import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../../providers/watch_party_provider.dart';
import '../../../utils/constants.dart';

class AudioDeviceSelectorSheet {
  /// Show Audio Output (Speaker / Earpiece / Bluetooth / Headphones) Selector
  static Future<void> showAudioOutputSelector(
    BuildContext context,
    WatchPartyProvider provider,
  ) async {
    final List<MediaDeviceInfo> devices = await provider.getAudioOutputs();

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle bar
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Header Row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.volume_up_rounded, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Audio Output / Speaker",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              "Select speaker, earpiece, or bluetooth",
                              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // If WebRTC devices detected
                    if (devices.isNotEmpty)
                      ...devices.map((d) {
                        final isSelected = provider.selectedAudioOutputId == d.deviceId ||
                            (provider.selectedAudioOutputId == null &&
                                provider.isSpeakerOn &&
                                d.label.toLowerCase().contains('speaker'));
                        return _buildDeviceTile(
                          icon: _getOutputIcon(d.label),
                          title: d.label.isNotEmpty ? d.label : "Audio Output (${d.deviceId.substring(0, 4)})",
                          subtitle: _getDeviceCategory(d.label, isInput: false),
                          isSelected: isSelected,
                          onTap: () async {
                            await provider.selectAudioOutput(d.deviceId);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          },
                        );
                      })
                    else ...[
                      // Built-in Reliable Fallbacks
                      _buildDeviceTile(
                        icon: Icons.volume_up_rounded,
                        title: "Phone Speaker",
                        subtitle: "Loud speakerphone output",
                        isSelected: provider.isSpeakerOn,
                        onTap: () {
                          if (!provider.isSpeakerOn) provider.toggleSpeaker();
                          Navigator.of(ctx).pop();
                        },
                      ),
                      _buildDeviceTile(
                        icon: Icons.phone_in_talk_rounded,
                        title: "Phone Earpiece",
                        subtitle: "Internal call receiver",
                        isSelected: !provider.isSpeakerOn,
                        onTap: () {
                          if (provider.isSpeakerOn) provider.toggleSpeaker();
                          Navigator.of(ctx).pop();
                        },
                      ),
                      _buildDeviceTile(
                        icon: Icons.bluetooth_audio_rounded,
                        title: "Bluetooth / External Audio",
                        subtitle: "Connected wireless headphones or speaker",
                        isSelected: false,
                        onTap: () {
                          provider.toggleSpeaker();
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Show Audio Input (Microphone / Bluetooth Mic / Headset Mic) Selector
  static Future<void> showAudioInputSelector(
    BuildContext context,
    WatchPartyProvider provider,
  ) async {
    final List<MediaDeviceInfo> devices = await provider.getAudioInputs();

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle bar
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Header Row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.tealAccent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.tealAccent.withValues(alpha: 0.4)),
                          ),
                          child: const Icon(Icons.mic_rounded, color: Colors.tealAccent, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Microphone / Audio Input",
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              "Select active mic for call",
                              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // If WebRTC devices detected
                    if (devices.isNotEmpty)
                      ...devices.map((d) {
                        final isSelected = provider.selectedAudioInputId == d.deviceId ||
                            (provider.selectedAudioInputId == null && devices.first == d);
                        return _buildDeviceTile(
                          icon: _getInputIcon(d.label),
                          title: d.label.isNotEmpty ? d.label : "Microphone (${d.deviceId.substring(0, 4)})",
                          subtitle: _getDeviceCategory(d.label, isInput: true),
                          isSelected: isSelected,
                          onTap: () async {
                            await provider.selectAudioInput(d.deviceId);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                          },
                        );
                      })
                    else ...[
                      // Built-in Fallbacks
                      _buildDeviceTile(
                        icon: Icons.mic_rounded,
                        title: "Built-in Microphone",
                        subtitle: "Phone primary internal mic",
                        isSelected: true,
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                      _buildDeviceTile(
                        icon: Icons.bluetooth_rounded,
                        title: "Bluetooth / Headset Mic",
                        subtitle: "Wireless headset or wired microphone",
                        isSelected: false,
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  static Widget _buildDeviceTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected ? AppColors.primaryLight : Colors.white10,
          width: isSelected ? 1.4 : 1.0,
        ),
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isSelected ? AppColors.primaryLight.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.06),
          ),
          child: Icon(
            icon,
            color: isSelected ? AppColors.primaryLight : Colors.white70,
            size: 20,
          ),
        ),
        title: Text(
          title,
          style: TextStyle(
            color: Colors.white,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            fontSize: 13.5,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            color: isSelected ? AppColors.primaryLight.withValues(alpha: 0.8) : AppColors.textMuted,
            fontSize: 11,
          ),
        ),
        trailing: isSelected
            ? Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.success,
                ),
                child: const Icon(Icons.check_rounded, color: Colors.white, size: 14),
              )
            : null,
      ),
    );
  }

  static IconData _getOutputIcon(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('bluetooth') || lower.contains('bt') || lower.contains('airpod') || lower.contains('buds')) {
      return Icons.bluetooth_audio_rounded;
    }
    if (lower.contains('headset') || lower.contains('headphone') || lower.contains('wired')) {
      return Icons.headphones_rounded;
    }
    if (lower.contains('speaker')) {
      return Icons.volume_up_rounded;
    }
    if (lower.contains('earpiece') || lower.contains('receiver') || lower.contains('phone')) {
      return Icons.phone_in_talk_rounded;
    }
    return Icons.speaker_rounded;
  }

  static IconData _getInputIcon(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('bluetooth') || lower.contains('bt') || lower.contains('airpod') || lower.contains('buds')) {
      return Icons.bluetooth_rounded;
    }
    if (lower.contains('headset') || lower.contains('wired')) {
      return Icons.headset_mic_rounded;
    }
    return Icons.mic_rounded;
  }

  static String _getDeviceCategory(String label, {required bool isInput}) {
    final lower = label.toLowerCase();
    if (lower.contains('bluetooth') || lower.contains('bt') || lower.contains('airpod') || lower.contains('buds')) {
      return "Wireless Bluetooth Audio Device";
    }
    if (lower.contains('headset') || lower.contains('wired')) {
      return "Wired Headset Connection";
    }
    if (lower.contains('speaker')) {
      return "Built-in Speakerphone";
    }
    if (lower.contains('earpiece') || lower.contains('receiver')) {
      return "Internal Phone Receiver";
    }
    return isInput ? "Built-in Microphone" : "Default Audio Output";
  }
}

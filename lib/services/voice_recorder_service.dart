import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:record/record.dart';

class VoiceRecordResult {
  final String filePath;
  final int durationSeconds;
  final List<int> bytes;

  VoiceRecordResult({
    required this.filePath,
    required this.durationSeconds,
    required this.bytes,
  });
}

class VoiceRecorderService {
  static final AudioRecorder _audioRecorder = AudioRecorder();
  static bool _isRecording = false;
  static bool get isRecording => _isRecording;
  static bool _isPaused = false;
  static bool get isPaused => _isPaused;
  static String? _currentRecordingPath;
  static DateTime? _recordStartTime;

  /// Check if Microphone recording permission is granted
  static Future<bool> hasPermission() async {
    try {
      return await _audioRecorder.hasPermission();
    } catch (e) {
      debugPrint("VoiceRecorder hasPermission error: $e");
      return false;
    }
  }

  /// Request microphone permission
  static Future<bool> requestPermission() async {
    try {
      return await _audioRecorder.hasPermission();
    } catch (e) {
      debugPrint("VoiceRecorder requestPermission error: $e");
      return false;
    }
  }

  /// Start recording voice note (AAC in M4A container - crisp & universal)
  static Future<bool> startRecording() async {
    try {
      final hasPerm = await _audioRecorder.hasPermission();
      if (!hasPerm) {
        debugPrint("VoiceRecorder: Permission not granted");
        return false;
      }

      final tempDir = await getTemporaryDirectory();
      final fileName = "voice_${DateTime.now().millisecondsSinceEpoch}.m4a";
      final filePath = p.join(tempDir.path, fileName);
      _currentRecordingPath = filePath;

      const config = RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 44100,
      );

      await _audioRecorder.start(config, path: filePath);
      _recordStartTime = DateTime.now();
      _isRecording = true;
      _isPaused = false;
      debugPrint("VoiceRecorder: Started recording to $filePath");
      return true;
    } catch (e) {
      debugPrint("VoiceRecorder startRecording error: $e");
      _isRecording = false;
      _isPaused = false;
      return false;
    }
  }

  /// Pause current active recording
  static Future<bool> pauseRecording() async {
    if (!_isRecording || _isPaused) return false;
    try {
      await _audioRecorder.pause();
      _isPaused = true;
      debugPrint("VoiceRecorder: Paused recording");
      return true;
    } catch (e) {
      debugPrint("VoiceRecorder pauseRecording error: $e");
      return false;
    }
  }

  /// Resume paused recording
  static Future<bool> resumeRecording() async {
    if (!_isRecording || !_isPaused) return false;
    try {
      await _audioRecorder.resume();
      _isPaused = false;
      debugPrint("VoiceRecorder: Resumed recording");
      return true;
    } catch (e) {
      debugPrint("VoiceRecorder resumeRecording error: $e");
      return false;
    }
  }

  /// Stop recording and get recorded audio bytes and duration
  static Future<VoiceRecordResult?> stopRecording() async {
    if (!_isRecording) return null;
    try {
      final path = await _audioRecorder.stop();
      _isRecording = false;
      _isPaused = false;
      final finalPath = path ?? _currentRecordingPath;

      int durationSecs = 1;
      if (_recordStartTime != null) {
        durationSecs = DateTime.now().difference(_recordStartTime!).inSeconds.clamp(1, 1800);
      }

      if (finalPath != null && finalPath.isNotEmpty) {
        final file = File(finalPath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) {
            debugPrint("VoiceRecorder: Stopped. Size = ${bytes.length} bytes, Duration = ${durationSecs}s");
            return VoiceRecordResult(
              filePath: finalPath,
              durationSeconds: durationSecs,
              bytes: bytes,
            );
          }
        }
      }
      return null;
    } catch (e) {
      debugPrint("VoiceRecorder stopRecording error: $e");
      _isRecording = false;
      _isPaused = false;
      return null;
    }
  }

  /// Cancel and delete current recording
  static Future<void> cancelRecording() async {
    if (!_isRecording) return;
    try {
      _isRecording = false;
      _isPaused = false;
      final path = await _audioRecorder.stop();
      final filePath = path ?? _currentRecordingPath;
      if (filePath != null) {
        final f = File(filePath);
        if (await f.exists()) {
          await f.delete();
        }
      }
      debugPrint("VoiceRecorder: Recording cancelled and discarded");
    } catch (e) {
      debugPrint("VoiceRecorder cancelRecording error: $e");
    }
  }

  /// Get amplitude stream for dynamic live waveform visualization
  static Stream<Amplitude> getAmplitudeStream() {
    return _audioRecorder.onAmplitudeChanged(const Duration(milliseconds: 100));
  }
}

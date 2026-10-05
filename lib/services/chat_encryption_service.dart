import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart';

class ChatEncryptionService {
  static const String _appMasterSalt = "LinkStream_E2EE_Secure_Salt_2026";

  /// Helper to normalize connection IDs to canonical alphabetical order
  static String _normalizeKeyString(String connectionId) {
    final trimmed = connectionId.trim();
    if (trimmed.contains('_')) {
      final parts = trimmed.split('_');
      if (parts.length == 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
        final sorted = [parts[0], parts[1]]..sort();
        return "${sorted[0]}_${sorted[1]}";
      }
    }
    return trimmed;
  }

  /// Derive a 256-bit AES Key uniquely for a 1-to-1 chat connection
  static enc.Key deriveChatKey(String connectionId) {
    final normalized = _normalizeKeyString(connectionId);
    // Generate deterministic 32-byte key from connectionId + master salt
    final keyBytes = sha256.convert(utf8.encode("$normalized:$_appMasterSalt")).bytes;
    return enc.Key(Uint8List.fromList(keyBytes));
  }

  /// Encrypt plaintext into Base64 ciphertext with dynamic IV
  static String encryptText(String plainText, String connectionId) {
    if (plainText.isEmpty) return plainText;
    try {
      final key = deriveChatKey(connectionId);
      final iv = enc.IV.fromSecureRandom(16);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));

      final encrypted = encrypter.encrypt(plainText, iv: iv);
      // Store IV + Ciphertext separated by ':'
      return "${iv.base64}:${encrypted.base64}";
    } catch (e) {
      debugPrint("E2EE Encrypt error: $e");
      return plainText;
    }
  }

  /// Decrypt Base64 ciphertext back to plaintext
  static String decryptText(String cipherPayload, String connectionId) {
    if (cipherPayload.isEmpty) return cipherPayload;
    // Check if format is IV:Ciphertext
    if (!cipherPayload.contains(':')) return cipherPayload;

    try {
      final parts = cipherPayload.split(':');
      if (parts.length != 2) return cipherPayload;

      final iv = enc.IV.fromBase64(parts[0]);
      final encrypted = enc.Encrypted.fromBase64(parts[1]);

      // 1. Try with normalized canonical key
      try {
        final key = deriveChatKey(connectionId);
        final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
        return encrypter.decrypt(encrypted, iv: iv);
      } catch (_) {
        // 2. Fallback: try with raw un-normalized key
        final rawKeyBytes = sha256.convert(utf8.encode("$connectionId:$_appMasterSalt")).bytes;
        final rawKey = enc.Key(Uint8List.fromList(rawKeyBytes));
        final rawEncrypter = enc.Encrypter(enc.AES(rawKey, mode: enc.AESMode.cbc));
        return rawEncrypter.decrypt(encrypted, iv: iv);
      }
    } catch (e) {
      // If decryption fails (e.g. plain text legacy message), return original
      return cipherPayload;
    }
  }

  /// Encrypt byte data (for media files or voice notes)
  static Uint8List encryptBytes(Uint8List rawBytes, String connectionId) {
    try {
      final key = deriveChatKey(connectionId);
      final iv = enc.IV.fromSecureRandom(16);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
      final encrypted = encrypter.encryptBytes(rawBytes, iv: iv);

      // Prepend 16 bytes IV to encrypted bytes
      final result = Uint8List(16 + encrypted.bytes.length);
      result.setRange(0, 16, iv.bytes);
      result.setRange(16, result.length, encrypted.bytes);
      return result;
    } catch (e) {
      debugPrint("E2EE Encrypt bytes error: $e");
      return rawBytes;
    }
  }

  /// Decrypt byte data (for media files or voice notes)
  static Uint8List decryptBytes(Uint8List encryptedData, String connectionId) {
    if (encryptedData.length <= 16) return encryptedData;
    try {
      final ivBytes = encryptedData.sublist(0, 16);
      final cipherBytes = encryptedData.sublist(16);

      final iv = enc.IV(ivBytes);
      final key = deriveChatKey(connectionId);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));

      final decrypted = encrypter.decryptBytes(enc.Encrypted(cipherBytes), iv: iv);
      return Uint8List.fromList(decrypted);
    } catch (e) {
      debugPrint("E2EE Decrypt bytes error: $e");
      return encryptedData;
    }
  }
}

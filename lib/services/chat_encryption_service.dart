import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:pointycastle/export.dart' as pc;
import '../models/direct_connection_model.dart';

class ChatEncryptionService {
  static const String _legacyAppMasterSalt = "LinkStream_E2EE_Secure_Salt_2026";
  static const String _v2Prefix = "v2:";
  static final Uint8List _v2BytesMagic = Uint8List.fromList([0x45, 0x4E, 0x43, 0x32]); // "ENC2"
  static final Map<String, Uint8List> _conversationKeys = {};

  /// Register a per-conversation shared 32-byte key (from peer key exchange)
  static void registerConversationKey(String connectionId, Uint8List keyBytes) {
    if (keyBytes.length != 32) {
      throw ArgumentError('Conversation key must be 32 bytes');
    }
    final normalized = _normalizeKeyString(connectionId);
    _conversationKeys[normalized] = Uint8List.fromList(keyBytes);
  }

  /// Helper to normalize connection IDs to canonical alphabetical order
  static String _normalizeKeyString(String connectionId) {
    return DirectConnectionModel.canonicalize(connectionId);
  }

  /// Derive a 256-bit key for v2 authenticated AES-GCM
  static Uint8List _deriveV2KeyBytes(String connectionId) {
    final normalized = _normalizeKeyString(connectionId);
    final exchanged = _conversationKeys[normalized];
    if (exchanged != null && exchanged.length == 32) {
      return exchanged;
    }
    // Fallback deterministic per-conversation key using PBKDF2-HMAC-SHA256
    final derivator = pc.PBKDF2KeyDerivator(pc.HMac(pc.SHA256Digest(), 64));
    final salt = utf8.encode("cnevoz-e2ee-v2:$normalized");
    derivator.init(pc.Pbkdf2Parameters(Uint8List.fromList(salt), 2048, 32));
    return derivator.process(Uint8List.fromList(utf8.encode("$normalized:$_legacyAppMasterSalt")));
  }

  /// Legacy v1 key derivation (kept only for decrypting historical messages)
  static enc.Key deriveChatKey(String connectionId) {
    final normalized = _normalizeKeyString(connectionId);
    final keyBytes = sha256.convert(utf8.encode("$normalized:$_legacyAppMasterSalt")).bytes;
    return enc.Key(Uint8List.fromList(keyBytes));
  }

  static Uint8List _randomBytes(int length) {
    final rnd = Random.secure();
    final out = Uint8List(length);
    for (int i = 0; i < length; i++) {
      out[i] = rnd.nextInt(256);
    }
    return out;
  }

  static Uint8List _aesGcmEncrypt(Uint8List plainBytes, Uint8List keyBytes, Uint8List nonce, Uint8List aad) {
    final cipher = pc.GCMBlockCipher(pc.AESEngine());
    final params = pc.AEADParameters(pc.KeyParameter(keyBytes), 128, nonce, aad);
    cipher.init(true, params);
    return cipher.process(plainBytes);
  }

  static Uint8List _aesGcmDecrypt(Uint8List cipherAndTag, Uint8List keyBytes, Uint8List nonce, Uint8List aad) {
    final cipher = pc.GCMBlockCipher(pc.AESEngine());
    final params = pc.AEADParameters(pc.KeyParameter(keyBytes), 128, nonce, aad);
    cipher.init(false, params);
    return cipher.process(cipherAndTag);
  }

  /// Encrypt plaintext into authenticated AES-GCM payload (`v2:<nonceB64>:<cipherTagB64>`)
  static String encryptText(String plainText, String connectionId) {
    if (plainText.isEmpty) return plainText;
    if (connectionId.trim().isEmpty) {
      throw StateError('E2EE Encrypt error: connectionId cannot be empty');
    }
    final keyBytes = _deriveV2KeyBytes(connectionId);
    final nonce = _randomBytes(12);
    final aad = Uint8List.fromList(utf8.encode(_normalizeKeyString(connectionId)));
    final encrypted = _aesGcmEncrypt(Uint8List.fromList(utf8.encode(plainText)), keyBytes, nonce, aad);
    return "$_v2Prefix${base64Encode(nonce)}:${base64Encode(encrypted)}";
  }

  /// Decrypt v2 (AES-GCM) or legacy v1 (AES-CBC) ciphertext back to plaintext
  static String decryptText(String cipherPayload, String connectionId, [String? fallbackConnectionId]) {
    if (cipherPayload.isEmpty) return cipherPayload;

    if (cipherPayload.startsWith(_v2Prefix)) {
      final body = cipherPayload.substring(_v2Prefix.length);
      final parts = body.split(':');
      if (parts.length != 2) return cipherPayload;
      try {
        final nonce = base64Decode(parts[0]);
        final cipherBytes = base64Decode(parts[1]);
        final candidates = <String>[
          connectionId,
          if (fallbackConnectionId != null && fallbackConnectionId.isNotEmpty && fallbackConnectionId != connectionId)
            fallbackConnectionId,
        ];
        final pair = DirectConnectionModel.parseUserIds(connectionId);
        if (pair != null) {
          candidates.add("${pair.$2}_${pair.$1}");
        }
        for (final cid in candidates) {
          try {
            final keyBytes = _deriveV2KeyBytes(cid);
            final aad = Uint8List.fromList(utf8.encode(_normalizeKeyString(cid)));
            final plain = _aesGcmDecrypt(cipherBytes, keyBytes, nonce, aad);
            return utf8.decode(plain);
          } catch (_) {}
        }
      } catch (_) {}
      return cipherPayload;
    }

    // Legacy v1 format: IV:Ciphertext (AES-CBC)
    if (!cipherPayload.contains(':')) return cipherPayload;

    try {
      final parts = cipherPayload.split(':');
      if (parts.length != 2) return cipherPayload;

      final iv = enc.IV.fromBase64(parts[0]);
      final encrypted = enc.Encrypted.fromBase64(parts[1]);

      try {
        final key = deriveChatKey(connectionId);
        final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
        return encrypter.decrypt(encrypted, iv: iv);
      } catch (_) {
        try {
          final rawKeyBytes = sha256.convert(utf8.encode("$connectionId:$_legacyAppMasterSalt")).bytes;
          final rawKey = enc.Key(Uint8List.fromList(rawKeyBytes));
          final rawEncrypter = enc.Encrypter(enc.AES(rawKey, mode: enc.AESMode.cbc));
          return rawEncrypter.decrypt(encrypted, iv: iv);
        } catch (_) {
          if (fallbackConnectionId != null && fallbackConnectionId.isNotEmpty && fallbackConnectionId != connectionId) {
            try {
              final fbKey = deriveChatKey(fallbackConnectionId);
              final fbEncrypter = enc.Encrypter(enc.AES(fbKey, mode: enc.AESMode.cbc));
              return fbEncrypter.decrypt(encrypted, iv: iv);
            } catch (_) {
              try {
                final fbRawBytes = sha256.convert(utf8.encode("$fallbackConnectionId:$_legacyAppMasterSalt")).bytes;
                final fbRawKey = enc.Key(Uint8List.fromList(fbRawBytes));
                final fbRawEnc = enc.Encrypter(enc.AES(fbRawKey, mode: enc.AESMode.cbc));
                return fbRawEnc.decrypt(encrypted, iv: iv);
              } catch (_) {}
            }
          }

          final pair = DirectConnectionModel.parseUserIds(connectionId);
          if (pair != null) {
            final swappedKey = deriveChatKey("${pair.$2}_${pair.$1}");
            final swappedEnc = enc.Encrypter(enc.AES(swappedKey, mode: enc.AESMode.cbc));
            return swappedEnc.decrypt(encrypted, iv: iv);
          }

          return cipherPayload;
        }
      }
    } catch (_) {
      return cipherPayload;
    }
  }

  /// Encrypt byte data using authenticated AES-GCM (`ENC2` + 12-byte nonce + ciphertext+tag)
  static Uint8List encryptBytes(Uint8List rawBytes, String connectionId) {
    if (connectionId.trim().isEmpty) {
      throw StateError('E2EE Encrypt bytes error: connectionId cannot be empty');
    }
    final keyBytes = _deriveV2KeyBytes(connectionId);
    final nonce = _randomBytes(12);
    final aad = Uint8List.fromList(utf8.encode(_normalizeKeyString(connectionId)));
    final encrypted = _aesGcmEncrypt(rawBytes, keyBytes, nonce, aad);

    final out = Uint8List(4 + 12 + encrypted.length);
    out.setRange(0, 4, _v2BytesMagic);
    out.setRange(4, 16, nonce);
    out.setRange(16, out.length, encrypted);
    return out;
  }

  /// Decrypt v2 (AES-GCM) or legacy v1 (AES-CBC) byte data
  static Uint8List decryptBytes(Uint8List encryptedData, String connectionId, [String? fallbackConnectionId]) {
    if (encryptedData.length <= 16) return encryptedData;

    final isV2 = encryptedData.length > 16 &&
        encryptedData[0] == _v2BytesMagic[0] &&
        encryptedData[1] == _v2BytesMagic[1] &&
        encryptedData[2] == _v2BytesMagic[2] &&
        encryptedData[3] == _v2BytesMagic[3];

    if (isV2) {
      final nonce = encryptedData.sublist(4, 16);
      final cipherBytes = encryptedData.sublist(16);
      final candidates = <String>[
        connectionId,
        if (fallbackConnectionId != null && fallbackConnectionId.isNotEmpty && fallbackConnectionId != connectionId)
          fallbackConnectionId,
      ];
      final pair = DirectConnectionModel.parseUserIds(connectionId);
      if (pair != null) {
        candidates.add("${pair.$2}_${pair.$1}");
      }
      for (final cid in candidates) {
        try {
          final keyBytes = _deriveV2KeyBytes(cid);
          final aad = Uint8List.fromList(utf8.encode(_normalizeKeyString(cid)));
          return _aesGcmDecrypt(cipherBytes, keyBytes, nonce, aad);
        } catch (_) {}
      }
      return encryptedData;
    }

    // Legacy v1 format: 16-byte IV + AES-CBC
    try {
      final ivBytes = encryptedData.sublist(0, 16);
      final cipherBytes = encryptedData.sublist(16);

      final iv = enc.IV(ivBytes);
      final encrypted = enc.Encrypted(cipherBytes);

      try {
        final key = deriveChatKey(connectionId);
        final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
        final decrypted = encrypter.decryptBytes(encrypted, iv: iv);
        return Uint8List.fromList(decrypted);
      } catch (_) {
        try {
          final rawKeyBytes = sha256.convert(utf8.encode("$connectionId:$_legacyAppMasterSalt")).bytes;
          final rawKey = enc.Key(Uint8List.fromList(rawKeyBytes));
          final rawEnc = enc.Encrypter(enc.AES(rawKey, mode: enc.AESMode.cbc));
          final decrypted = rawEnc.decryptBytes(encrypted, iv: iv);
          return Uint8List.fromList(decrypted);
        } catch (_) {
          if (fallbackConnectionId != null && fallbackConnectionId.isNotEmpty && fallbackConnectionId != connectionId) {
            try {
              final fbKey = deriveChatKey(fallbackConnectionId);
              final fbEnc = enc.Encrypter(enc.AES(fbKey, mode: enc.AESMode.cbc));
              final decrypted = fbEnc.decryptBytes(encrypted, iv: iv);
              return Uint8List.fromList(decrypted);
            } catch (_) {
              try {
                final fbRawBytes = sha256.convert(utf8.encode("$fallbackConnectionId:$_legacyAppMasterSalt")).bytes;
                final fbRawKey = enc.Key(Uint8List.fromList(fbRawBytes));
                final fbRawEnc = enc.Encrypter(enc.AES(fbRawKey, mode: enc.AESMode.cbc));
                final decrypted = fbRawEnc.decryptBytes(encrypted, iv: iv);
                return Uint8List.fromList(decrypted);
              } catch (_) {}
            }
          }

          final pair = DirectConnectionModel.parseUserIds(connectionId);
          if (pair != null) {
            try {
              final swappedKey = deriveChatKey("${pair.$2}_${pair.$1}");
              final swappedEnc = enc.Encrypter(enc.AES(swappedKey, mode: enc.AESMode.cbc));
              final decrypted = swappedEnc.decryptBytes(encrypted, iv: iv);
              return Uint8List.fromList(decrypted);
            } catch (_) {}
          }

          return encryptedData;
        }
      }
    } catch (_) {
      return encryptedData;
    }
  }
}

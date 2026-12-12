import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:flutter/foundation.dart' show compute;

/// Password-based encryption for Karobar360 off-device backup vaults.
///
/// Format (UTF-8, line based):
///   K360VAULT
///   1
///   salt: \`base64 16-byte random salt\`
///   iv: \`base64 12-byte GCM nonce\`
///   ct: \`base64 AES-256-GCM ciphertext with appended authentication tag\`
///   auth: \`base64 HMAC-SHA256 over header||salt||iv||ct\`
///
/// The encryption key and the HMAC key are both derived from the owner's
/// password with PBKDF2-HMAC-SHA256 (65,536 iterations). A stolen vault file
/// is unreadable and unmodifiable without the owner password.
class VaultCrypto {
  VaultCrypto._();

  static const _iterations = 65536;
  static const _saltLength = 16;
  static const _ivLength = 12;
  static const _keyLength = 32;
  static const _hmacKeyLength = 32;
  static const _header = 'K360VAULT\n1\n';

  /// Runs the heavy key derivation on a background isolate so the UI stays
  /// responsive while a vault is sealed or opened.
  static Future<Uint8List> encryptVaultAsync(
    Uint8List plaintext,
    String password,
  ) => compute(_encryptVaultTask, <String, Object>{
    'plaintext': plaintext,
    'password': password,
  });

  /// Runs decryption and key derivation off the UI isolate.
  static Future<Uint8List> decryptVaultAsync(
    Uint8List vaultBytes,
    String password,
  ) => compute(_decryptVaultTask, <String, Object>{
    'vault': vaultBytes,
    'password': password,
  });

  /// Encrypts a SQLite snapshot into vault file bytes protected by [password].
  static Uint8List encryptVault(Uint8List plaintext, String password) {
    if (password.isEmpty) {
      throw const FormatException('Vault password cannot be empty.');
    }
    final salt = _randomBytes(_saltLength);
    final iv = _randomBytes(_ivLength);
    final keyMaterial = _pbkdf2HmacSha256(
      password,
      salt,
      _keyLength + _hmacKeyLength,
    );
    final encKey = keyMaterial.sublist(0, _keyLength);
    final macKey = keyMaterial.sublist(_keyLength);

    final encrypter = encrypt.Encrypter(
      encrypt.AES(encrypt.Key(encKey), mode: encrypt.AESMode.gcm),
    );
    final encrypted = encrypter.encryptBytes(plaintext, iv: encrypt.IV(iv));
    final ciphertext = Uint8List.fromList(encrypted.bytes);

    final authData = Uint8List.fromList(
      utf8.encode(_header) + salt + iv + ciphertext,
    );
    final mac = Hmac(sha256, macKey).convert(authData).bytes;

    final buffer = StringBuffer()
      ..write(_header)
      ..write('salt: ${base64Encode(salt)}\n')
      ..write('iv: ${base64Encode(iv)}\n')
      ..write('ct: ${base64Encode(ciphertext)}\n')
      ..write('auth: ${base64Encode(mac)}\n');
    return Uint8List.fromList(utf8.encode(buffer.toString()));
  }

  /// Decrypts vault file bytes with [password]. Throws [FormatException] when
  /// the password is wrong or the vault was modified after sealing.
  static Uint8List decryptVault(Uint8List vaultBytes, String password) {
    final text = utf8.decode(vaultBytes);
    final lines = text.split('\n');
    if (lines.length < 6 || lines[0] != 'K360VAULT' || lines[1] != '1') {
      throw const FormatException('The vault format is not supported.');
    }
    String field(String name) {
      final prefix = '$name: ';
      final line = lines.firstWhere(
        (l) => l.startsWith(prefix),
        orElse: () => throw const FormatException('The vault is malformed.'),
      );
      return line.substring(prefix.length);
    }

    final salt = base64Decode(field('salt'));
    final iv = base64Decode(field('iv'));
    final ciphertext = Uint8List.fromList(base64Decode(field('ct')));
    final providedAuth = base64Decode(field('auth'));

    final keyMaterial = _pbkdf2HmacSha256(
      password,
      salt,
      _keyLength + _hmacKeyLength,
    );
    final encKey = keyMaterial.sublist(0, _keyLength);
    final macKey = keyMaterial.sublist(_keyLength);

    final authData = Uint8List.fromList(
      utf8.encode(_header) + salt + iv + ciphertext,
    );
    final expected = Hmac(sha256, macKey).convert(authData).bytes;
    if (!_constantTimeEqual(expected, providedAuth)) {
      throw const FormatException(
        'The vault password is incorrect or the vault was tampered with.',
      );
    }

    final encrypter = encrypt.Encrypter(
      encrypt.AES(encrypt.Key(encKey), mode: encrypt.AESMode.gcm),
    );
    try {
      return Uint8List.fromList(
        encrypter.decryptBytes(
          encrypt.Encrypted(ciphertext),
          iv: encrypt.IV(iv),
        ),
      );
    } on Exception {
      throw const FormatException(
        'The vault password is incorrect or the vault was tampered with.',
      );
    }
  }

  static Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  static Uint8List _pbkdf2HmacSha256(
    String password,
    Uint8List salt,
    int keyLength,
  ) {
    final hmac = Hmac(sha256, utf8.encode(password));
    final result = Uint8List(keyLength);
    var offset = 0;
    var blockIndex = 1;
    while (offset < keyLength) {
      final first = hmac.convert([
        ...salt,
        ..._uint32BigEndian(blockIndex),
      ]).bytes;
      final block = List<int>.from(first);
      for (var round = 1; round < _iterations; round++) {
        final digested = hmac.convert(List<int>.from(block)).bytes;
        for (var i = 0; i < digested.length; i++) {
          block[i] ^= digested[i];
        }
      }
      final take = keyLength - offset;
      final copy = take < block.length ? take : block.length;
      result.setRange(offset, offset + copy, block);
      offset += copy;
      blockIndex++;
    }
    return result;
  }

  static List<int> _uint32BigEndian(int value) => [
    (value >> 24) & 0xff,
    (value >> 16) & 0xff,
    (value >> 8) & 0xff,
    value & 0xff,
  ];

  static bool _constantTimeEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}

Uint8List _encryptVaultTask(Map<String, Object> args) =>
    VaultCrypto.encryptVault(
      args['plaintext'] as Uint8List,
      args['password'] as String,
    );

Uint8List _decryptVaultTask(Map<String, Object> args) =>
    VaultCrypto.decryptVault(
      args['vault'] as Uint8List,
      args['password'] as String,
    );

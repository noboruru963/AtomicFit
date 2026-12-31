import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Salted PBKDF2-HMAC-SHA256 password hashing for the local `accounts` table.
///
/// The database never stores clear-text passwords. Every account stores a
/// random salt plus a versioned, slow hash:
///
/// `pbkdf2_sha256$<iterations>$<hex digest>`
///
/// Older builds stored a single unsalted-style SHA-256 digest of
/// `salt::password` (a single fast hash). [verify] still accepts those hashes
/// once so existing local accounts can sign in, and `AppState.login` upgrades
/// them to the slow KDF on the next successful sign-in.
class PasswordHasher {
  const PasswordHasher({this.iterations = defaultIterations});

  /// PBKDF2-HMAC-SHA256 iteration count for new hashes.
  ///
  /// This is a pure-Dart implementation so it stays dependency-light; the
  /// iteration count is deliberately much slower than one SHA-256 call while
  /// keeping local sign-in responsive on a phone.
  static const int defaultIterations = 60000;

  static const String prefix = 'pbkdf2_sha256';
  static const int _keyLength = 32;

  final int iterations;

  /// Creates a fresh random salt (hex encoded).
  String newSalt() {
    final Random random = Random.secure();
    final List<int> bytes =
        List<int>.generate(16, (_) => random.nextInt(256), growable: false);
    return _toHex(bytes);
  }

  /// Hashes [password] with [salt] using PBKDF2-HMAC-SHA256.
  String hash(String password, String salt) {
    final Uint8List derived = _pbkdf2(
      utf8.encode(password),
      utf8.encode(salt),
      iterations,
      _keyLength,
    );
    return '$prefix\$$iterations\$${_toHex(derived)}';
  }

  /// Whether [password] matches the stored [expectedHash]/[salt] pair.
  bool verify({
    required String password,
    required String salt,
    required String expectedHash,
  }) {
    final _DecodedHash? decoded = _decode(expectedHash);
    if (decoded != null) {
      final Uint8List derived = _pbkdf2(
        utf8.encode(password),
        utf8.encode(salt),
        decoded.iterations,
        decoded.hex.length ~/ 2,
      );
      return constantTimeEquals(_toHex(derived), decoded.hex);
    }
    // Legacy local accounts: one salted SHA-256 digest. Accepted only for
    // verification; [needsRehash] tells the caller to replace it on login.
    final String legacy =
        sha256.convert(utf8.encode('$salt::$password')).toString();
    return constantTimeEquals(legacy, expectedHash);
  }

  /// Whether a stored hash should be replaced after a successful sign-in.
  bool needsRehash(String expectedHash) {
    final _DecodedHash? decoded = _decode(expectedHash);
    return decoded == null || decoded.iterations != iterations;
  }

  static _DecodedHash? _decode(String value) {
    final List<String> parts = value.split(r'$');
    if (parts.length != 3 || parts[0] != prefix) return null;
    final int? iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations <= 0) return null;
    final String hex = parts[2];
    if (hex.length != _keyLength * 2 || !RegExp(r'^[0-9a-f]+$').hasMatch(hex)) {
      return null;
    }
    return _DecodedHash(iterations, hex);
  }
}

class _DecodedHash {
  const _DecodedHash(this.iterations, this.hex);

  final int iterations;
  final String hex;
}

/// PBKDF2 (RFC 8018) with HMAC-SHA256 as the PRF.
Uint8List _pbkdf2(
  List<int> password,
  List<int> salt,
  int iterations,
  int keyLength,
) {
  final Hmac hmac = Hmac(sha256, password);
  final int blocks = (keyLength / 32).ceil();
  final BytesBuilder builder = BytesBuilder(copy: false);

  for (int block = 1; block <= blocks; block++) {
    final List<int> saltBlock = <int>[
      ...salt,
      (block >> 24) & 0xff,
      (block >> 16) & 0xff,
      (block >> 8) & 0xff,
      block & 0xff,
    ];
    List<int> u = hmac.convert(saltBlock).bytes;
    final List<int> t = List<int>.from(u);
    for (int i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (int j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    builder.add(t);
  }

  return Uint8List.fromList(builder.toBytes().sublist(0, keyLength));
}

/// Compares two strings without leaking their length through early exit.
bool constantTimeEquals(String a, String b) {
  final int length = max(a.length, b.length);
  int diff = a.length ^ b.length;
  for (int i = 0; i < length; i++) {
    final int x = i < a.length ? a.codeUnitAt(i) : 0;
    final int y = i < b.length ? b.codeUnitAt(i) : 0;
    diff |= x ^ y;
  }
  return diff == 0;
}

/// Encodes bytes as a lower-case hex string.
String _toHex(List<int> bytes) {
  const String alphabet = '0123456789abcdef';
  final StringBuffer buffer = StringBuffer();
  for (final int byte in bytes) {
    buffer
      ..write(alphabet[(byte >> 4) & 0x0f])
      ..write(alphabet[byte & 0x0f]);
  }
  return buffer.toString();
}

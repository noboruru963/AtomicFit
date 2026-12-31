import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atomfit/data/db/password_hasher.dart';

void main() {
  const PasswordHasher fastHasher = PasswordHasher(iterations: 1000);
  const PasswordHasher defaultHasher = PasswordHasher();

  test('the same password hashes to the same value with the same salt', () {
    final String salt = fastHasher.newSalt();
    expect(
      fastHasher.hash('password123', salt),
      fastHasher.hash('password123', salt),
    );
    expect(
      fastHasher.hash('password123', salt),
      isNot(fastHasher.hash('other', salt)),
    );
  });

  test('every salt is random', () {
    final Set<String> salts = <String>{
      for (int i = 0; i < 20; i++) fastHasher.newSalt(),
    };
    expect(salts, hasLength(20));
  });

  test('a correct password verifies', () {
    final String salt = fastHasher.newSalt();
    final String hash = fastHasher.hash('password123', salt);
    expect(
      fastHasher.verify(
        password: 'password123',
        salt: salt,
        expectedHash: hash,
      ),
      isTrue,
    );
  });

  test('a wrong password does not verify', () {
    final String salt = fastHasher.newSalt();
    final String hash = fastHasher.hash('password123', salt);
    expect(
      fastHasher.verify(
        password: 'password124',
        salt: salt,
        expectedHash: hash,
      ),
      isFalse,
    );
  });

  test('the hash is versioned PBKDF2 and never contains the password', () {
    final String salt = defaultHasher.newSalt();
    final String hash = defaultHasher.hash('hunter2', salt);
    expect(hash.contains('hunter2'), isFalse);
    expect(hash, startsWith('pbkdf2_sha256\$60000\$'));
    expect(hash.split(r'$'), hasLength(3));
    expect(hash.length, 84, reason: 'prefix + iterations + 64 hex chars');
  });

  test('legacy SHA-256 hashes still verify once and need a rehash', () {
    final String salt = defaultHasher.newSalt();
    final String legacy =
        sha256.convert(utf8.encode('$salt::password123')).toString();
    expect(
      defaultHasher.verify(
        password: 'password123',
        salt: salt,
        expectedHash: legacy,
      ),
      isTrue,
    );
    expect(
      defaultHasher.verify(
        password: 'wrong',
        salt: salt,
        expectedHash: legacy,
      ),
      isFalse,
    );
    expect(defaultHasher.needsRehash(legacy), isTrue);

    final String upgraded = defaultHasher.hash('password123', salt);
    expect(defaultHasher.needsRehash(upgraded), isFalse);
  });

  test('constant time comparison still compares the values', () {
    expect(constantTimeEquals('abc', 'abc'), isTrue);
    expect(constantTimeEquals('abc', 'abd'), isFalse);
    expect(constantTimeEquals('abc', 'abcd'), isFalse);
    expect(constantTimeEquals('', ''), isTrue);
  });
}

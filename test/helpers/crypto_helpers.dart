import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// XEP-0384 Crypto Test Helpers
///
/// This file provides cryptographic utilities for testing:
/// - Deterministic key generation for reproducible tests
/// - X3DH key agreement computation
/// - Double Ratchet key derivation
/// - Message encryption/decryption helpers
/// - Signature verification utilities
///
/// Enables consistent and predictable cryptographic testing.

class CryptoTestHelpers {
  /// Ed25519 algorithm instance
  static final Ed25519 _ed25519 = Ed25519();

  /// X25519 algorithm instance
  static final X25519 _x25519 = X25519();

  /// AES-256-GCM for message encryption
  static final AesGcm _aesGcm = AesGcm.with256bits();

  /// HKDF for key derivation
  static final Hkdf _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

  /// Generates deterministic Ed25519 key pair from seed
  static Future<SimpleKeyPair> generateDeterministicEd25519KeyPair(
    int seed,
  ) async {
    final random = Random(seed);
    final privateKeyBytes =
        Uint8List.fromList(List.generate(32, (i) => random.nextInt(256)));

    return _ed25519.newKeyPairFromSeed(privateKeyBytes);
  }

  /// Generates deterministic X25519 key pair from seed
  static Future<SimpleKeyPair> generateDeterministicX25519KeyPair(
    int seed,
  ) async {
    final random = Random(seed);
    final privateKeyBytes =
        Uint8List.fromList(List.generate(32, (i) => random.nextInt(256)));

    return _x25519.newKeyPairFromSeed(privateKeyBytes);
  }

  /// Converts Ed25519 key to X25519 (for OMEMO identity key conversion)
  static Future<Uint8List> convertEd25519ToX25519PublicKey(
    Uint8List ed25519PublicKey,
  ) async {
    // This is a simplified mock implementation
    // Real implementation would do proper curve25519 conversion
    final hash = await Sha256().hash(ed25519PublicKey);
    return Uint8List.fromList(hash.bytes.take(32).toList());
  }

  /// Performs X3DH key agreement computation
  static Future<Uint8List> performX3DHKeyAgreement({
    required SimpleKeyPair identityKeyAlice,
    required SimpleKeyPair ephemeralKeyAlice,
    required Uint8List identityKeyBob,
    required Uint8List signedPreKeyBob,
    required Uint8List preKeyBob,
  }) async {
    // Simplified X3DH computation for testing
    // Real implementation would follow XEP-0384 §4.1 exactly

    // DH1 = X25519(IK_A, SPK_B)
    final dh1 = await _computeDH(identityKeyAlice, signedPreKeyBob);

    // DH2 = X25519(EK_A, IK_B)
    final dh2 = await _computeDH(ephemeralKeyAlice, identityKeyBob);

    // DH3 = X25519(EK_A, SPK_B)
    final dh3 = await _computeDH(ephemeralKeyAlice, signedPreKeyBob);

    // DH4 = X25519(EK_A, PK_B)
    final dh4 = await _computeDH(ephemeralKeyAlice, preKeyBob);

    // SK = KDF(DH1 || DH2 || DH3 || DH4)
    final concatenated = Uint8List.fromList([
      ...dh1,
      ...dh2,
      ...dh3,
      ...dh4,
    ]);

    final sharedSecret = await _hkdf.deriveKey(
      secretKey: SecretKey(concatenated),
      nonce: Uint8List(12), // Empty nonce for X3DH
    );

    return Uint8List.fromList(await sharedSecret.extractBytes());
  }

  /// Computes Diffie-Hellman shared secret
  static Future<Uint8List> _computeDH(
    SimpleKeyPair keyPair,
    Uint8List publicKeyBytes,
  ) async {
    final publicKey = SimplePublicKey(publicKeyBytes, type: KeyPairType.x25519);
    final sharedSecret = await _x25519.sharedSecretKey(
      keyPair: keyPair,
      remotePublicKey: publicKey,
    );
    return Uint8List.fromList(await sharedSecret.extractBytes());
  }

  /// Derives Double Ratchet root and chain keys from shared secret
  static Future<RatchetKeys> deriveRatchetKeys(
    Uint8List sharedSecret,
    Uint8List salt,
  ) async {
    // Root key derivation
    final rootKey = await _hkdf.deriveKey(
      secretKey: SecretKey(sharedSecret),
      nonce: salt,
    );

    // Chain key derivation
    final chainKey = await _hkdf.deriveKey(
      secretKey: rootKey,
      nonce: Uint8List.fromList(utf8.encode('chain')),
    );

    return RatchetKeys(
      rootKey: Uint8List.fromList(await rootKey.extractBytes()),
      chainKey: Uint8List.fromList(await chainKey.extractBytes()),
    );
  }

  /// Derives message key from chain key
  static Future<Uint8List> deriveMessageKey(Uint8List chainKey) async {
    final messageKey = await _hkdf.deriveKey(
      secretKey: SecretKey(chainKey),
      nonce: Uint8List.fromList(utf8.encode('message')),
    );

    return Uint8List.fromList(await messageKey.extractBytes());
  }

  /// Advances chain key (for Double Ratchet)
  static Future<Uint8List> advanceChainKey(Uint8List chainKey) async {
    final nextChainKey = await _hkdf.deriveKey(
      secretKey: SecretKey(chainKey),
      nonce: Uint8List.fromList(utf8.encode('advance')),
    );

    return Uint8List.fromList(await nextChainKey.extractBytes());
  }

  /// Encrypts message with AES-256-GCM
  static Future<EncryptedMessage> encryptMessage(
    Uint8List messageKey,
    Uint8List plaintext,
    Uint8List associatedData,
  ) async {
    final secretKey = SecretKey(messageKey);

    // Generate deterministic nonce for testing
    final nonce = Uint8List.fromList(
      List.generate(
        12,
        (i) => (i + messageKey[i % messageKey.length]) % 256,
      ),
    );

    final encrypted = await _aesGcm.encrypt(
      plaintext,
      secretKey: secretKey,
      nonce: nonce,
      aad: associatedData,
    );

    return EncryptedMessage(
      ciphertext: Uint8List.fromList(encrypted.cipherText),
      mac: Uint8List.fromList(encrypted.mac.bytes),
      nonce: nonce,
    );
  }

  /// Decrypts message with AES-256-GCM
  static Future<Uint8List?> decryptMessage(
    Uint8List messageKey,
    EncryptedMessage encrypted,
    Uint8List associatedData,
  ) async {
    try {
      final secretKey = SecretKey(messageKey);

      final secretBox = SecretBox(
        encrypted.ciphertext,
        nonce: encrypted.nonce,
        mac: Mac(encrypted.mac),
      );

      final decrypted = await _aesGcm.decrypt(
        secretBox,
        secretKey: secretKey,
        aad: associatedData,
      );

      return Uint8List.fromList(decrypted);
    } catch (e) {
      return null; // Decryption failed
    }
  }

  /// Signs data with Ed25519 private key
  static Future<Uint8List> signData(
    SimpleKeyPair keyPair,
    Uint8List data,
  ) async {
    final signature = await _ed25519.sign(data, keyPair: keyPair);
    return Uint8List.fromList(signature.bytes);
  }

  /// Verifies Ed25519 signature
  static Future<bool> verifySignature(
    Uint8List publicKey,
    Uint8List data,
    Uint8List signature,
  ) async {
    try {
      final publicKeyObj =
          SimplePublicKey(publicKey, type: KeyPairType.ed25519);
      final signatureObj = Signature(signature, publicKey: publicKeyObj);

      return await _ed25519.verify(data, signature: signatureObj);
    } catch (e) {
      return false;
    }
  }

  /// Generates deterministic PreKey bundle
  static Future<TestPreKeyBundle> generateTestPreKeyBundle({
    required String jid,
    required int deviceId,
    required int identitySeed,
    required int signedPreKeySeed,
    required List<int> preKeySeeds,
  }) async {
    final identityKeyPair =
        await generateDeterministicEd25519KeyPair(identitySeed);
    final signedPreKeyPair =
        await generateDeterministicX25519KeyPair(signedPreKeySeed);

    // Generate PreKeys
    final preKeys = <int, SimpleKeyPair>{};
    for (var i = 0; i < preKeySeeds.length; i++) {
      preKeys[i + 1] = await generateDeterministicX25519KeyPair(preKeySeeds[i]);
    }

    // Sign the signed PreKey
    final spkPublicBytes = await signedPreKeyPair.extractPublicKey();
    final spkSignature = await signData(
      identityKeyPair,
      Uint8List.fromList(spkPublicBytes.bytes),
    );

    return TestPreKeyBundle(
      jid: jid,
      deviceId: deviceId,
      identityKey: identityKeyPair,
      signedPreKey: signedPreKeyPair,
      signedPreKeyId: 1,
      signedPreKeySignature: spkSignature,
      preKeys: preKeys,
    );
  }

  /// Computes HMAC-SHA256
  static Future<Uint8List> computeHMAC(Uint8List key, Uint8List data) async {
    final hmac = Hmac.sha256();
    final mac = await hmac.calculateMac(data, secretKey: SecretKey(key));
    return Uint8List.fromList(mac.bytes);
  }

  /// Generates random bytes deterministically
  static Uint8List generateDeterministicBytes(int length, int seed) {
    final random = Random(seed);
    return Uint8List.fromList(
      List.generate(length, (i) => random.nextInt(256)),
    );
  }
}

/// Double Ratchet key pair
class RatchetKeys {
  const RatchetKeys({
    required this.rootKey,
    required this.chainKey,
  });

  final Uint8List rootKey;
  final Uint8List chainKey;
}

/// Encrypted message container
class EncryptedMessage {
  const EncryptedMessage({
    required this.ciphertext,
    required this.mac,
    required this.nonce,
  });

  final Uint8List ciphertext;
  final Uint8List mac;
  final Uint8List nonce;
}

/// Test PreKey bundle with deterministic keys
class TestPreKeyBundle {
  const TestPreKeyBundle({
    required this.jid,
    required this.deviceId,
    required this.identityKey,
    required this.signedPreKey,
    required this.signedPreKeyId,
    required this.signedPreKeySignature,
    required this.preKeys,
  });

  final String jid;
  final int deviceId;
  final SimpleKeyPair identityKey;
  final SimpleKeyPair signedPreKey;
  final int signedPreKeyId;
  final Uint8List signedPreKeySignature;
  final Map<int, SimpleKeyPair> preKeys;

  /// Converts to OmemoBundle for testing
  Future<Map<String, dynamic>> toBundle() async {
    final ikBytes = await identityKey.extractPublicKey();
    final spkBytes = await signedPreKey.extractPublicKey();

    final encodedPreKeys = <int, String>{};
    for (final entry in preKeys.entries) {
      final pkBytes = await entry.value.extractPublicKey();
      encodedPreKeys[entry.key] = base64Encode(pkBytes.bytes);
    }

    return {
      'jid': jid,
      'deviceId': deviceId,
      'identityKey': base64Encode(ikBytes.bytes),
      'signedPreKey': base64Encode(spkBytes.bytes),
      'signedPreKeyId': signedPreKeyId,
      'signedPreKeySignature': base64Encode(signedPreKeySignature),
      'preKeys': encodedPreKeys,
    };
  }
}

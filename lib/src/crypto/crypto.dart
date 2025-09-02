import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:moxlib/moxlib.dart';
import 'package:omemo_dart/src/models/errors.dart';
import 'package:omemo_dart/src/models/keys.dart';

/// Performs X25519 Diffie-Hellman key exchange.
///
/// [kp] - The key pair to use
/// [pk] - The public key to exchange with
/// [identityKey] - Indicates which key is the identity key:
///   - 1: [kp] is the identity key
///   - 2: [pk] is the identity key
///   - 0: Neither is an identity key
///
/// Identity keys are Ed25519 keys that need conversion to X25519.
Future<List<int>> omemoDH({
  required OmemoKeyPair kp,
  required OmemoPublicKey pk,
  required int identityKey,
}) async {
  final curveKeyPair = await _convertToCurve25519IfNeeded(
    kp,
    isIdentity: identityKey == 1,
  );

  final curvePublicKey = await _convertPublicKeyToCurve25519IfNeeded(
    pk,
    isIdentity: identityKey == 2,
  );

  return _performKeyExchange(
    keyPair: curveKeyPair,
    publicKey: curvePublicKey,
  );
}

/// Converts a key pair to Curve25519 if needed.
Future<OmemoKeyPair> _convertToCurve25519IfNeeded(
  OmemoKeyPair kp, {
  required bool isIdentity,
}) async {
  if (!isIdentity) return kp;
  return kp.toCurve25519();
}

/// Converts a public key to Curve25519 if needed.
Future<OmemoPublicKey> _convertPublicKeyToCurve25519IfNeeded(
  OmemoPublicKey pk, {
  required bool isIdentity,
}) async {
  if (!isIdentity) return pk;
  return pk.toCurve25519();
}

/// Performs the actual X25519 key exchange.
Future<List<int>> _performKeyExchange({
  required OmemoKeyPair keyPair,
  required OmemoPublicKey publicKey,
}) async {
  final shared = await Cryptography.instance.x25519().sharedSecretKey(
        keyPair: await keyPair.asKeyPair(),
        remotePublicKey: publicKey.asPublicKey(),
      );

  return shared.extractBytes();
}

class HkdfKeyResult {
  const HkdfKeyResult(this.encryptionKey, this.authenticationKey, this.iv);
  final List<int> encryptionKey;
  final List<int> authenticationKey;
  final List<int> iv;
}

/// cryptography _really_ wants to check the MAC output from AES-256-CBC. Since
/// we don't have it, we need the MAC check to always "pass".
class NoMacSecretBox extends SecretBox {
  NoMacSecretBox(super.cipherText, {required super.nonce})
      : super(mac: Mac.empty);

  @override
  Future<void> checkMac({
    required MacAlgorithm macAlgorithm,
    required SecretKey secretKey,
    required List<int> aad,
  }) async {}
}

/// Derives encryption, authentication, and IV keys using HKDF-SHA-256.
///
/// OMEMO 0.8.3 uses HKDF-SHA-256 to derive three keys from input material.
/// Returns 80 bytes total: 32 for encryption, 32 for authentication, 16 for IV.
Future<HkdfKeyResult> deriveEncryptionKeys({
  required List<int> input,
  required String info,
}) async {
  const outputLength = 80;

  final derivedBytes = await _performHkdf(
    input: input,
    info: info,
    outputLength: outputLength,
  );

  return _splitDerivedKeys(derivedBytes);
}

/// Performs HKDF-SHA-256 key derivation.
Future<List<int>> _performHkdf({
  required List<int> input,
  required String info,
  required int outputLength,
}) async {
  final algorithm = Hkdf(
    hmac: Hmac(Sha256()),
    outputLength: outputLength,
  );

  final result = await algorithm.deriveKey(
    secretKey: SecretKey(input),
    nonce: List<int>.filled(32, 0x0),
    info: utf8.encode(info),
  );

  return result.extractBytes();
}

/// Splits derived key material into encryption, auth, and IV keys.
HkdfKeyResult _splitDerivedKeys(List<int> bytes) {
  const encryptionStart = 0;
  const encryptionEnd = 32;
  const authStart = 32;
  const authEnd = 64;
  const ivStart = 64;
  const ivEnd = 80;

  return HkdfKeyResult(
    bytes.sublist(encryptionStart, encryptionEnd),
    bytes.sublist(authStart, authEnd),
    bytes.sublist(ivStart, ivEnd),
  );
}

/// Encrypts data using AES-256-CBC.
///
/// Returns the ciphertext without MAC.
Future<List<int>> aes256CbcEncrypt({
  required List<int> plaintext,
  required List<int> key,
  required List<int> iv,
}) async {
  final algorithm = _createAes256CbcAlgorithm();

  final result = await algorithm.encrypt(
    plaintext,
    secretKey: SecretKey(key),
    nonce: iv,
  );

  return result.cipherText;
}

/// Decrypts data using AES-256-CBC.
///
/// Returns the plaintext or an error if decryption fails.
Future<Result<MalformedCiphertextError, List<int>>> aes256CbcDecrypt({
  required List<int> ciphertext,
  required List<int> key,
  required List<int> iv,
}) async {
  final algorithm = _createAes256CbcAlgorithm();

  try {
    final plaintext = await algorithm.decrypt(
      NoMacSecretBox(ciphertext, nonce: iv),
      secretKey: SecretKey(key),
    );

    return Result(plaintext);
  } catch (ex) {
    return Result(MalformedCiphertextError(ex));
  }
}

/// Creates an AES-256-CBC algorithm instance without MAC.
AesCbc _createAes256CbcAlgorithm() {
  return AesCbc.with256bits(
    macAlgorithm: MacAlgorithm.empty,
  );
}

/// Calculates truncated HMAC-SHA-256.
///
/// OMEMO uses HMAC-SHA-256 truncated to 16 bytes for authentication.
Future<List<int>> truncatedHmac({
  required List<int> input,
  required List<int> key,
}) async {
  const truncateLength = 16;

  final mac = await _calculateHmacSha256(
    input: input,
    key: key,
  );

  return mac.bytes.sublist(0, truncateLength);
}

/// Calculates HMAC-SHA-256.
Future<Mac> _calculateHmacSha256({
  required List<int> input,
  required List<int> key,
}) async {
  final algorithm = Hmac.sha256();

  return algorithm.calculateMac(
    input,
    secretKey: SecretKey(key),
  );
}

import 'dart:convert';

import 'package:logging/logging.dart';

import 'package:omemo_dart/src/common/constants.dart';
import 'package:omemo_dart/src/crypto/crypto.dart';
import 'package:omemo_dart/src/models/errors.dart';
import 'package:omemo_dart/src/helpers.dart';
import 'package:omemo_dart/src/managers/ratchet_manager.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/models/omemo/errors.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/models/protobuf/schema.pb.dart';
import 'package:omemo_dart/src/trust/base.dart';

final _log = Logger('EncryptionService');

/// Result of payload encryption
class PayloadEncryptionResult {
  const PayloadEncryptionResult({
    required this.payloadKey,
    required this.ciphertext,
  });

  final List<int> payloadKey;
  final List<int>? ciphertext;
}

/// Result of device key encryption
class DeviceEncryptionResult {
  const DeviceEncryptionResult({
    required this.encryptedKey,
    required this.error,
  });

  final EncryptedKey? encryptedKey;
  final EncryptToJidError? error;

  bool get isSuccess => encryptedKey != null;
}

/// Service for handling encryption operations
class EncryptionService {
  const EncryptionService({
    required TrustManager trustManager,
  }) : _trustManager = trustManager;

  final TrustManager _trustManager;

  /// Prepares encryption keys and ciphertext for payload
  Future<PayloadEncryptionResult> prepareEncryptionKeys(
    String? payload,
  ) async {
    if (payload == null) {
      return PayloadEncryptionResult(
        payloadKey: List<int>.filled(32, 0x0),
        ciphertext: null,
      );
    }

    final rawKey = generateRandomBytes(32);
    final keys = await deriveEncryptionKeys(
      input: rawKey,
      info: omemoPayloadInfoString,
    );
    final ciphertext = await aes256CbcEncrypt(
      plaintext: utf8.encode(payload),
      key: keys.encryptionKey,
      iv: keys.iv,
    );
    final hmac = await truncatedHmac(
      input: ciphertext,
      key: keys.authenticationKey,
    );
    final payloadKey = concat([rawKey, hmac]);

    return PayloadEncryptionResult(
      payloadKey: payloadKey,
      ciphertext: ciphertext,
    );
  }

  /// Encrypts the payload key for a specific device
  Future<DeviceEncryptionResult> encryptKeyForDevice({
    required String jid,
    required int device,
    required String? payload,
    required List<int> payloadKey,
    required Map<RatchetMapKey, OMEMOKeyExchange> kexMessages,
    required RatchetManager ratchetManager,
  }) async {
    // Check if we should encrypt for this device
    // NOTE: Empty OMEMO messages are allowed to bypass trust decisions
    if (payload != null) {
      // Only encrypt to devices that are trusted
      if (!(await _trustManager.isTrusted(jid, device))) {
        return const DeviceEncryptionResult(
          encryptedKey: null,
          error: null, // Skip, not an error
        );
      }

      // Only encrypt to devices that are enabled
      if (!(await _trustManager.isEnabled(jid, device))) {
        return const DeviceEncryptionResult(
          encryptedKey: null,
          error: null, // Skip, not an error
        );
      }
    }

    // Check if the ratchet exists
    final ratchetKey = RatchetMapKey(jid, device);
    final ratchet = ratchetManager.getRatchet(ratchetKey);
    if (ratchet == null) {
      _log.warning('No ratchet for $jid:$device found.');
      return DeviceEncryptionResult(
        encryptedKey: null,
        error: EncryptToJidError(
          device,
          NoSessionWithDeviceError(),
        ),
      );
    }

    // Encrypt
    final authMessage = await ratchet.ratchetEncrypt(payloadKey);

    // Package
    if (kexMessages.containsKey(ratchetKey)) {
      final kexMessage = kexMessages[ratchetKey]!..message = authMessage;
      return DeviceEncryptionResult(
        encryptedKey: EncryptedKey(
          device,
          base64Encode(kexMessage.writeToBuffer()),
          true,
        ),
        error: null,
      );
    } else if (!ratchet.acknowledged) {
      // The ratchet as not yet been acked.
      // Keep sending the old KEX
      _log.finest('Using old KEX data for OMEMOKeyExchange');
      final kexMessage = OMEMOKeyExchange()
        ..pkId = ratchet.kex.pkId
        ..spkId = ratchet.kex.spkId
        ..ik = await ratchet.kex.ik.getBytes()
        ..ek = await ratchet.kex.ek.getBytes()
        ..message = authMessage;

      return DeviceEncryptionResult(
        encryptedKey: EncryptedKey(
          device,
          base64Encode(kexMessage.writeToBuffer()),
          true,
        ),
        error: null,
      );
    } else {
      // The ratchet exists and is acked
      return DeviceEncryptionResult(
        encryptedKey: EncryptedKey(
          device,
          base64Encode(authMessage.writeToBuffer()),
          false,
        ),
        error: null,
      );
    }
  }
}

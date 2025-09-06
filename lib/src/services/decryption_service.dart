import 'dart:convert';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:moxlib/moxlib.dart';
import 'package:omemo_dart/src/common/constants.dart';
import 'package:omemo_dart/src/crypto/crypto.dart';
import 'package:omemo_dart/src/helpers.dart';
import 'package:omemo_dart/src/models/errors.dart';
import 'package:omemo_dart/src/protocol/omemo/empty_message_handler.dart';

/// Service for handling decryption operations
class DecryptionService {
  const DecryptionService();

  static final Logger _log = Logger('DecryptionService');

  /// Decrypts and verifies HMAC of the message
  Future<Result<OmemoError, String?>> decryptAndVerifyHmac(
    List<int>? ciphertext,
    List<int> keyAndHmac,
  ) async {
    // Empty OMEMO messages should just have the key decrypted and/or session set up.
    if (ciphertext == null) {
      // Validate empty message format - key should be 32 zero bytes + HMAC
      final key = keyAndHmac.sublist(0, 32);
      if (!EmptyMessageHandler.isValidEmptyPayload(Uint8List.fromList(key))) {
        _log.warning('Received empty OMEMO message with invalid format. '
            'Expected 32 zero bytes but got different content. '
            'Processing anyway for backwards compatibility.');
        // TODO(omemo): Consider making this an error in future versions
      }
      return const Result(null);
    }

    final key = keyAndHmac.sublist(0, 32);
    final hmac = keyAndHmac.sublist(32, 48);
    final derivedKeys = await deriveEncryptionKeys(
      input: key,
      info: omemoPayloadInfoString,
    );
    final computedHmac = await truncatedHmac(
      input: ciphertext,
      key: derivedKeys.authenticationKey,
    );
    if (!listsEqual(hmac, computedHmac)) {
      return Result(InvalidMessageHMACError());
    }

    final result = await aes256CbcDecrypt(
      ciphertext: ciphertext,
      key: derivedKeys.encryptionKey,
      iv: derivedKeys.iv,
    );
    if (result.isType<MalformedCiphertextError>()) {
      return Result(
        result.get<MalformedCiphertextError>(),
      );
    }

    return Result(
      utf8.decode(
        result.get<List<int>>(),
      ),
    );
  }

  /// Verifies HMAC of the message
  Future<bool> verifyHmac(
    List<int> ciphertext,
    List<int> keyAndHmac,
  ) async {
    final key = keyAndHmac.sublist(0, 32);
    final hmac = keyAndHmac.sublist(32, 48);
    final derivedKeys = await deriveEncryptionKeys(
      input: key,
      info: omemoPayloadInfoString,
    );
    final computedHmac = await truncatedHmac(
      input: ciphertext,
      key: derivedKeys.authenticationKey,
    );
    return listsEqual(hmac, computedHmac);
  }

  /// Decrypts payload using key
  Future<String?> decryptPayload(
    List<int> ciphertext,
    List<int> key,
  ) async {
    final derivedKeys = await deriveEncryptionKeys(
      input: key,
      info: omemoPayloadInfoString,
    );

    final result = await aes256CbcDecrypt(
      ciphertext: ciphertext,
      key: derivedKeys.encryptionKey,
      iv: derivedKeys.iv,
    );

    if (result.isType<MalformedCiphertextError>()) {
      return null;
    }

    return utf8.decode(result.get<List<int>>());
  }
}

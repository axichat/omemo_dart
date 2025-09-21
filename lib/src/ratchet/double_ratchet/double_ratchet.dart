import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:hex/hex.dart';
import 'package:meta/meta.dart';
import 'package:moxlib/moxlib.dart';
import 'package:omemo_dart/src/common/constants.dart';
import 'package:omemo_dart/src/crypto/crypto.dart';
import 'package:omemo_dart/src/crypto/double_ratchet/kdf.dart';
import 'package:omemo_dart/src/helpers.dart';
import 'package:omemo_dart/src/models/errors.dart';
import 'package:omemo_dart/src/models/keys.dart';
import 'package:omemo_dart/src/models/protobuf/schema.pb.dart';
import 'package:omemo_dart/src/ratchet/ratchet_state.dart';
import 'package:omemo_dart/src/ratchet/skip_key_manager.dart';

// SkippedKey and KeyExchangeData moved to separate files

const _doubleRatchetSerializationVersion = 2;

class OmemoDoubleRatchet {
  OmemoDoubleRatchet._(
    this._state,
    this._skipKeyManager, [
    Map<String, dynamic>? passthroughState,
  ]) : _passthroughState =
            Map<String, dynamic>.from(passthroughState ?? const {});

  /// The immutable state of the ratchet.
  RatchetState _state;

  /// Manager for skipped message keys.
  final SkipKeyManager _skipKeyManager;

  /// Holds opaque state we do not yet understand but should round-trip.
  final Map<String, dynamic> _passthroughState;

  // Getters for state properties
  OmemoKeyPair get dhs => _state.dhs;
  OmemoPublicKey? get dhr => _state.dhr;
  List<int> get rk => _state.rk;
  List<int>? get cks => _state.cks;
  List<int>? get ckr => _state.ckr;
  int get ns => _state.ns;
  int get nr => _state.nr;
  int get pn => _state.pn;
  OmemoPublicKey get ik => _state.ik;
  List<int> get sessionAd => _state.sessionAd;
  bool get acknowledged => _state.acknowledged;
  KeyExchangeData get kex => _state.kex;

  /// Returns a copy of opaque fields we do not yet interpret but keep persistent.
  Map<String, dynamic> get futureState =>
      Map<String, dynamic>.from(_passthroughState);

  /// Merges [newState] into the preserved future-state map for passthrough data.
  void mergeFutureState(Map<String, dynamic> newState) {
    _passthroughState.addAll(newState);
  }

  Future<Map<String, dynamic>> toSerializable() async {
    final serialized = <String, dynamic>{
      'version': _doubleRatchetSerializationVersion,
      'state': await _state.toSerializable(),
      'skipKeys': await _skipKeyManager.toSerializable(),
    };
    serialized.addAll(_passthroughState);
    return serialized;
  }

  static Future<OmemoDoubleRatchet> fromSerializable(
    Map<String, dynamic> json,
  ) async {
    final jsonCopy = Map<String, dynamic>.from(json);

    final stateRaw = jsonCopy.remove('state');
    if (stateRaw == null) {
      throw ArgumentError('Missing ratchet state in serialized data');
    }

    final state = await RatchetState.fromSerializable(
      Map<String, dynamic>.from(stateRaw as Map),
    );

    final skipKeysRaw = jsonCopy.remove('skipKeys');
    final skipKeyManager = skipKeysRaw != null
        ? await SkipKeyManager.fromSerializable(
            Map<String, dynamic>.from(skipKeysRaw as Map),
          )
        : SkipKeyManager();

    jsonCopy.remove('version');

    return OmemoDoubleRatchet._(state, skipKeyManager, jsonCopy);
  }

  /// Sets the acknowledged status.
  set acknowledged(bool value) {
    _state = _state.copyWith(acknowledged: value);
  }

  /// Create an OMEMO session using the Signed Pre Key [spk], the shared secret [sk] that
  /// was obtained using a X3DH and the associated data [ad] that was also obtained through
  /// a X3DH. [ik] refers to Bob's (the receiver's) IK public key.
  static Future<OmemoDoubleRatchet> initiateNewSession(
    OmemoPublicKey spk,
    int spkId,
    OmemoPublicKey ik,
    OmemoPublicKey ownIk,
    OmemoPublicKey ek,
    List<int> sk,
    List<int> ad,
    int pkId,
  ) async {
    final dhs = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
    final rkOutput = await kdfRk(
      sk,
      await omemoDH(
        kp: dhs,
        pk: spk,
        identityKey: 0,
      ),
    );
    final rk = rkOutput.sublist(0, 32);
    final cks = rkOutput.sublist(32, 64);

    final state = RatchetState(
      dhs: dhs,
      dhr: spk,
      rk: rk,
      cks: cks,
      ckr: null,
      ns: 0,
      nr: 0,
      pn: 0,
      ik: ik,
      sessionAd: ad,
      acknowledged: false,
      kex: KeyExchangeData(pkId, spkId, ownIk, ek),
    );

    return OmemoDoubleRatchet._(state, SkipKeyManager());
  }

  /// Create an OMEMO session that was not initiated by the caller using the used Signed
  /// Pre Key keypair [spk], the shared secret [sk] that was obtained through a X3DH and
  /// the associated data [ad] that was also obtained through a X3DH. [ik] refers to
  /// Alice's (the initiator's) IK public key.
  static Future<OmemoDoubleRatchet> acceptNewSession(
    OmemoKeyPair spk,
    int spkId,
    OmemoPublicKey ik,
    int pkId,
    OmemoPublicKey ek,
    List<int> sk,
    List<int> ad,
  ) async {
    final state = RatchetState(
      dhs: spk,
      dhr: null,
      rk: sk,
      cks: null,
      ckr: null,
      ns: 0,
      nr: 0,
      pn: 0,
      ik: ik,
      sessionAd: ad,
      acknowledged: true,
      kex: KeyExchangeData(pkId, spkId, ik, ek),
    );

    return OmemoDoubleRatchet._(state, SkipKeyManager());
  }

  /// Performs a DH ratchet step with new public key from [header].
  Future<void> _performDHRatchet(OMEMOMessage header) async {
    final newDhr = OmemoPublicKey.fromBytes(header.dhPub, KeyPairType.x25519);

    final rkOutput1 = await kdfRk(
      _state.rk,
      await omemoDH(kp: _state.dhs, pk: newDhr, identityKey: 0),
    );
    final newRk1 = rkOutput1.sublist(0, 32);
    final ckr = rkOutput1.sublist(32, 64);

    final newDhs = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
    final rkOutput2 = await kdfRk(
      newRk1,
      await omemoDH(kp: newDhs, pk: newDhr, identityKey: 0),
    );
    final newRk2 = rkOutput2.sublist(0, 32);
    final cks = rkOutput2.sublist(32, 64);

    _state = _state.copyWith(
      dhs: newDhs,
      dhr: newDhr,
      rk: newRk2,
      cks: cks,
      ckr: ckr,
      pn: _state.ns,
      ns: 0,
      nr: 0,
    );
  }

  /// Skip message keys until receive counter equals [until].
  Future<OmemoError?> _skipMessageKeys(
    int until, [
    OmemoPublicKey? dhKey,
  ]) async {
    if (_state.nr + maxSkip < until) {
      return SkippingTooManyKeysError();
    }

    if (_state.ckr == null || _state.dhr == null) {
      return null;
    }

    // Early return if no keys to skip
    if (_state.nr >= until) {
      return null;
    }

    var currentCkr = _state.ckr!;
    var currentNr = _state.nr;

    while (currentNr < until) {
      final newCkr = await kdfCk(currentCkr, kdfCkNextChainKey);
      final mk = await kdfCk(currentCkr, kdfCkNextMessageKey);
      currentCkr = newCkr;

      final keyForStorage = dhKey ?? _state.dhr!;
      _skipKeyManager.addSkippedKey(
        SkippedKey(keyForStorage, currentNr + 1),
        mk,
      );
      currentNr++;
    }

    _state = _state.copyWith(ckr: currentCkr, nr: currentNr);
    return null;
  }

  /// Derives message keys from [mk].
  Future<HkdfKeyResult> _deriveMessageKeys(List<int> mk) async {
    final result =
        await deriveEncryptionKeys(input: mk, info: encryptHkdfInfoString);

    return result;
  }

  /// Verifies HMAC for the message.
  Future<bool> _verifyMessageHmac(
    OMEMOAuthenticatedMessage message,
    List<int> authKey,
  ) async {
    final hmacInput = concat([_state.sessionAd, message.message]);
    final hmacResult = await truncatedHmac(
      input: hmacInput,
      key: authKey,
    );

    return listsEqual(hmacResult, message.mac);
  }

  /// Decrypts ciphertext using derived keys.
  Future<Result<OmemoError, List<int>>> _decryptPayload(
    List<int> ciphertext,
    HkdfKeyResult keys,
  ) async {
    final plaintext = await aes256CbcDecrypt(
      ciphertext: ciphertext,
      key: keys.encryptionKey,
      iv: keys.iv,
    );
    if (plaintext.isType<MalformedCiphertextError>()) {
      return Result(plaintext.get<MalformedCiphertextError>());
    }
    return Result(plaintext.get<List<int>>());
  }

  /// Decrypt [ciphertext] using message key [mk].
  Future<Result<OmemoError, List<int>>> _decrypt(
    OMEMOAuthenticatedMessage message,
    List<int> ciphertext,
    List<int> mk,
  ) async {
    final keys = await _deriveMessageKeys(mk);

    if (!await _verifyMessageHmac(message, keys.authenticationKey)) {
      return Result(InvalidMessageHMACError());
    }

    return _decryptPayload(ciphertext, keys);
  }

  /// Attempts to decrypt using skipped keys.
  Future<List<int>?> _trySkippedMessageKeys(
    OMEMOAuthenticatedMessage message,
    OMEMOMessage header,
  ) async {
    final dhPubKey = OmemoPublicKey.fromBytes(header.dhPub, KeyPairType.x25519);
    final key = SkippedKey(dhPubKey, header.n);

    final mk = _skipKeyManager.getAndRemoveSkippedKey(key);
    if (mk == null) {
      return null;
    }

    final result = await _decrypt(message, header.ciphertext, mk);
    return result.isType<OmemoError>() ? null : result.get<List<int>>();
  }

  /// Processes header for new DH ratchet if needed.
  Future<OmemoError?> _processHeaderForRatchet(OMEMOMessage header) async {
    if (_state.dhr == null ||
        !listsEqual(header.dhPub, await _state.dhr!.getBytes())) {
      final skipResult = await _skipMessageKeys(header.pn);
      if (skipResult != null) {
        return skipResult;
      }
      await _performDHRatchet(header);
    }
    return null;
  }

  /// Advances the receive chain and gets message key.
  Future<List<int>> _advanceReceiveChain() async {
    final ck = await kdfCk(_state.ckr!, kdfCkNextChainKey);
    final mk = await kdfCk(_state.ckr!, kdfCkNextMessageKey);

    _state = _state.copyWith(ckr: ck, nr: _state.nr + 1);
    return mk;
  }

  /// Decrypt the payload embedded in [message].
  Future<Result<OmemoError, List<int>>> ratchetDecrypt(
    OMEMOAuthenticatedMessage message,
  ) async {
    final header = OMEMOMessage.fromBuffer(message.message);

    // Try skipped keys first
    final skippedPlaintext = await _trySkippedMessageKeys(message, header);
    if (skippedPlaintext != null) {
      return Result(skippedPlaintext);
    }

    // Handle DH ratchet if needed
    final ratchetError = await _processHeaderForRatchet(header);
    if (ratchetError != null) {
      return Result(ratchetError);
    }

    // Skip to just before the target message number
    final headerDhKey =
        OmemoPublicKey.fromBytes(header.dhPub, KeyPairType.x25519);
    final skipError = await _skipMessageKeys(header.n - 1, headerDhKey);
    if (skipError != null) {
      return Result(skipError);
    }

    // Verify we're at the correct position
    if (_state.nr != header.n - 1) {
      return Result(InvalidMessageHMACError());
    }

    final mk = await _advanceReceiveChain();
    return _decrypt(message, header.ciphertext, mk);
  }

  /// Advances the send chain and gets message key.
  Future<List<int>> _advanceSendChain() async {
    final ck = await kdfCk(_state.cks!, kdfCkNextChainKey);
    final mk = await kdfCk(_state.cks!, kdfCkNextMessageKey);

    _state = _state.copyWith(cks: ck, ns: _state.ns + 1);
    return mk;
  }

  /// Encrypts plaintext with derived keys.
  Future<List<int>> _encryptWithKeys(
    List<int> plaintext,
    HkdfKeyResult keys,
  ) async {
    return aes256CbcEncrypt(
      plaintext: plaintext,
      key: keys.encryptionKey,
      iv: keys.iv,
    );
  }

  /// Creates message header with current state.
  Future<OMEMOMessage> _createMessageHeader(List<int> ciphertext) async {
    return OMEMOMessage()
      ..dhPub = await _state.dhs.pk.getBytes()
      ..pn = _state.pn
      ..n = _state.ns
      ..ciphertext = ciphertext;
  }

  /// Creates authenticated message with HMAC.
  Future<OMEMOAuthenticatedMessage> _createAuthenticatedMessage(
    List<int> headerBytes,
    List<int> authKey,
  ) async {
    final newAd = concat([_state.sessionAd, headerBytes]);
    final hmac = await truncatedHmac(input: newAd, key: authKey);

    return OMEMOAuthenticatedMessage()
      ..mac = hmac
      ..message = headerBytes;
  }

  /// Encrypt the payload [plaintext] using the double ratchet.
  Future<OMEMOAuthenticatedMessage> ratchetEncrypt(List<int> plaintext) async {
    // Advance send chain (increments ns counter)
    final mk = await _advanceSendChain();

    // Generate encryption keys
    final keys = await _deriveMessageKeys(mk);

    // Encrypt plaintext
    final ciphertext = await _encryptWithKeys(plaintext, keys);

    // Create and serialize header
    final header = await _createMessageHeader(ciphertext);
    final headerBytes = header.writeToBuffer();

    // Create authenticated message
    return _createAuthenticatedMessage(headerBytes, keys.authenticationKey);
  }

  /// Returns a copy of the ratchet.
  OmemoDoubleRatchet clone() {
    final stateCopy = RatchetState(
      dhs: _state.dhs,
      dhr: _state.dhr,
      rk: List.from(_state.rk),
      cks: _state.cks != null ? List.from(_state.cks!) : null,
      ckr: _state.ckr != null ? List.from(_state.ckr!) : null,
      ns: _state.ns,
      nr: _state.nr,
      pn: _state.pn,
      ik: _state.ik,
      sessionAd: List.from(_state.sessionAd),
      acknowledged: _state.acknowledged,
      kex: _state.kex,
    );

    return OmemoDoubleRatchet._(
      stateCopy,
      _skipKeyManager.clone(),
      _passthroughState,
    );
  }

  /// Computes the fingerprint of the double ratchet.
  Future<String> get fingerprint async {
    final curveKey = await _state.ik.toCurve25519();
    return HEX.encode(await curveKey.getBytes());
  }

  @visibleForTesting
  Future<bool> equals(OmemoDoubleRatchet other) async {
    final dhrMatch = _state.dhr == null
        ? other._state.dhr == null
        : other._state.dhr != null &&
            // ignore: invalid_use_of_visible_for_testing_member
            await _state.dhr!.equals(other._state.dhr!);

    final ckrMatch = _state.ckr == null
        ? other._state.ckr == null
        : other._state.ckr != null &&
            listsEqual(_state.ckr!, other._state.ckr!);

    final cksMatch = _state.cks == null
        ? other._state.cks == null
        : other._state.cks != null &&
            listsEqual(_state.cks!, other._state.cks!);

    // ignore: invalid_use_of_visible_for_testing_member
    final dhsMatch = await _state.dhs.equals(other._state.dhs);
    // ignore: invalid_use_of_visible_for_testing_member
    final ikMatch = await _state.ik.equals(other._state.ik);

    return dhsMatch &&
        ikMatch &&
        dhrMatch &&
        listsEqual(_state.rk, other._state.rk) &&
        cksMatch &&
        ckrMatch &&
        _state.ns == other._state.ns &&
        _state.nr == other._state.nr &&
        _state.pn == other._state.pn &&
        listsEqual(_state.sessionAd, other._state.sessionAd);
  }
}

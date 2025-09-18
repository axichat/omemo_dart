import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:collection/collection.dart';
import 'package:cryptography/cryptography.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:moxlib/moxlib.dart';
import 'package:omemo_dart/src/crypto/x3dh/x3dh.dart';
import 'package:omemo_dart/src/helpers.dart';
import 'package:omemo_dart/src/managers/device_list_manager.dart';
import 'package:omemo_dart/src/managers/ratchet_manager.dart';
import 'package:omemo_dart/src/models/errors.dart';
import 'package:omemo_dart/src/models/keys.dart';
import 'package:omemo_dart/src/models/omemo/decryption_result.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/encryption_result.dart';
import 'package:omemo_dart/src/models/omemo/errors.dart';
import 'package:omemo_dart/src/models/omemo/fingerprint.dart';
import 'package:omemo_dart/src/models/omemo/queue.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_data.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/models/protobuf/schema.pb.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';
import 'package:omemo_dart/src/protocol/validators/stanza_validator.dart';
import 'package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart';
import 'package:omemo_dart/src/services/decryption_service.dart';
import 'package:omemo_dart/src/services/encryption_service.dart';
import 'package:omemo_dart/src/services/key_exchange_service.dart';
import 'package:omemo_dart/src/trust/base.dart';
import 'package:synchronized/synchronized.dart';

class OmemoDataPackage {
  const OmemoDataPackage(this.devices, this.ratchets);

  /// The device list for the given JID.
  final List<int> devices;

  /// The ratchets for the JID.
  final Map<RatchetMapKey, OmemoDoubleRatchet> ratchets;
}

/// Result of payload encryption
class _PayloadEncryptionResult {
  const _PayloadEncryptionResult({
    required this.payloadKey,
    required this.ciphertext,
  });

  final List<int> payloadKey;
  final List<int>? ciphertext;
}

/// Result of ratchet creation process
class _RatchetCreationResult {
  const _RatchetCreationResult({
    required this.encryptionErrors,
    required this.newRatchets,
    required this.replacedRatchets,
    required this.kexMessages,
  });

  final Map<String, List<EncryptToJidError>> encryptionErrors;
  final Map<String, List<int>> newRatchets;
  final Map<String, List<int>> replacedRatchets;
  final Map<RatchetMapKey, OMEMOKeyExchange> kexMessages;
}

/// Result of creating a ratchet from a bundle
class _RatchetFromBundleResult {
  const _RatchetFromBundleResult({
    this.ratchetKey,
    this.ratchet,
    this.kexMessage,
    this.error,
  });

  final RatchetMapKey? ratchetKey;
  final OmemoDoubleRatchet? ratchet;
  final OMEMOKeyExchange? kexMessage;
  final EncryptToJidError? error;
}

class _RatchetBuildRequest {
  const _RatchetBuildRequest({
    required this.bundle,
    required this.ik,
  });

  final Map<String, dynamic> bundle;
  final Map<String, dynamic> ik;

  Map<String, dynamic> toMap() => {
        'bundle': bundle,
        'ik': ik,
      };

  static _RatchetBuildRequest fromMap(Map<String, dynamic> json) {
    return _RatchetBuildRequest(
      bundle: Map<String, dynamic>.from(json['bundle'] as Map),
      ik: Map<String, dynamic>.from(json['ik'] as Map),
    );
  }
}

class _RatchetBuildResponse {
  const _RatchetBuildResponse.success({
    required this.ratchet,
    required this.kexBytes,
    required this.ratchetKeyJid,
    required this.ratchetKeyDevice,
    required this.opkId,
  })  : error = null,
        deviceId = null,
        errorMessage = null;

  const _RatchetBuildResponse.error({
    required this.error,
    this.deviceId,
    this.errorMessage,
  })  : ratchet = null,
        kexBytes = null,
        ratchetKeyJid = null,
        ratchetKeyDevice = null,
        opkId = null;

  final Map<String, dynamic>? ratchet;
  final List<int>? kexBytes;
  final String? ratchetKeyJid;
  final int? ratchetKeyDevice;
  final int? opkId;

  final String? error;
  final int? deviceId;
  final String? errorMessage;

  Map<String, dynamic> toMap() => error != null
      ? {
          'error': error,
          'deviceId': deviceId,
          if (errorMessage != null) 'message': errorMessage,
        }
      : {
          'ratchet': ratchet,
          'kex': base64Encode(kexBytes!),
          'ratchetKey': {
            'jid': ratchetKeyJid,
            'device': ratchetKeyDevice,
          },
          'opkId': opkId,
        };

  static _RatchetBuildResponse fromMap(Map<String, dynamic> json) {
    if (json['error'] != null) {
      return _RatchetBuildResponse.error(
        error: json['error'] as String,
        deviceId: json['deviceId'] as int?,
        errorMessage: json['message'] as String?,
      );
    }

    final ratchetKey = Map<String, dynamic>.from(json['ratchetKey'] as Map);

    return _RatchetBuildResponse.success(
      ratchet: Map<String, dynamic>.from(json['ratchet'] as Map),
      kexBytes: base64Decode(json['kex'] as String),
      ratchetKeyJid: ratchetKey['jid'] as String?,
      ratchetKeyDevice: ratchetKey['device'] as int?,
      opkId: json['opkId'] as int,
    );
  }
}

Future<Map<String, dynamic>> _buildRatchetInIsolate(
  Map<String, dynamic> requestMap,
) async {
  final request = _RatchetBuildRequest.fromMap(requestMap);
  final bundle = OmemoBundle.fromSerializable(request.bundle);
  final ik = await OmemoKeyPair.fromSerializable(request.ik);

  try {
    final kexResult = await x3dhFromBundle(bundle, ik);
    if (kexResult.isType<InvalidKeyExchangeSignatureError>()) {
      return _RatchetBuildResponse.error(
        error: 'invalid_signature',
        deviceId: bundle.id,
      ).toMap();
    }

    final x3dh = kexResult.get<X3DHAliceResult>();
    final ratchet = await OmemoDoubleRatchet.initiateNewSession(
      bundle.spk,
      bundle.spkId,
      bundle.ik,
      ik.pk,
      x3dh.ek.pk,
      x3dh.sk,
      x3dh.ad,
      x3dh.opkId,
    );

    final kexMessage = OMEMOKeyExchange()
      ..pkId = ratchet.kex.pkId
      ..spkId = ratchet.kex.spkId
      ..ik = await ratchet.kex.ik.getBytes()
      ..ek = await ratchet.kex.ek.getBytes();

    return _RatchetBuildResponse.success(
      ratchet: await ratchet.toSerializable(),
      kexBytes: kexMessage.writeToBuffer(),
      ratchetKeyJid: bundle.jid,
      ratchetKeyDevice: bundle.id,
      opkId: x3dh.opkId,
    ).toMap();
  } catch (error) {
    return _RatchetBuildResponse.error(
      error: 'exception',
      deviceId: bundle.id,
      errorMessage: error.toString(),
    ).toMap();
  }
}

/// Callback type definitions

/// Directly "package" [result] into an OMEMO message and send it to [recipientJid].
typedef SendEmptyOmemoMessageFunction = Future<void> Function(
  EncryptionResult result,
  String recipientJid,
);

/// Fetches the device list for [jid]. If no device list could be fetched, returns null.
typedef FetchDeviceListFunction = Future<List<int>?> Function(String jid);

/// Fetch the device bundle for the device with id @id of jid. If it cannot be fetched, return null.
typedef FetchDeviceBundleFunction = Future<OmemoBundle?> Function(
  String jid,
  int id,
);

/// Subscribes to the device list node of [jid].
typedef DeviceListSubscribeFunction = Future<void> Function(String jid);

/// Publishes the device bundle on our own PEP node.
typedef PublishDeviceBundleFunction = Future<void> Function(OmemoDevice device);

/// Commits the device list [devices] for [jid] to persistent storage.
typedef CommitDeviceListCallback = Future<void> Function(
  String jid,
  List<int> devices,
);

/// A stub implementation of [CommitDeviceListCallback].
Future<void> commitDeviceListStub(
  String _,
  List<int> __,
) async {}

/// Commits the mapping of the (new) ratchets in [ratchets] to persistent storage.
typedef CommitRatchetsCallback = Future<void> Function(
  List<OmemoRatchetData> ratchets,
);

/// A stub implementation of [CommitRatchetsCallback];
Future<void> commitRatchetsStub(List<OmemoRatchetData> _) async {}

/// Commits the device [device] to persistent storage.
typedef CommitDeviceCallback = Future<void> Function(OmemoDevice device);

/// A stub implementation of [CommitDeviceCallback].
Future<void> commitDeviceStub(OmemoDevice device) async {}

/// Removes the ratchets identified by their keys in [ratchets] from persistent storage.
typedef RemoveRatchetsFunction = Future<void> Function(
  List<RatchetMapKey> ratchets,
);

/// A stub implementation of [RemoveRatchetsFunction].
Future<void> removeRatchetsStub(List<RatchetMapKey> ratchets) async {}

/// Loads all the required data for the ratchets of [jid].
typedef LoadRatchetsCallback = Future<OmemoDataPackage?> Function(String jid);

/// A stub implementation of [LoadRatchetsCallback].
Future<OmemoDataPackage?> loadRatchetsStub(String _) async => null;

/// Result of device key encryption
class _DeviceEncryptionResult {
  const _DeviceEncryptionResult({
    required this.encryptedKey,
    required this.error,
  });

  final EncryptedKey? encryptedKey;
  final EncryptToJidError? error;

  bool get isSuccess => encryptedKey != null;
  bool get isError => error != null;
}

class OmemoManager {
  OmemoManager(
    this._device,
    this._trustManager,
    this.sendEmptyOmemoMessageImpl,
    this.fetchDeviceListImpl,
    this.fetchDeviceBundleImpl,
    this.subscribeToDeviceListNodeImpl,
    this.publishDeviceBundle, {
    this.commitRatchets = commitRatchetsStub,
    this.commitDeviceList = commitDeviceListStub,
    this.commitDevice = commitDeviceStub,
    this.removeRatchets = removeRatchetsStub,
    this.loadRatchets = loadRatchetsStub,
  })  : _ratchetManager = RatchetManager(
          commitRatchets: commitRatchets,
          removeRatchets: removeRatchets,
        ),
        _deviceListManager = DeviceListManager(
          commitDeviceList: commitDeviceList,
        ),
        _keyExchangeService = KeyExchangeService(
          fetchDeviceBundle: fetchDeviceBundleImpl,
        ),
        _encryptionService = EncryptionService(
          trustManager: _trustManager,
        ),
        _decryptionService = const DecryptionService();

  final Logger _log = Logger('OmemoManager');

  /// Manager for ratchets
  final RatchetManager _ratchetManager;

  /// Manager for device lists
  final DeviceListManager _deviceListManager;

  /// Service for key exchanges
  final KeyExchangeService _keyExchangeService;

  /// Service for encryption operations
  final EncryptionService _encryptionService;

  /// Service for decryption operations
  final DecryptionService _decryptionService;

  /// Functions for connecting with the OMEMO library

  /// Send an empty OMEMO:2 message using the encrypted payload @result to
  /// @recipientJid.
  final SendEmptyOmemoMessageFunction sendEmptyOmemoMessageImpl;

  /// Fetch the list of device ids associated with @jid. If the device list cannot be
  /// fetched, return null.
  final FetchDeviceListFunction fetchDeviceListImpl;

  /// Fetch the device bundle for the device with id @id of jid. If it cannot be fetched, return null.
  final FetchDeviceBundleFunction fetchDeviceBundleImpl;

  /// Subscribe to the device list PEP node of @jid.
  final DeviceListSubscribeFunction subscribeToDeviceListNodeImpl;

  /// Publishes the device bundle on the PEP node.
  final PublishDeviceBundleFunction publishDeviceBundle;

  /// Callback to commit the ratchet to persistent storage.
  final CommitRatchetsCallback commitRatchets;

  /// Callback to commit the device list to persistent storage.
  final CommitDeviceListCallback commitDeviceList;

  /// Callback to commit the device to persistent storage.
  final CommitDeviceCallback commitDevice;

  /// Callback to remove ratchets from persistent storage.
  final RemoveRatchetsFunction removeRatchets;

  /// Callback to load ratchets from persistent storage.
  final LoadRatchetsCallback loadRatchets;

  /// Map bare JID to whether we already tried to subscribe to the device list node.
  final Map<String, bool> _subscriptionMap = {};

  /// List of JIDs for which we cached trust data, the device list, and the ratchets.
  final List<String> _cachedJids = [];

  /// For preventing a race condition in encryption/decryption
  final RatchetAccessQueue _ratchetQueue = RatchetAccessQueue();

  /// The OmemoManager's trust management
  final TrustManager _trustManager;

  /// Our own keys...
  final Lock _deviceLock = Lock();
  // ignore: prefer_final_fields
  OmemoDevice _device;

  Future<void> _cacheJidsIfNeccessary(List<String> jids) async {
    for (final jid in jids) {
      await _cacheJidIfNeccessary(jid);
    }
  }

  Future<void> _cacheJidIfNeccessary(String jid) async {
    // JID is already cached. We don't have to do anything.
    if (_cachedJids.contains(jid)) {
      return;
    }

    _cachedJids.add(jid);
    final result = await loadRatchets(jid);
    if (result == null) {
      _log.fine('Did not load ratchet data for $jid. Assuming there is none.');
      return;
    }

    // Cache the data using managers
    _deviceListManager.loadDeviceList(jid, result.devices);
    _ratchetManager.loadRatchets(result.ratchets);

    // Load trust data
    await _trustManager.loadTrustData(jid);
  }

  Future<Result<OmemoError, String?>> _decryptAndVerifyHmac(
    List<int>? ciphertext,
    List<int> keyAndHmac,
  ) async {
    return _decryptionService.decryptAndVerifyHmac(ciphertext, keyAndHmac);
  }

  /// Fetches the device list from the server for [jid] and downloads OMEMO bundles
  /// for devices we have no session with.
  ///
  /// Returns a list of new bundles, that may be empty.
  Future<List<OmemoBundle>> _fetchNewOmemoBundles(String jid) async {
    // Do we have to request the device list or are we already up-to-date?
    if (!_deviceListManager.hasRequestedDeviceList(jid) ||
        !_deviceListManager.hasDeviceList(jid)) {
      final newDeviceList = await fetchDeviceListImpl(jid);
      if (newDeviceList != null) {
        // Update device list using manager
        await _deviceListManager.updateDeviceList(jid, newDeviceList);
      }
    }

    // Check that we have the device list
    final deviceList = _deviceListManager.getDeviceList(jid);
    if (deviceList == null) {
      _log.warning('$jid not tracked in device list.');
      return [];
    }

    final ownDevice = await getDevice();
    final existingRatchets = _ratchetManager.getAllRatchets().keys.toSet();

    return _keyExchangeService.fetchMissingBundles(
      jid,
      deviceList,
      existingRatchets,
      ownDevice,
    );
  }

  Future<void> _maybeSendEmptyMessage(
    RatchetMapKey key,
    bool created,
    bool replaced,
  ) async {
    final ratchet = _ratchetManager.getRatchet(key);
    if (ratchet == null) {
      _log.warning('Cannot send empty message for $key: ratchet not found');
      return;
    }

    if (ratchet.acknowledged) {
      // The ratchet is acknowledged
      _log.finest(
        'Checking whether to heartbeat to ${key.jid}, ratchet.nr (${ratchet.nr}) >= 53: ${ratchet.nr >= 53}, created: $created, replaced: $replaced',
      );
      if (ratchet.nr >= 53 || created || replaced) {
        await sendEmptyOmemoMessageImpl(
          await _onOutgoingStanzaImpl(
            OmemoOutgoingStanza(
              [key.jid],
              null,
            ),
          ),
          key.jid,
        );
      }
    } else {
      // Ratchet is not acknowledged
      _log.finest('Sending acknowledgement heartbeat to ${key.jid}');
      await _ratchetAcknowledged(key.jid, key.deviceId);
      await sendEmptyOmemoMessageImpl(
        await _onOutgoingStanzaImpl(
          OmemoOutgoingStanza(
            [key.jid],
            null,
          ),
        ),
        key.jid,
      );
    }
  }

  ///
  Future<DecryptionResult> onIncomingStanza(OmemoIncomingStanza stanza) async {
    // NEW: Validate incoming stanza
    final validation = StanzaValidator.validateIncoming(stanza);
    if (!validation.isValid) {
      return DecryptionResult(
        null,
        null,
        const {},
        const {},
        ValidationError(validation.errors.join('; ')),
      );
    }

    return _ratchetQueue.synchronized(
      [stanza.bareSenderJid],
      () => _onIncomingStanzaImpl(stanza),
    );
  }

  /// Validates and extracts the encrypted key for our device
  Future<DecryptionResult?> _validateIncomingKey(
    OmemoIncomingStanza stanza,
  ) async {
    final deviceId = await getDeviceId();
    final key = stanza.keys.firstWhereOrNull((key) => key.rid == deviceId);

    if (key == null) {
      return DecryptionResult(
        null,
        null,
        const {},
        const {},
        NotEncryptedForDeviceError(),
      );
    }

    if (key.value.isEmpty) {
      return DecryptionResult(
        null,
        null,
        const {},
        const {},
        MalformedEncryptedKeyError(),
      );
    }

    return null; // Valid key, continue processing
  }

  /// Determines whether to process message as KEX or authenticated message
  Future<bool> _determineProcessingMode(
    EncryptedKey key,
    RatchetMapKey ratchetKey,
  ) async {
    final processAsKex = key.kex;
    final ratchetAlreadyExists = _ratchetManager.hasRatchet(ratchetKey);

    if (!key.kex || !ratchetAlreadyExists) {
      return processAsKex;
    }

    final ratchet = _ratchetManager.getRatchet(ratchetKey)!;
    final kexMessage = OMEMOKeyExchange.fromBuffer(key.data);
    final ratchetEk = await ratchet.kex.ek.getBytes();
    final sameEk = listsEqual(kexMessage.ek, ratchetEk);

    _log.finest('kexMessage.ek == ratchetEk: $sameEk');
    return !sameEk;
  }

  /// Finds the correct signed prekey for the KEX message
  OmemoKeyPair? _findCorrectSignedPrekey(
    OMEMOKeyExchange kexMessage,
    OmemoDevice device,
  ) {
    if (kexMessage.spkId == device.spkId) {
      return device.spk;
    } else if (kexMessage.spkId == device.oldSpkId) {
      return device.oldSpk;
    }
    return null;
  }

  /// Builds a new ratchet from KEX message data
  Future<OmemoDoubleRatchet> _buildNewRatchetFromKex(
    OMEMOKeyExchange kexMessage,
    OmemoKeyPair spk,
    OmemoKeyPair opk,
    OmemoDevice device,
  ) async {
    final kexIk = OmemoPublicKey.fromBytes(
      kexMessage.ik,
      KeyPairType.ed25519,
    );
    final kexEk = OmemoPublicKey.fromBytes(
      kexMessage.ek,
      KeyPairType.x25519,
    );
    final kex = await x3dhFromInitialMessage(
      X3DHMessage(kexIk, kexEk, kexMessage.pkId),
      spk,
      opk,
      device.ik,
    );

    return OmemoDoubleRatchet.acceptNewSession(
      spk,
      kexMessage.spkId,
      kexIk,
      kexMessage.pkId,
      kexEk,
      kex.sk,
      kex.ad,
    );
  }

  /// Processes a KEX message and creates new ratchet session
  Future<DecryptionResult> _processKexMessage(
    OmemoIncomingStanza stanza,
    EncryptedKey key,
    RatchetMapKey ratchetKey,
    bool ratchetAlreadyExists,
  ) async {
    _log.finest('Decoding message as OMEMOKeyExchange');
    final kexMessage = OMEMOKeyExchange.fromBuffer(key.data);

    final device = await getDevice();
    final spk = _findCorrectSignedPrekey(kexMessage, device);
    if (spk == null) {
      return DecryptionResult(
        null,
        null,
        const {},
        const {},
        UnknownSignedPrekeyError(),
      );
    }

    final opk = device.opks[kexMessage.pkId];
    if (opk == null) {
      return DecryptionResult(
        null,
        null,
        const {},
        const {},
        UnknownOnetimePrekeyError(),
      );
    }

    final ratchet = await _buildNewRatchetFromKex(
      kexMessage,
      spk,
      opk,
      device,
    );

    // Decrypt the symmetric key
    final keyAndHmac = await ratchet.ratchetDecrypt(kexMessage.message);
    if (keyAndHmac.isType<OmemoError>()) {
      final error = keyAndHmac.get<OmemoError>();
      _log.warning('Failed to decrypt symmetric key: $error');
      return DecryptionResult(null, null, const {}, const {}, error);
    }

    // Decrypt and verify payload
    Result<OmemoError, String?> result;
    if (stanza.payload != null) {
      result = await _decryptAndVerifyHmac(
        stanza.payload?.fromBase64(),
        keyAndHmac.get<List<int>>(),
      );
      if (result.isType<OmemoError>()) {
        final error = result.get<OmemoError>();
        _log.warning('Decrypting payload failed: $error');
        return DecryptionResult(null, null, const {}, const {}, error);
      }
    } else {
      result = const Result(null);
    }

    // Handle empty messages
    if (result.get<String?>() == null && !ratchet.acknowledged) {
      ratchet.acknowledged = true;
    }

    // Commit ratchet and notify
    _ratchetManager.addRatchet(ratchetKey, ratchet);
    _deviceListManager.addDevice(stanza.bareSenderJid, stanza.senderDeviceId);
    await _ratchetManager.commitRatchetChanges([ratchetKey]);
    await _trustManager.onNewSession(
      stanza.bareSenderJid,
      stanza.senderDeviceId,
    );

    // Replace OPK if not catchup
    if (!stanza.isCatchup) {
      await _replaceOnetimePrekey(kexMessage.pkId);
    }

    // Send heartbeat
    await _maybeSendEmptyMessage(ratchetKey, true, ratchetAlreadyExists);

    final newlyCreatedDevice = {
      stanza.bareSenderJid: [stanza.senderDeviceId],
    };
    return DecryptionResult(
      result.get<String?>(),
      kexMessage.pkId,
      ratchetAlreadyExists ? {} : newlyCreatedDevice,
      ratchetAlreadyExists ? newlyCreatedDevice : {},
      null,
    );
  }

  /// Replaces a one-time prekey
  Future<void> _replaceOnetimePrekey(int pkId) async {
    await _deviceLock.synchronized(() async {
      _device = await _device.replaceOnetimePrekey(pkId);
      await commitDevice(_device);
      unawaited(publishDeviceBundle(_device));
    });
  }

  /// Processes an authenticated message (non-KEX)
  Future<DecryptionResult> _processAuthenticatedMessage(
    OmemoIncomingStanza stanza,
    EncryptedKey key,
    RatchetMapKey ratchetKey,
  ) async {
    // Check if we have a ratchet for this device
    if (!_ratchetManager.hasRatchet(ratchetKey)) {
      _deviceListManager.addDevice(stanza.bareSenderJid, stanza.senderDeviceId);
      final emptyResult = await _sendOmemoHeartbeat(stanza.bareSenderJid);

      return DecryptionResult(
        null,
        null,
        emptyResult.newRatchets,
        emptyResult.replacedRatchets,
        NoSessionWithDeviceError(),
      );
    }

    _log.finest('Decoding message as OMEMOAuthenticatedMessage');
    final ratchet = _ratchetManager.getRatchet(ratchetKey)!.clone();

    // Extract the authenticated message
    final authMessage = _extractAuthMessage(key);

    // Decrypt the symmetric key
    final keyAndHmac = await ratchet.ratchetDecrypt(authMessage);
    if (keyAndHmac.isType<OmemoError>()) {
      final error = keyAndHmac.get<OmemoError>();
      _log.warning('Failed to decrypt symmetric key: $error');
      return DecryptionResult(null, null, const {}, const {}, error);
    }

    // Decrypt the payload
    Result<OmemoError, String?> result;
    if (stanza.payload != null) {
      result = await _decryptAndVerifyHmac(
        stanza.payload?.fromBase64(),
        keyAndHmac.get<List<int>>(),
      );
      if (result.isType<OmemoError>()) {
        final error = result.get<OmemoError>();
        _log.warning('Failed to decrypt message: $error');
        return DecryptionResult(null, null, const {}, const {}, error);
      }
    } else {
      result = const Result(null);
    }

    // Handle empty messages
    if (result.get<String?>() == null && !ratchet.acknowledged) {
      ratchet.acknowledged = true;
    }

    // Commit the ratchet and send heartbeat
    _ratchetManager.addRatchet(ratchetKey, ratchet);
    await _ratchetManager.commitRatchetChanges([ratchetKey]);

    // For catch-up messages, always send empty message after processing
    if (stanza.isCatchup) {
      await _maybeSendEmptyMessage(ratchetKey, true, false);
    } else {
      await _maybeSendEmptyMessage(ratchetKey, false, false);
    }

    return DecryptionResult(
      result.get<String?>(),
      null,
      const {},
      const {},
      null,
    );
  }

  /// Extracts authenticated message from encrypted key
  OMEMOAuthenticatedMessage _extractAuthMessage(EncryptedKey key) {
    if (key.kex) {
      _log.finest('Extracting OMEMOAuthenticatedMessage from OMEMOKeyExchange');
      return OMEMOKeyExchange.fromBuffer(key.data).message;
    } else {
      return OMEMOAuthenticatedMessage.fromBuffer(key.data);
    }
  }

  /// Creates new ratchets for devices that need them
  Future<_RatchetCreationResult> _createNewRatchetsForDevices(
    List<String> recipientJids,
  ) async {
    final encryptionErrors = <String, List<EncryptToJidError>>{};
    final addedRatchetKeys = <RatchetMapKey>[];
    final newRatchets = <String, List<int>>{};
    final replacedRatchets = <String, List<int>>{};
    final kexMessages = <RatchetMapKey, OMEMOKeyExchange>{};

    for (final jid in recipientJids) {
      final newBundles = await _fetchNewOmemoBundles(jid);
      if (newBundles.isEmpty) continue;

      for (final bundle in newBundles) {
        final result = await _createRatchetFromBundle(bundle, jid);
        if (result.error != null) {
          encryptionErrors.appendOrCreate(jid, result.error!);
          continue;
        }

        final ratchetKey = result.ratchetKey!;
        final ratchet = result.ratchet!;

        // Track ratchet status
        if (_ratchetManager.hasRatchet(ratchetKey)) {
          replacedRatchets.appendOrCreate(ratchetKey.jid, ratchetKey.deviceId);
        } else {
          newRatchets.appendOrCreate(ratchetKey.jid, ratchetKey.deviceId);
        }

        // Store ratchet and track for commit
        _ratchetManager.addRatchet(ratchetKey, ratchet);
        addedRatchetKeys.add(ratchetKey);
        kexMessages[ratchetKey] = result.kexMessage!;

        // Initialize trust
        await _trustManager.onNewSession(jid, bundle.id);
      }
    }

    // Commit new ratchets
    if (addedRatchetKeys.isNotEmpty) {
      await _ratchetManager.commitRatchetChanges(addedRatchetKeys);
    }

    return _RatchetCreationResult(
      encryptionErrors: encryptionErrors,
      newRatchets: newRatchets,
      replacedRatchets: replacedRatchets,
      kexMessages: kexMessages,
    );
  }

  /// Creates a ratchet from a bundle
  Future<_RatchetFromBundleResult> _createRatchetFromBundle(
    OmemoBundle bundle,
    String jid,
  ) async {
    _log.finest('Building new ratchet $jid:${bundle.id}');
    final ownDevice = await getDevice();
    final requestMap = _RatchetBuildRequest(
      bundle: bundle.toSerializable(),
      ik: await ownDevice.ik.toSerializable(),
    ).toMap();

    final responseMap = await Isolate.run(
      () => _buildRatchetInIsolate(requestMap),
    );
    final response = _RatchetBuildResponse.fromMap(
      Map<String, dynamic>.from(responseMap),
    );

    if (response.error != null) {
      if (response.error == 'invalid_signature') {
        return _RatchetFromBundleResult(
          error: EncryptToJidError(
            response.deviceId,
            InvalidKeyExchangeSignatureError(),
          ),
        );
      }

      _log.severe(
        'Ratchet isolate failed for $jid:${bundle.id}: '
        '${response.errorMessage ?? response.error}',
      );
      throw StateError(
        'Failed to create ratchet for $jid:${bundle.id}: '
        '${response.errorMessage ?? response.error}',
      );
    }

    final ratchetKey = RatchetMapKey(
      response.ratchetKeyJid!,
      response.ratchetKeyDevice!,
    );
    final ratchet = await OmemoDoubleRatchet.fromSerializable(
      Map<String, dynamic>.from(response.ratchet!),
    );
    final kexMessage = OMEMOKeyExchange.fromBuffer(response.kexBytes!);

    return _RatchetFromBundleResult(
      ratchetKey: ratchetKey,
      ratchet: ratchet,
      kexMessage: kexMessage,
    );
  }

  /// Prepares encryption keys and ciphertext for payload
  Future<_PayloadEncryptionResult> _prepareEncryptionKeys(
    String? payload,
  ) async {
    final result = await _encryptionService.prepareEncryptionKeys(payload);
    return _PayloadEncryptionResult(
      payloadKey: result.payloadKey,
      ciphertext: result.ciphertext,
    );
  }

  Future<DecryptionResult> _onIncomingStanzaImpl(
    OmemoIncomingStanza stanza,
  ) async {
    // Populate the cache
    await _cacheJidIfNeccessary(stanza.bareSenderJid);

    // Validate the incoming key
    final validationError = await _validateIncomingKey(stanza);
    if (validationError != null) {
      return validationError;
    }

    final deviceId = await getDeviceId();
    final key = stanza.keys.firstWhereOrNull(
      (key) => key.rid == deviceId,
    )!;

    final ratchetKey =
        RatchetMapKey(stanza.bareSenderJid, stanza.senderDeviceId);
    final processAsKex = await _determineProcessingMode(key, ratchetKey);

    // Process the message
    if (processAsKex) {
      return _processKexMessage(
        stanza,
        key,
        ratchetKey,
        _ratchetManager.hasRatchet(ratchetKey),
      );
    } else {
      return _processAuthenticatedMessage(stanza, key, ratchetKey);
    }
  }

  Future<EncryptionResult> onOutgoingStanza(OmemoOutgoingStanza stanza) async {
    // NEW: Validate outgoing stanza
    final validation = StanzaValidator.validateOutgoing(stanza);
    if (!validation.isValid) {
      throw ArgumentError('Invalid stanza: ${validation.errors.join('; ')}');
    }

    return _ratchetQueue.synchronized(
      stanza.recipientJids,
      () => _onOutgoingStanzaImpl(stanza),
    );
  }

  Future<EncryptionResult> _onOutgoingStanzaImpl(
    OmemoOutgoingStanza stanza,
  ) async {
    // Populate the cache
    await _cacheJidsIfNeccessary(stanza.recipientJids);

    // Encrypt the payload, if we have any
    final encryptionKeys = await _prepareEncryptionKeys(stanza.payload);

    // Create new ratchets for recipients
    final ratchetCreationResult = await _createNewRatchetsForDevices(
      stanza.recipientJids,
    );

    // Initialize result tracking
    final successfulEncryptions = Map<String, int>.fromEntries(
      stanza.recipientJids.map((jid) => MapEntry(jid, 0)),
    );
    final encryptionErrors = Map<String, List<EncryptToJidError>>.from(
      ratchetCreationResult.encryptionErrors,
    );

    // Encrypt the symmetric key for all devices.
    final encryptedKeys = <String, List<EncryptedKey>>{};
    for (final jid in stanza.recipientJids) {
      // Check if we know about any devices to use
      final devices = _deviceListManager.getDeviceList(jid);
      if (devices == null) {
        _log.info('No devices for $jid known. Skipping in encryption');
        encryptionErrors.appendOrCreate(
          jid,
          EncryptToJidError(
            null,
            NoKeyMaterialAvailableError(),
          ),
        );
        continue;
      }

      // Check if we have to subscribe to the device list
      if (!_subscriptionMap.containsKey(jid)) {
        unawaited(subscribeToDeviceListNodeImpl(jid));
        _subscriptionMap[jid] = true;
      }

      for (final device in devices) {
        final result = await _encryptKeyForDevice(
          jid: jid,
          device: device,
          payload: stanza.payload,
          payloadKey: encryptionKeys.payloadKey,
          kexMessages: ratchetCreationResult.kexMessages,
        );

        if (result.isError) {
          encryptionErrors.appendOrCreate(jid, result.error!);
        } else if (result.isSuccess) {
          encryptedKeys.appendOrCreate(jid, result.encryptedKey!);
          successfulEncryptions[jid] = successfulEncryptions[jid]! + 1;
        }
        // If neither error nor success, the device was skipped (trust/enablement)
      }
    }

    return EncryptionResult(
      encryptionKeys.ciphertext,
      encryptedKeys,
      encryptionErrors,
      ratchetCreationResult.newRatchets,
      ratchetCreationResult.replacedRatchets,
      successfulEncryptions.values.every((n) => n > 0),
      isEmptyMessage: stanza.payload == null,
    );
  }

  /// Encrypts the payload key for a single device
  Future<_DeviceEncryptionResult> _encryptKeyForDevice({
    required String jid,
    required int device,
    required String? payload,
    required List<int> payloadKey,
    required Map<RatchetMapKey, OMEMOKeyExchange> kexMessages,
  }) async {
    final result = await _encryptionService.encryptKeyForDevice(
      jid: jid,
      device: device,
      payload: payload,
      payloadKey: payloadKey,
      kexMessages: kexMessages,
      ratchetManager: _ratchetManager,
    );

    return _DeviceEncryptionResult(
      encryptedKey: result.encryptedKey,
      error: result.error,
    );
  }

  /// Sends an empty OMEMO message (heartbeat) to [jid].
  Future<void> sendOmemoHeartbeat(String jid) async {
    await _ratchetQueue.synchronized(
      [jid],
      () => _sendOmemoHeartbeat(jid),
    );
  }

  /// Like [sendOmemoHeartbeat], but does not acquire the lock for [jid].
  Future<EncryptionResult> _sendOmemoHeartbeat(String jid) async {
    final result = await _onOutgoingStanzaImpl(
      OmemoOutgoingStanza(
        [jid],
        null,
      ),
    );
    await sendEmptyOmemoMessageImpl(result, jid);
    return result;
  }

  Future<void> removeRatchet(RatchetMapKey key) async {
    await _ratchetQueue.synchronized(
      [key.jid],
      () async {
        _ratchetManager.removeRatchetFromMemory(key);
        await removeRatchets([key]);
      },
    );
  }

  /// Removes all ratchets associated with [jid].
  Future<void> removeAllRatchets(String jid) async {
    await _ratchetQueue.synchronized(
      [jid],
      () async {
        // Remove the ratchets using manager
        final keys = _ratchetManager.getRatchetKeysForJid(jid);
        await _ratchetManager.removeRatchetsPermanently(keys);

        // Tell the trust manager
        await _trustManager.removeTrustDecisionsForJid(jid);

        // Clear the device list
        await _deviceListManager.removeDeviceList(jid);
      },
    );
  }

  /// To be called when a update to the device list of [jid] is returned.
  /// [devices] is the list of device identifiers contained in the update.
  Future<void> onDeviceListUpdate(String jid, List<int> devices) async {
    await _ratchetQueue.synchronized(
      [jid],
      () async {
        // Update device list using manager
        await _deviceListManager.updateDeviceList(jid, devices);
      },
    );
  }

  /// To be called when a new connection is made, i.e. when the previous stream could
  /// previous stream could not be resumed using XEP-0198.
  Future<void> onNewConnection() async {
    _deviceListManager.clearRequestedStatus();
    _subscriptionMap.clear();
  }

  // Mark the ratchet [jid]:[device] as acknowledged.
  Future<void> ratchetAcknowledged(String jid, int device) async {
    await _ratchetQueue.synchronized(
      [jid],
      () => _ratchetAcknowledged(jid, device),
    );
  }

  /// Like [ratchetAcknowledged], but does not acquire the lock for [jid].
  Future<void> _ratchetAcknowledged(String jid, int device) async {
    final ratchetKey = RatchetMapKey(jid, device);
    final ratchet = _ratchetManager.getRatchet(ratchetKey);
    if (ratchet == null) {
      _log.warning(
        'Cannot mark $jid:$device as acknowledged as the ratchet does not exist',
      );
    } else {
      // Commit
      ratchet.acknowledged = true;
      await _ratchetManager.commitRatchetChanges([ratchetKey]);
    }
  }

  /// If ratchets with [jid] exists, returns a list of fingerprints for each
  /// ratchet.
  ///
  /// If not ratchets exists, returns null.
  Future<List<DeviceFingerprint>?> getFingerprintsForJid(String jid) async {
    return _ratchetQueue.synchronized(
      [jid],
      () => _getFingerprintsForJidImpl(jid),
    );
  }

  /// Same as [getFingerprintsForJid], but without acquiring the lock for [jid].
  Future<List<DeviceFingerprint>?> _getFingerprintsForJidImpl(
    String jid,
  ) async {
    // Check if we know of the JID.
    final devices = _deviceListManager.getDeviceList(jid);
    if (devices == null) {
      return null;
    }

    final fingerprints = List<DeviceFingerprint>.empty(growable: true);
    for (final device in devices) {
      final ratchet = _ratchetManager.getRatchet(RatchetMapKey(jid, device));
      if (ratchet == null) {
        _log.warning('getFingerprintsForJid: Ratchet $jid:$device not found.');
        continue;
      }

      fingerprints.add(
        DeviceFingerprint(
          device,
          await ratchet.fingerprint,
        ),
      );
    }

    return fingerprints;
  }

  /// Returns the device used for encryption and decryption.
  Future<OmemoDevice> getDevice() => _deviceLock.synchronized(() => _device);

  /// Returns the id of the device used for encryption and decryption.
  Future<int> getDeviceId() async => (await getDevice()).id;

  @visibleForTesting
  OmemoDoubleRatchet? getRatchet(RatchetMapKey key) =>
      _ratchetManager.getRatchet(key);

  /// Replaces the OPK with id [opkId] and commits the new device to storage. This
  /// function should not be called. It's only useful for rotating OPKs after message
  /// catch-up, because in that case the OPKs are not rotated automatically.
  Future<void> replaceOnetimePrekey(int opkId) async {
    await _deviceLock.synchronized(() async {
      // Replace OPK
      _device = await _device.replaceOnetimePrekey(opkId);

      // Commit the device
      await commitDevice(_device);

      // Publish
      unawaited(
        publishDeviceBundle(_device),
      );
    });
  }

  /// Replaces the SPK of our device and commits it to storage.
  Future<void> replaceSignedPrekey() async {
    await _deviceLock.synchronized(() async {
      // Replace SPK
      _device = await _device.replaceSignedPrekey();

      // Commit the device
      await commitDevice(_device);
    });
  }

  /// Generates a completely new device to use.
  Future<OmemoDevice> regenerateDevice() async {
    // Generate the new device
    final oldDevice = await getDevice();
    final newDevice = await OmemoDevice.generateNewDevice(
      oldDevice.jid,
      opkAmount: oldDevice.opks.length,
    );

    await _deviceLock.synchronized(() async {
      // Replace the old device
      _device = newDevice;

      // Commit
      await commitDevice(newDevice);

      // Publish
      unawaited(
        publishDeviceBundle(newDevice),
      );
    });

    return newDevice;
  }

  /// Acquire a lock for interacting with the trust manager for modifying the trust
  /// state of [jid]. [callback] is called from within the critical section with the
  /// trust manager as its parameter.
  Future<void> withTrustManager(
    String jid,
    Future<void> Function(TrustManager) callback,
  ) async {
    await _ratchetQueue.synchronized(
      [jid],
      () => callback(_trustManager),
    );
  }
}

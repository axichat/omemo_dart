import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:omemo_dart/src/helpers.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/trust/base.dart';

@immutable
class BTBVTrustData {
  const BTBVTrustData(
    this.jid,
    this.device,
    this.state,
    this.enabled,
    this.trusted,
  );

  /// The JID in question.
  final String jid;

  /// The device (ratchet) in question.
  final int device;

  /// The trust state of the ratchet.
  final BTBVTrustState state;

  /// Flag indicating whether the ratchet is enabled (true) or not (false).
  final bool enabled;

  /// Flag indicating whether the ratchet is trusted. For loading and commiting a ratchet, this field
  /// contains an arbitrary value.
  /// When using [BlindTrustBeforeVerificationTrustManager.getDevicesTrust], this flag will be true if
  /// the ratchet is trusted and false if not.
  final bool trusted;
}

/// A callback for when a trust decision is to be commited to persistent storage.
typedef BTBVTrustCommitCallback = Future<void> Function(BTBVTrustData data);

/// A stub-implementation of [BTBVTrustCommitCallback].
Future<void> btbvCommitStub(BTBVTrustData _) async {}

/// A callback for when all trust decisions for a JID should be removed from persistent storage.
typedef BTBVRemoveTrustForJidCallback = Future<void> Function(String jid);

/// A stub-implementation of [BTBVRemoveTrustForJidCallback].
Future<void> btbvRemoveTrustStub(String _) async {}

/// A callback for when trust data should be loaded.
typedef BTBVLoadDataCallback = Future<List<BTBVTrustData>> Function(String jid);

/// A stub-implementation for [BTBVLoadDataCallback].
Future<List<BTBVTrustData>> btbvLoadDataStub(String _) async => [];

/// Every device is in either of those two trust states:
/// - notTrusted: The device is absolutely not trusted
/// - blindTrust: The fingerprint is not verified using OOB means
/// - verified: The fingerprint has been verified using OOB means
enum BTBVTrustState {
  notTrusted(1),
  blindTrust(2),
  verified(3);

  const BTBVTrustState(this.value);

  factory BTBVTrustState.fromInt(int value) {
    switch (value) {
      case 1:
        return BTBVTrustState.notTrusted;
      case 2:
        return BTBVTrustState.blindTrust;
      case 3:
        return BTBVTrustState.verified;
      default:
        // Log warning about unknown trust state value for debugging
        Logger('BTBVTrustState').warning(
          'Unknown trust state value: $value, defaulting to notTrusted',
        );
        return BTBVTrustState.notTrusted;
    }
  }

  /// The value backing the trust state.
  final int value;
}

/// A TrustManager that implements the idea of Blind Trust Before Verification.
/// See https://gultsch.de/trust.html for more details.
class BlindTrustBeforeVerificationTrustManager extends TrustManager {
  BlindTrustBeforeVerificationTrustManager({
    this.loadData = btbvLoadDataStub,
    this.commit = btbvCommitStub,
    this.removeTrust = btbvRemoveTrustStub,
  });

  /// The cache for mapping a RatchetMapKey to its trust state
  @visibleForTesting
  @protected
  final Map<RatchetMapKey, BTBVTrustState> trustCache = {};

  /// The cache for mapping a RatchetMapKey to whether it is enabled or not
  @visibleForTesting
  @protected
  final Map<RatchetMapKey, bool> enablementCache = {};

  /// Mapping of Jids to their device identifiers
  @visibleForTesting
  @protected
  final Map<String, List<int>> devices = {};

  /// Callback for loading trust data.
  final BTBVLoadDataCallback loadData;

  /// Callback for commiting trust data to persistent storage.
  final BTBVTrustCommitCallback commit;

  /// Callback for removing trust data for a JID.
  final BTBVRemoveTrustForJidCallback removeTrust;

  /// Returns true if [jid] has at least one device that is verified.
  bool _hasAtLeastOneVerifiedDevice(String jid) {
    if (!devices.containsKey(jid)) return false;

    return devices[jid]!.any((deviceId) => _isDeviceVerified(jid, deviceId));
  }

  /// Returns true if the device is verified.
  bool _isDeviceVerified(String jid, int deviceId) {
    final key = RatchetMapKey(jid, deviceId);
    return trustCache[key] == BTBVTrustState.verified;
  }

  @override
  Future<bool> isTrusted(String jid, int deviceId) async {
    final trustState = _getTrustState(jid, deviceId);

    if (trustState == BTBVTrustState.notTrusted) return false;
    if (trustState == BTBVTrustState.verified) return true;

    return _shouldUseBlindTrust(jid);
  }

  /// Gets the trust state for a device.
  BTBVTrustState _getTrustState(String jid, int deviceId) {
    return trustCache[RatchetMapKey(jid, deviceId)] ??
        BTBVTrustState.notTrusted;
  }

  /// Determines if blind trust should be used for a JID.
  bool _shouldUseBlindTrust(String jid) {
    return !_hasAtLeastOneVerifiedDevice(jid);
  }

  @override
  Future<void> onNewSession(String jid, int deviceId) async {
    final key = RatchetMapKey(jid, deviceId);
    final hasVerifiedDevice = _hasAtLeastOneVerifiedDevice(jid);

    _setNewSessionTrustState(key, hasVerifiedDevice);
    _addDeviceToList(jid, deviceId);

    await _commitTrustData(jid, deviceId, key);
  }

  /// Sets trust state for a new session based on existing verification status.
  void _setNewSessionTrustState(RatchetMapKey key, bool hasVerifiedDevice) {
    if (hasVerifiedDevice) {
      trustCache[key] = BTBVTrustState.notTrusted;
      enablementCache[key] = false;
    } else {
      trustCache[key] = BTBVTrustState.blindTrust;
      enablementCache[key] = true;
    }
  }

  /// Adds a device to the device list if not already present.
  void _addDeviceToList(String jid, int deviceId) {
    devices.appendOrCreate(jid, deviceId, checkExistence: true);
  }

  /// Commits trust data to persistent storage.
  Future<void> _commitTrustData(
    String jid,
    int deviceId,
    RatchetMapKey key,
  ) async {
    await commit(
      BTBVTrustData(
        jid,
        deviceId,
        trustCache[key]!,
        enablementCache[key]!,
        false,
      ),
    );
  }

  /// Returns a mapping from the device identifiers of [jid] to their trust state.
  Future<Map<int, BTBVTrustData>> getDevicesTrust(String jid) async {
    final map = <int, BTBVTrustData>{};

    if (!devices.containsKey(jid)) return map;

    for (final deviceId in devices[jid]!) {
      final trustData = await _createTrustDataForDevice(jid, deviceId);
      if (trustData != null) {
        map[deviceId] = trustData;
      }
    }

    return map;
  }

  /// Creates trust data for a device if cache data exists.
  Future<BTBVTrustData?> _createTrustDataForDevice(
    String jid,
    int deviceId,
  ) async {
    final key = RatchetMapKey(jid, deviceId);

    if (!_hasValidCacheData(key)) return null;

    return BTBVTrustData(
      jid,
      deviceId,
      trustCache[key]!,
      enablementCache[key]!,
      await isTrusted(jid, deviceId),
    );
  }

  /// Checks if valid cache data exists for a device key.
  bool _hasValidCacheData(RatchetMapKey key) {
    return trustCache.containsKey(key) && enablementCache.containsKey(key);
  }

  /// Sets the trust of [jid]'s device with identifier [deviceId] to [state].
  Future<void> setDeviceTrust(
    String jid,
    int deviceId,
    BTBVTrustState state,
  ) async {
    final key = RatchetMapKey(jid, deviceId);
    trustCache[key] = state;

    // Commit the state
    await commit(
      BTBVTrustData(
        jid,
        deviceId,
        state,
        enablementCache[key]!,
        false,
      ),
    );
  }

  @override
  Future<bool> isEnabled(String jid, int deviceId) async {
    final value = enablementCache[RatchetMapKey(jid, deviceId)];
    return value ?? false;
  }

  @override
  Future<void> setEnabled(String jid, int deviceId, bool enabled) async {
    final key = RatchetMapKey(jid, deviceId);
    enablementCache[key] = enabled;

    await _commitEnablementChange(jid, deviceId, key, enabled);
  }

  /// Commits enablement changes to persistent storage.
  Future<void> _commitEnablementChange(
    String jid,
    int deviceId,
    RatchetMapKey key,
    bool enabled,
  ) async {
    await commit(
      BTBVTrustData(
        jid,
        deviceId,
        trustCache[key]!,
        enabled,
        false,
      ),
    );
  }

  @override
  Future<void> removeTrustDecisionsForJid(String jid) async {
    if (!devices.containsKey(jid)) return;

    _clearCachesForJid(jid);
    devices.remove(jid);

    await removeTrust(jid);
  }

  /// Clears trust and enablement caches for all devices of a JID.
  void _clearCachesForJid(String jid) {
    for (final device in devices[jid]!) {
      final key = RatchetMapKey(jid, device);
      trustCache.remove(key);
      enablementCache.remove(key);
    }
  }

  @override
  Future<void> loadTrustData(String jid) async {
    final trustDataList = await loadData(jid);

    for (final trustData in trustDataList) {
      _loadSingleTrustData(jid, trustData);
    }
  }

  /// Loads a single trust data entry into caches.
  void _loadSingleTrustData(String jid, BTBVTrustData trustData) {
    final key = RatchetMapKey(jid, trustData.device);
    trustCache[key] = trustData.state;
    enablementCache[key] = trustData.enabled;
    devices.appendOrCreate(jid, trustData.device, checkExistence: true);
  }

  @visibleForTesting
  BTBVTrustState getDeviceTrust(String jid, int deviceId) =>
      trustCache[RatchetMapKey(jid, deviceId)]!;
}

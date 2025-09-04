import 'package:meta/meta.dart';
import 'package:omemo_dart/src/crypto/x3dh/x3dh.dart';
import 'package:omemo_dart/src/models/errors.dart';
import 'package:omemo_dart/src/models/keys.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_data.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart';
import 'package:omemo_dart/src/trust/base.dart';

/// Callback to commit ratchets to persistent storage.
typedef SessionCommitCallback = Future<void> Function(
  List<OmemoRatchetData> ratchets,
);

/// Callback to load ratchets from persistent storage.
typedef SessionLoadCallback = Future<Map<RatchetMapKey, OmemoDoubleRatchet>?>
    Function(String jid);

/// Callback to remove ratchets from persistent storage.
typedef SessionRemoveCallback = Future<void> Function(String jid);

/// Callback to get our device's identity key for X3DH
typedef DeviceIdentityCallback = Future<OmemoKeyPair> Function();

/// Callback to get our complete device for session creation
typedef DeviceCallback = Future<OmemoDevice> Function();

/// Stub implementations for testing
Future<void> sessionCommitStub(List<OmemoRatchetData> _) async {}
Future<Map<RatchetMapKey, OmemoDoubleRatchet>?> sessionLoadStub(
  String _,
) async =>
    null;
Future<void> sessionRemoveStub(String _) async {}
Future<OmemoKeyPair> deviceIdentityStub() async =>
    throw UnimplementedError('Test stub');
Future<OmemoDevice> deviceStub() async => throw UnimplementedError('Test stub');

/// Bounded cache for ratchet sessions with LRU eviction
@visibleForTesting
class SessionCache {
  SessionCache({this.maxSize = 1000});

  final int maxSize;
  final Map<RatchetMapKey, OmemoDoubleRatchet> _cache = {};

  OmemoDoubleRatchet? get(RatchetMapKey key) {
    final value = _cache[key];
    if (value != null) {
      // Move to end of insertion order for LRU
      _cache.remove(key);
      _cache[key] = value;
    }
    return value;
  }

  void put(RatchetMapKey key, OmemoDoubleRatchet ratchet) {
    _cache[key] = ratchet;
    _enforceLimit();
  }

  void putAll(Map<RatchetMapKey, OmemoDoubleRatchet> ratchets) {
    _cache.addAll(ratchets);
    _enforceLimit();
  }

  bool containsKey(RatchetMapKey key) => _cache.containsKey(key);
  void remove(RatchetMapKey key) => _cache.remove(key);

  void _enforceLimit() {
    while (_cache.length > maxSize) {
      _cache.remove(_cache.keys.first);
    }
  }

  void clear() => _cache.clear();
  Map<RatchetMapKey, OmemoDoubleRatchet> get internalMap => _cache;
}

/// Manages OMEMO double ratchet sessions with bounded growth and persistence
class SessionManager {
  SessionManager({
    required this.trustManager,
    required this.getDevice,
    this.commitSessions = sessionCommitStub,
    this.loadSessions = sessionLoadStub,
    this.removeSessions = sessionRemoveStub,
    int maxSessions = 1000,
  }) : _sessionCache = SessionCache(maxSize: maxSessions);

  final SessionCache _sessionCache;
  final TrustManager trustManager;
  final DeviceCallback getDevice;

  final SessionCommitCallback commitSessions;
  final SessionLoadCallback loadSessions;
  final SessionRemoveCallback removeSessions;

  /// Get session for a specific device
  OmemoDoubleRatchet? getSession(String jid, int deviceId) {
    return _sessionCache.get(RatchetMapKey(jid, deviceId));
  }

  /// Check if session exists for device
  bool hasSession(String jid, int deviceId) {
    return _sessionCache.containsKey(RatchetMapKey(jid, deviceId));
  }

  /// Create new session from X3DH bundle
  Future<bool> createSession(String jid, OmemoBundle bundle) async {
    if (hasSession(jid, bundle.id)) return true;

    final device = await getDevice();
    final kexResultRaw = await x3dhFromBundle(bundle, device.ik);
    if (kexResultRaw.isType<InvalidKeyExchangeSignatureError>()) {
      return false;
    }

    final kexResult = kexResultRaw.get<X3DHAliceResult>();
    final session = await OmemoDoubleRatchet.initiateNewSession(
      bundle.spk,
      bundle.spkId,
      bundle.ik,
      device.ik.pk,
      kexResult.ek.pk,
      kexResult.sk,
      kexResult.ad,
      kexResult.opkId,
    );

    return _storeSession(jid, bundle.id, session);
  }

  /// Store session and notify trust manager
  Future<bool> _storeSession(
    String jid,
    int deviceId,
    OmemoDoubleRatchet session,
  ) async {
    final key = RatchetMapKey(jid, deviceId);
    _sessionCache.put(key, session);

    await commitSessions([OmemoRatchetData(jid, deviceId, session)]);
    await trustManager.onNewSession(jid, deviceId);

    return true;
  }

  /// Load sessions for a JID from persistence
  Future<void> loadSessionsForJid(String jid) async {
    final sessions = await loadSessions(jid);
    if (sessions != null) {
      _sessionCache.putAll(sessions);
    }
  }

  /// Remove all sessions for a JID
  Future<void> removeSessionsForJid(String jid) async {
    final keysToRemove =
        _sessionCache.internalMap.keys.where((key) => key.jid == jid).toList();

    for (final key in keysToRemove) {
      _sessionCache.remove(key);
    }

    await removeSessions(jid);
  }

  /// Acknowledge message reception
  Future<void> acknowledgeMessage(String jid, int deviceId) async {
    final session = getSession(jid, deviceId);
    if (session != null) {
      session.acknowledged = true;
      await _commitSession(jid, deviceId, session);
    }
  }

  /// Commit single session to persistence
  Future<void> _commitSession(
    String jid,
    int deviceId,
    OmemoDoubleRatchet session,
  ) async {
    await commitSessions([OmemoRatchetData(jid, deviceId, session)]);
  }

  /// Clear all sessions (for testing)
  @visibleForTesting
  void clearAll() => _sessionCache.clear();
}

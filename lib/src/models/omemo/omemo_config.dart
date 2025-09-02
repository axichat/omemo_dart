import 'package:meta/meta.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/encryption_result.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_data.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:omemo_dart/src/trust/base.dart';

/// Network operation callbacks for OMEMO protocol
@immutable
class OmemoNetworkConfig {
  const OmemoNetworkConfig({
    required this.sendEmptyMessage,
    required this.fetchDeviceList,
    required this.fetchDeviceBundle,
    required this.subscribeToDeviceListNode,
    required this.publishDeviceBundle,
  });

  /// Send an empty OMEMO message to a recipient
  final Future<void> Function(EncryptionResult result, String recipientJid)
      sendEmptyMessage;

  /// Fetch device list for a JID
  final Future<List<int>?> Function(String jid) fetchDeviceList;

  /// Fetch device bundle for a specific device
  final Future<OmemoBundle?> Function(String jid, int deviceId)
      fetchDeviceBundle;

  /// Subscribe to device list updates for a JID
  final Future<void> Function(String jid) subscribeToDeviceListNode;

  /// Publish our device bundle
  final Future<void> Function(OmemoDevice device) publishDeviceBundle;
}

/// Persistence operation callbacks for OMEMO state
@immutable
class OmemoPersistenceConfig {
  const OmemoPersistenceConfig({
    this.commitRatchets = _commitRatchetsStub,
    this.commitDeviceList = _commitDeviceListStub,
    this.commitDevice = _commitDeviceStub,
    this.removeRatchets = _removeRatchetsStub,
    this.loadRatchets = _loadRatchetsStub,
  });

  /// Commit ratchet sessions to persistent storage
  final Future<void> Function(List<OmemoRatchetData> ratchets) commitRatchets;

  /// Commit device list to persistent storage
  final Future<void> Function(String jid, List<int> devices) commitDeviceList;

  /// Commit device to persistent storage
  final Future<void> Function(OmemoDevice device) commitDevice;

  /// Remove ratchets from persistent storage
  final Future<void> Function(String jid) removeRatchets;

  /// Load ratchets from persistent storage
  final Future<OmemoDataPackage?> Function(String jid) loadRatchets;

  // Stub implementations for optional callbacks
  static Future<void> _commitRatchetsStub(List<OmemoRatchetData> _) async {}
  static Future<void> _commitDeviceListStub(String _, List<int> __) async {}
  static Future<void> _commitDeviceStub(OmemoDevice _) async {}
  static Future<void> _removeRatchetsStub(String _) async {}
  static Future<OmemoDataPackage?> _loadRatchetsStub(String _) async => null;
}

/// Session management configuration with bounded limits
@immutable
class OmemoSessionConfig {
  const OmemoSessionConfig({
    this.maxSessions = 1000,
    this.maxSkippedKeys = 1000,
    this.maxJidsInDeviceCache = 10000,
    this.deviceListTtl = const Duration(hours: 24),
  });

  /// Maximum number of sessions to keep in memory
  final int maxSessions;

  /// Maximum number of skipped message keys per session
  final int maxSkippedKeys;

  /// Maximum JIDs to track in device cache (DoS protection)
  final int maxJidsInDeviceCache;

  /// Time-to-live for cached device lists
  final Duration deviceListTtl;
}

/// Main OMEMO configuration combining all aspects
@immutable
class OmemoManagerConfig {
  const OmemoManagerConfig({
    required this.device,
    required this.trustManager,
    required this.networkConfig,
    this.persistenceConfig = const OmemoPersistenceConfig(),
    this.sessionConfig = const OmemoSessionConfig(),
  });

  /// Create a simple config for testing or basic usage
  OmemoManagerConfig.simple({
    required OmemoDevice device,
    required TrustManager trustManager,
    required Future<void> Function(EncryptionResult, String) sendEmptyMessage,
    required Future<List<int>?> Function(String) fetchDeviceList,
    required Future<OmemoBundle?> Function(String, int) fetchDeviceBundle,
  }) : this(
          device: device,
          trustManager: trustManager,
          networkConfig: OmemoNetworkConfig(
            sendEmptyMessage: sendEmptyMessage,
            fetchDeviceList: fetchDeviceList,
            fetchDeviceBundle: fetchDeviceBundle,
            subscribeToDeviceListNode: (_) async {},
            publishDeviceBundle: (_) async {},
          ),
        );

  /// Our OMEMO device (identity and keys)
  final OmemoDevice device;

  /// Trust management implementation
  final TrustManager trustManager;

  /// Network operation configuration
  final OmemoNetworkConfig networkConfig;

  /// Persistence operation configuration
  final OmemoPersistenceConfig persistenceConfig;

  /// Session management configuration
  final OmemoSessionConfig sessionConfig;

  /// Create config with custom session limits
  OmemoManagerConfig withSessionLimits({
    int? maxSessions,
    int? maxSkippedKeys,
    int? maxJidsInDeviceCache,
    Duration? deviceListTtl,
  }) {
    return OmemoManagerConfig(
      device: device,
      trustManager: trustManager,
      networkConfig: networkConfig,
      persistenceConfig: persistenceConfig,
      sessionConfig: OmemoSessionConfig(
        maxSessions: maxSessions ?? sessionConfig.maxSessions,
        maxSkippedKeys: maxSkippedKeys ?? sessionConfig.maxSkippedKeys,
        maxJidsInDeviceCache:
            maxJidsInDeviceCache ?? sessionConfig.maxJidsInDeviceCache,
        deviceListTtl: deviceListTtl ?? sessionConfig.deviceListTtl,
      ),
    );
  }

  /// Create config with persistence callbacks
  OmemoManagerConfig withPersistence({
    Future<void> Function(List<OmemoRatchetData>)? commitRatchets,
    Future<void> Function(String, List<int>)? commitDeviceList,
    Future<void> Function(OmemoDevice)? commitDevice,
    Future<void> Function(String)? removeRatchets,
    Future<OmemoDataPackage?> Function(String)? loadRatchets,
  }) {
    return OmemoManagerConfig(
      device: device,
      trustManager: trustManager,
      networkConfig: networkConfig,
      sessionConfig: sessionConfig,
      persistenceConfig: OmemoPersistenceConfig(
        commitRatchets: commitRatchets ?? persistenceConfig.commitRatchets,
        commitDeviceList:
            commitDeviceList ?? persistenceConfig.commitDeviceList,
        commitDevice: commitDevice ?? persistenceConfig.commitDevice,
        removeRatchets: removeRatchets ?? persistenceConfig.removeRatchets,
        loadRatchets: loadRatchets ?? persistenceConfig.loadRatchets,
      ),
    );
  }
}

/// Data package returned by loadRatchets callback
@immutable
class OmemoDataPackage {
  const OmemoDataPackage(this.devices, this.ratchets);

  /// Device list for the JID
  final List<int> devices;

  /// Ratchet sessions for the JID
  final Map<String, dynamic> ratchets; // Simplified for now
}

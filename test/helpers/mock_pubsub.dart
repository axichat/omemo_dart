import 'dart:async';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/encryption_result.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';

/// XEP-0384 Mock PubSub Implementation
///
/// This file provides mock PubSub functionality for testing:
/// - Device list publication and subscription
/// - Bundle storage and retrieval
/// - Node access model simulation
/// - Subscription management
/// - Event notification system
///
/// Supports comprehensive XEP-0384 testing without real XMPP server.

/// Mock PubSub service for OMEMO testing
class MockPubSubService {
  /// Device lists stored by JID
  final Map<String, List<int>> _deviceLists = {};

  /// Bundles stored by JID:deviceId
  final Map<String, OmemoBundle> _bundles = {};

  /// Node subscriptions by JID
  final Map<String, Set<String>> _subscriptions = {};

  /// Published bundles for tracking
  final List<String> _publishedBundles = [];

  /// Empty messages sent
  final List<String> _emptyMessages = [];

  /// Node configurations
  final Map<String, NodeConfig> _nodeConfigs = {};

  /// Event listeners
  final Map<String, List<void Function(PubSubEvent)>> _eventListeners = {};

  /// Fetches device list for a JID
  Future<List<int>?> fetchDeviceList(String jid) async {
    // Simulate network delay
    await Future<void>.delayed(const Duration(milliseconds: 10));

    return _deviceLists[jid];
  }

  /// Publishes device list for a JID
  Future<void> publishDeviceList(String jid, List<int> deviceIds) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));

    _deviceLists[jid] = List.from(deviceIds);

    // Notify subscribers
    await _notifySubscribers(
      '$jid:devicelist',
      PubSubEvent(
        type: EventType.deviceListUpdated,
        jid: jid,
        data: deviceIds,
      ),
    );
  }

  /// Fetches bundle for a specific JID and device ID
  Future<OmemoBundle?> fetchBundle(String jid, int deviceId) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));

    return _bundles['$jid:$deviceId'];
  }

  /// Publishes bundle for a device
  Future<void> publishBundle(OmemoDevice device) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final bundle = await _createBundleFromDevice(device);
    _bundles['${device.jid}:${device.id}'] = bundle;
    _publishedBundles.add(device.jid);

    // Create node with proper configuration
    await _configureNode(
      '${device.jid}:${device.id}:bundle',
      const NodeConfig(
        accessModel: 'open',
        publishModel: 'publishers',
        maxItems: 1,
        persistItems: true,
      ),
    );

    // Notify subscribers
    await _notifySubscribers(
      '${device.jid}:bundle',
      PubSubEvent(
        type: EventType.bundleUpdated,
        jid: device.jid,
        deviceId: device.id,
        data: bundle,
      ),
    );
  }

  /// Subscribes to device list updates for a JID
  Future<void> subscribeToDeviceList(String jid) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));

    _subscriptions.putIfAbsent('$jid:devicelist', () => <String>{}).add(
          'subscriber',
        ); // In real implementation, would track actual subscriber JIDs

    // Configure device list node
    await _configureNode(
      '$jid:devicelist',
      const NodeConfig(
        accessModel: 'presence',
        publishModel: 'publishers',
        maxItems: 1,
        persistItems: true,
        notifyConfig: true,
        notifyDelete: true,
        notifyRetract: true,
      ),
    );
  }

  /// Sends empty OMEMO message
  Future<void> sendEmptyMessage(EncryptionResult result, String jid) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));

    _emptyMessages.add('$jid:${result.ciphertext ?? "empty"}');
  }

  /// Configures PubSub node with specific settings
  Future<void> _configureNode(String nodeId, NodeConfig config) async {
    _nodeConfigs[nodeId] = config;
  }

  /// Gets node configuration
  NodeConfig? getNodeConfig(String nodeId) {
    return _nodeConfigs[nodeId];
  }

  /// Adds event listener for PubSub events
  void addEventListener(String eventType, void Function(PubSubEvent) listener) {
    _eventListeners.putIfAbsent(eventType, () => []).add(listener);
  }

  /// Removes event listener
  void removeEventListener(
    String eventType,
    void Function(PubSubEvent) listener,
  ) {
    _eventListeners[eventType]?.remove(listener);
  }

  /// Notifies subscribers of events
  Future<void> _notifySubscribers(String nodeId, PubSubEvent event) async {
    final listeners = _eventListeners[event.type.toString()] ?? [];
    for (final listener in listeners) {
      try {
        listener(event);
      } catch (e) {
        // Log error in real implementation
      }
    }
  }

  /// Creates bundle from device (helper method)
  Future<OmemoBundle> _createBundleFromDevice(OmemoDevice device) async {
    final ikBytes = await device.ik.pk.getBytes();
    final spkBytes = await device.spk.pk.getBytes();

    final opksEncoded = <int, String>{};
    for (final entry in device.opks.entries) {
      final opkBytes = await entry.value.pk.getBytes();
      opksEncoded[entry.key] = String.fromCharCodes(opkBytes);
    }

    return OmemoBundle(
      device.jid,
      device.id,
      String.fromCharCodes(spkBytes),
      device.spkId,
      String.fromCharCodes(device.spkSignature),
      String.fromCharCodes(ikBytes),
      opksEncoded,
      null,
    );
  }

  /// Clears all stored data (for test cleanup)
  void clear() {
    _deviceLists.clear();
    _bundles.clear();
    _subscriptions.clear();
    _publishedBundles.clear();
    _emptyMessages.clear();
    _nodeConfigs.clear();
    _eventListeners.clear();
  }

  /// Gets published bundles for verification
  List<String> get publishedBundles => List.from(_publishedBundles);

  /// Gets empty messages for verification
  List<String> get emptyMessages => List.from(_emptyMessages);

  /// Gets subscriptions for verification
  Map<String, Set<String>> get subscriptions => Map.from(_subscriptions);

  /// Gets stored device lists for verification
  Map<String, List<int>> get deviceLists => Map.from(_deviceLists);

  /// Gets stored bundles for verification
  Map<String, OmemoBundle> get bundles => Map.from(_bundles);
}

/// Mock PubSub node configuration
class NodeConfig {
  const NodeConfig({
    required this.accessModel,
    required this.publishModel,
    required this.maxItems,
    required this.persistItems,
    this.notifyConfig = false,
    this.notifyDelete = false,
    this.notifyRetract = false,
  });

  /// Access model: 'open', 'presence', 'roster', 'authorize', 'whitelist'
  final String accessModel;

  /// Publish model: 'publishers', 'subscribers', 'open'
  final String publishModel;

  /// Maximum items to store
  final int maxItems;

  /// Whether to persist items
  final bool persistItems;

  /// Whether to notify on configuration changes
  final bool notifyConfig;

  /// Whether to notify on node deletion
  final bool notifyDelete;

  /// Whether to notify on item retraction
  final bool notifyRetract;
}

/// PubSub event types
enum EventType {
  deviceListUpdated,
  bundleUpdated,
  nodeConfigured,
  subscriptionChanged,
  messagePublished,
}

/// PubSub event data
class PubSubEvent {
  const PubSubEvent({
    required this.type,
    required this.jid,
    this.deviceId,
    this.data,
    this.nodeId,
  });

  final EventType type;
  final String jid;
  final int? deviceId;
  final dynamic data;
  final String? nodeId;
}

/// Factory for creating mock managers with PubSub integration
class MockManagerFactory {
  static final MockPubSubService _pubsub = MockPubSubService();

  /// Creates manager with mock PubSub integration
  static Future<MockedManager> createManager(OmemoDevice device) async {
    // Would create OmemoManager with mock functions here
    // This is a simplified version for the helper structure

    return MockedManager(
      device: device,
      pubsub: _pubsub,
    );
  }

  /// Gets shared PubSub service instance
  static MockPubSubService get pubsub => _pubsub;

  /// Clears all mock data
  static void clearAll() {
    _pubsub.clear();
  }
}

/// Mocked manager with PubSub integration
class MockedManager {
  const MockedManager({
    required this.device,
    required this.pubsub,
  });

  final OmemoDevice device;
  final MockPubSubService pubsub;

  /// Simulates bundle fetching with network delay
  Future<OmemoBundle?> fetchBundle(String jid, int deviceId) async {
    return pubsub.fetchBundle(jid, deviceId);
  }

  /// Simulates device list fetching
  Future<List<int>?> fetchDeviceList(String jid) async {
    return pubsub.fetchDeviceList(jid);
  }

  /// Simulates bundle publishing
  Future<void> publishBundle() async {
    await pubsub.publishBundle(device);
  }

  /// Simulates device list subscription
  Future<void> subscribeToDeviceList(String jid) async {
    await pubsub.subscribeToDeviceList(jid);
  }
}

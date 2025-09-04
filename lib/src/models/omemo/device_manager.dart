import 'package:meta/meta.dart';

/// Device list entry with TTL support
@immutable
class DeviceListEntry {
  const DeviceListEntry({
    required this.devices,
    required this.lastUpdated,
    required this.requested,
  });

  /// The device IDs for this JID
  final List<int> devices;

  /// When this entry was last updated
  final DateTime lastUpdated;

  /// Whether we requested this device list
  final bool requested;

  /// Check if this entry has expired based on TTL
  bool hasExpired(Duration ttl) {
    return DateTime.now().difference(lastUpdated) > ttl;
  }

  /// Create a copy with updated timestamp
  DeviceListEntry withRefresh() {
    return DeviceListEntry(
      devices: devices,
      lastUpdated: DateTime.now(),
      requested: requested,
    );
  }
}

/// Device manager with JID-level bounds and TTL support
class DeviceManager {
  DeviceManager({
    this.maxJids = 10000,
    this.deviceListTtl = const Duration(hours: 24),
  });

  /// Maximum number of JIDs to track (prevents DoS attacks)
  final int maxJids;

  /// Time-to-live for device lists
  final Duration deviceListTtl;

  /// Device lists with TTL support
  final Map<String, DeviceListEntry> _deviceLists = {};

  /// Subscription state tracking
  final Map<String, bool> _subscriptionState = {};

  /// Get device list for a JID, null if not cached or expired
  List<int>? getDeviceList(String jid) {
    final entry = _deviceLists[jid];
    if (entry == null) return null;
    if (entry.hasExpired(deviceListTtl)) {
      _deviceLists.remove(jid);
      return null;
    }
    // Update access order for LRU
    _deviceLists.remove(jid);
    _deviceLists[jid] = entry.withRefresh();
    return entry.devices;
  }

  /// Set device list for a JID with current timestamp
  void setDeviceList(String jid, List<int> devices) {
    _enforceJidLimit(jid);
    _deviceLists[jid] = DeviceListEntry(
      devices: devices,
      lastUpdated: DateTime.now(),
      requested: true,
    );
  }

  /// Check if we have a valid device list for this JID
  bool hasDeviceList(String jid) {
    final entry = _deviceLists[jid];
    if (entry == null) return false;
    if (entry.hasExpired(deviceListTtl)) {
      _deviceLists.remove(jid);
      return false;
    }
    return true;
  }

  /// Check if we requested the device list for this JID
  bool wasDeviceListRequested(String jid) {
    final entry = _deviceLists[jid];
    if (entry == null) return false;
    if (entry.hasExpired(deviceListTtl)) {
      _deviceLists.remove(jid);
      return false;
    }
    return entry.requested;
  }

  /// Mark that we requested the device list for this JID
  void markDeviceListRequested(String jid) {
    _enforceJidLimit(jid);
    final existing = _deviceLists[jid];
    if (existing != null && !existing.hasExpired(deviceListTtl)) {
      // Update existing entry to mark as requested
      _deviceLists[jid] = DeviceListEntry(
        devices: existing.devices,
        lastUpdated: existing.lastUpdated,
        requested: true,
      );
    } else {
      // Create new entry with empty device list
      _deviceLists[jid] = DeviceListEntry(
        devices: const [],
        lastUpdated: DateTime.now(),
        requested: true,
      );
    }
  }

  /// Check subscription state for a JID
  bool isSubscribed(String jid) => _subscriptionState[jid] ?? false;

  /// Mark a JID as subscribed
  void markSubscribed(String jid) {
    _enforceSubscriptionLimit(jid);
    _subscriptionState[jid] = true;
  }

  /// Remove all data for a specific JID
  void removeJid(String jid) {
    _deviceLists.remove(jid);
    _subscriptionState.remove(jid);
  }

  /// Clear all cached data
  void clear() {
    _deviceLists.clear();
    _subscriptionState.clear();
  }

  /// Clean up expired entries
  void cleanupExpired() {
    final expiredJids = <String>[];

    for (final entry in _deviceLists.entries) {
      if (entry.value.hasExpired(deviceListTtl)) {
        expiredJids.add(entry.key);
      }
    }

    for (final jid in expiredJids) {
      _deviceLists.remove(jid);
    }
  }

  /// Enforce JID limit for device lists using LRU eviction
  void _enforceJidLimit(String jid) {
    if (_deviceLists.containsKey(jid)) return; // Already exists

    while (_deviceLists.length >= maxJids) {
      // Remove oldest entry (LRU approximation)
      final oldestJid = _findOldestDeviceEntry();
      if (oldestJid != null) {
        _deviceLists.remove(oldestJid);
      } else {
        break;
      }
    }
  }

  /// Enforce subscription limit using LRU eviction
  void _enforceSubscriptionLimit(String jid) {
    if (_subscriptionState.containsKey(jid)) return; // Already exists

    while (_subscriptionState.length >= maxJids) {
      // Remove first entry (simple approximation)
      final firstJid = _subscriptionState.keys.first;
      _subscriptionState.remove(firstJid);
    }
  }

  /// Find the oldest device entry for LRU eviction
  String? _findOldestDeviceEntry() {
    if (_deviceLists.isEmpty) return null;

    var oldestTime = DateTime.now();
    String? oldestJid;

    for (final entry in _deviceLists.entries) {
      if (entry.value.lastUpdated.isBefore(oldestTime)) {
        oldestTime = entry.value.lastUpdated;
        oldestJid = entry.key;
      }
    }

    return oldestJid;
  }

  /// Get statistics for monitoring
  @visibleForTesting
  Map<String, int> getStats() {
    return {
      'cachedJids': _deviceLists.length,
      'subscribedJids': _subscriptionState.length,
      'maxJids': maxJids,
    };
  }

  /// Get expired entries count for testing
  @visibleForTesting
  int getExpiredCount() {
    return _deviceLists.values
        .where((entry) => entry.hasExpired(deviceListTtl))
        .length;
  }
}

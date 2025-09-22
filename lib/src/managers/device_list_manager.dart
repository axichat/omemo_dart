/// Manages device lists for JIDs and tracks request status
class DeviceListManager {
  DeviceListManager({
    required this.commitDeviceList,
  });

  /// Callback to commit device lists to persistent storage
  final Future<void> Function(String jid, List<int> devices) commitDeviceList;

  /// Map bare JID to its known devices
  final Map<String, List<int>> _deviceList = {};

  /// Map bare JIDs to whether we already requested the device list once
  final Map<String, bool> _deviceListRequested = {};

  /// Gets the device list for a JID
  List<int>? getDeviceList(String jid) => _deviceList[jid];

  /// Sets the device list for a JID
  void setDeviceList(String jid, List<int> devices) {
    _deviceList[jid] = List<int>.from(devices);
  }

  /// Adds a device to the device list for a JID
  void addDevice(String jid, int deviceId) {
    final devices = _deviceList.putIfAbsent(jid, () => <int>[]);
    if (!devices.contains(deviceId)) {
      devices.add(deviceId);
    }
  }

  /// Checks if we have a device list for a JID
  bool hasDeviceList(String jid) => _deviceList.containsKey(jid);

  /// Checks if we've already requested the device list for a JID
  bool hasRequestedDeviceList(String jid) {
    return _deviceListRequested.containsKey(jid);
  }

  /// Marks that we've requested the device list for a JID
  void markDeviceListRequested(String jid) {
    _deviceListRequested[jid] = true;
  }

  /// Updates the device list for a JID and commits it
  Future<void> updateDeviceList(String jid, List<int> devices) async {
    final mutableDevices = List<int>.from(devices);
    _deviceList[jid] = mutableDevices;
    _deviceListRequested[jid] = true;
    await commitDeviceList(jid, mutableDevices);
  }

  /// Removes the device list for a JID
  Future<void> removeDeviceList(String jid) async {
    _deviceList.remove(jid);
    _deviceListRequested.remove(jid);
    await commitDeviceList(jid, []);
  }

  /// Clears the requested status for all JIDs (called on new connection)
  void clearRequestedStatus() {
    _deviceListRequested.clear();
  }

  /// Gets all known JIDs
  List<String> getKnownJids() => _deviceList.keys.toList();

  /// Loads device list from provided data
  void loadDeviceList(String jid, List<int> devices) {
    _deviceList[jid] = List<int>.from(devices);
  }
}

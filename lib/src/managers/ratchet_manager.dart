import 'package:omemo_dart/src/models/omemo/ratchet_data.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart';

/// Manages the storage and access of double ratchets
class RatchetManager {
  RatchetManager({
    required this.commitRatchets,
    required this.removeRatchets,
  });

  /// Callback to commit ratchets to persistent storage
  final Future<void> Function(List<OmemoRatchetData>) commitRatchets;

  /// Callback to remove ratchets from persistent storage
  final Future<void> Function(List<RatchetMapKey>) removeRatchets;

  /// Map ratchet keys to their ratchets
  final Map<RatchetMapKey, OmemoDoubleRatchet> _ratchetMap = {};

  /// Gets a ratchet by its key
  OmemoDoubleRatchet? getRatchet(RatchetMapKey key) => _ratchetMap[key];

  /// Adds or updates a ratchet
  void addRatchet(RatchetMapKey key, OmemoDoubleRatchet ratchet) {
    _ratchetMap[key] = ratchet;
  }

  /// Removes a ratchet from memory only
  void removeRatchetFromMemory(RatchetMapKey key) {
    _ratchetMap.remove(key);
  }

  /// Removes a ratchet from memory only (alias for removeRatchetFromMemory)
  void removeRatchet(RatchetMapKey key) {
    _ratchetMap.remove(key);
  }

  /// Checks if a ratchet exists
  bool hasRatchet(RatchetMapKey key) => _ratchetMap.containsKey(key);

  /// Gets all ratchet keys for a JID
  List<RatchetMapKey> getRatchetKeysForJid(String jid) {
    return _ratchetMap.keys.where((key) => key.jid == jid).toList();
  }

  /// Commits multiple ratchets to persistent storage
  Future<void> commitRatchetChanges(List<RatchetMapKey> keys) async {
    final ratchetData = keys.map((key) {
      final ratchet = _ratchetMap[key];
      if (ratchet == null) {
        throw StateError('Ratchet for key $key not found');
      }
      return OmemoRatchetData(key.jid, key.deviceId, ratchet);
    }).toList();

    await commitRatchets(ratchetData);
  }

  /// Removes ratchets from both memory and persistent storage
  Future<void> removeRatchetsPermanently(List<RatchetMapKey> keys) async {
    // Remove from memory
    for (final key in keys) {
      _ratchetMap.remove(key);
    }

    // Remove from persistent storage
    await removeRatchets(keys);
  }

  /// Loads ratchets into memory from the provided map
  void loadRatchets(Map<RatchetMapKey, OmemoDoubleRatchet> ratchets) {
    _ratchetMap.addAll(ratchets);
  }

  /// Gets all ratchets as a map
  Map<RatchetMapKey, OmemoDoubleRatchet> getAllRatchets() {
    return Map.from(_ratchetMap);
  }

  /// Clears all ratchets from memory
  void clearMemory() {
    _ratchetMap.clear();
  }
}

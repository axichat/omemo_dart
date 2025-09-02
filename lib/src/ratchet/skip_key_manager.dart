import 'package:meta/meta.dart';
import 'package:omemo_dart/src/models/keys.dart';

/// Represents a skipped key for message decryption.
@immutable
class SkippedKey {
  const SkippedKey(this.dh, this.n);

  /// The DH public key for which we skipped a message key.
  final OmemoPublicKey dh;

  /// The associated number of the message key we skipped.
  final int n;

  @override
  bool operator ==(Object other) {
    return other is SkippedKey && other.dh == dh && other.n == n;
  }

  @override
  int get hashCode => dh.hashCode ^ n.hashCode;
}

/// Manages skipped message keys for the double ratchet.
class SkipKeyManager {
  SkipKeyManager([Map<SkippedKey, List<int>>? initialSkippedKeys])
      : _skippedKeys = Map.from(initialSkippedKeys ?? {});

  final Map<SkippedKey, List<int>> _skippedKeys;

  /// Adds a skipped key with its associated message key.
  void addSkippedKey(SkippedKey key, List<int> messageKey) {
    _skippedKeys[key] = messageKey;
  }

  /// Retrieves and removes a skipped key if it exists.
  List<int>? getAndRemoveSkippedKey(SkippedKey key) {
    return _skippedKeys.remove(key);
  }

  /// Checks if a skipped key exists.
  bool hasSkippedKey(SkippedKey key) {
    return _skippedKeys.containsKey(key);
  }

  /// Returns a copy of the skipped keys map.
  Map<SkippedKey, List<int>> get skippedKeys => Map.from(_skippedKeys);

  /// Clears all skipped keys.
  void clear() {
    _skippedKeys.clear();
  }

  /// Creates a copy of this skip key manager.
  SkipKeyManager clone() {
    return SkipKeyManager(Map.from(_skippedKeys));
  }
}

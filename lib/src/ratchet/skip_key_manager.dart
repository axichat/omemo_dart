import 'dart:collection';
import 'package:meta/meta.dart';
import 'package:omemo_dart/src/common/constants.dart';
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
      : _skippedKeys = Map.from(initialSkippedKeys ?? {}),
        _insertionOrder =
            Queue<SkippedKey>.from(initialSkippedKeys?.keys ?? <SkippedKey>[]);

  final Map<SkippedKey, List<int>> _skippedKeys;
  final Queue<SkippedKey> _insertionOrder;

  /// Adds a skipped key with its associated message key.
  /// Implements FIFO deletion when MAX_SKIP limit is reached.
  void addSkippedKey(SkippedKey key, List<int> messageKey) {
    // If key already exists, remove it from insertion order first
    if (_skippedKeys.containsKey(key)) {
      _insertionOrder.remove(key);
    }

    _skippedKeys[key] = messageKey;
    _insertionOrder.add(key);

    // Enforce MAX_SKIP limit with FIFO deletion
    while (_skippedKeys.length > maxSkip) {
      final oldestKey = _insertionOrder.removeFirst();
      _skippedKeys.remove(oldestKey);
    }
  }

  /// Retrieves and removes a skipped key if it exists.
  List<int>? getAndRemoveSkippedKey(SkippedKey key) {
    final result = _skippedKeys.remove(key);
    if (result != null) {
      _insertionOrder.remove(key);
    }
    return result;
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
    _insertionOrder.clear();
  }

  /// Creates a copy of this skip key manager.
  SkipKeyManager clone() {
    final cloned = SkipKeyManager(Map.from(_skippedKeys));
    cloned._insertionOrder.addAll(_insertionOrder);
    return cloned;
  }
}

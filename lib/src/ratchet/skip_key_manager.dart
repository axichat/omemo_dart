import 'dart:collection';
import 'dart:convert';
import 'package:meta/meta.dart';
import 'package:omemo_dart/src/common/constants.dart';
import 'package:omemo_dart/src/models/keys.dart';

const _skipKeySerializationVersion = 1;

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

  Future<Map<String, dynamic>> toSerializable() async => {
        'dh': await dh.toSerializable(),
        'n': n,
      };

  static SkippedKey fromSerializable(Map<String, dynamic> json) {
    return SkippedKey(
      OmemoPublicKey.fromSerializable(
        Map<String, dynamic>.from(json['dh'] as Map),
      ),
      json['n'] as int,
    );
  }
}

/// Manages skipped message keys for the double ratchet.
class SkipKeyManager {
  SkipKeyManager([Map<SkippedKey, List<int>>? initialSkippedKeys])
      : _skippedKeys = initialSkippedKeys != null
            ? initialSkippedKeys.map(
                (key, value) => MapEntry(key, List<int>.from(value)),
              )
            : <SkippedKey, List<int>>{},
        _insertionOrder = Queue<SkippedKey>.from(
          initialSkippedKeys != null
              ? initialSkippedKeys.keys.toList()
              : const <SkippedKey>[],
        );

  SkipKeyManager._(this._skippedKeys, this._insertionOrder);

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
    final clonedMap = <SkippedKey, List<int>>{};
    for (final key in _insertionOrder) {
      final value = _skippedKeys[key];
      if (value != null) {
        clonedMap[key] = List<int>.from(value);
      }
    }

    return SkipKeyManager._(
      clonedMap,
      Queue<SkippedKey>.from(_insertionOrder),
    );
  }

  Future<Map<String, dynamic>> toSerializable() async {
    final entries = <Map<String, dynamic>>[];
    for (final key in _insertionOrder) {
      final value = _skippedKeys[key];
      if (value == null) {
        continue;
      }
      entries.add({
        'key': await key.toSerializable(),
        'value': base64Encode(value),
      });
    }

    return {
      'version': _skipKeySerializationVersion,
      'entries': entries,
    };
  }

  static Future<SkipKeyManager> fromSerializable(
    Map<String, dynamic> json,
  ) async {
    final entriesRaw = json['entries'];
    if (entriesRaw == null) {
      return SkipKeyManager();
    }

    final map = <SkippedKey, List<int>>{};
    final queue = Queue<SkippedKey>();

    if (entriesRaw is! List) {
      throw ArgumentError('SkipKeyManager serialization must contain a list');
    }

    for (final entry in entriesRaw) {
      if (entry is! Map) {
        continue;
      }
      final entryMap = Map<String, dynamic>.from(entry);
      final keyRaw = entryMap['key'];
      final valueRaw = entryMap['value'];
      if (keyRaw is! Map || valueRaw is! String) {
        continue;
      }

      final key = SkippedKey.fromSerializable(
        Map<String, dynamic>.from(keyRaw),
      );
      map[key] = List<int>.from(base64Decode(valueRaw));
      queue.add(key);
    }

    return SkipKeyManager._(map, queue);
  }
}

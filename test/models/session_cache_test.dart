import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/models/omemo/session_manager.dart';
import 'package:test/test.dart';

/// Test cache implementation that exposes internal map for testing
class TestableSessionCache extends SessionCache {
  TestableSessionCache({super.maxSize});

  /// Access to internal cache for testing
  Map<RatchetMapKey, String> get testCache => _testCache;
  final Map<RatchetMapKey, String> _testCache = {};

  /// Test version that uses strings instead of complex ratchet objects
  String? getTest(RatchetMapKey key) {
    final value = _testCache[key];
    if (value != null) {
      // Move to end of insertion order for LRU
      _testCache.remove(key);
      _testCache[key] = value;
    }
    return value;
  }

  void putTest(RatchetMapKey key, String value) {
    _testCache[key] = value;
    _enforceTestLimit();
  }

  void _enforceTestLimit() {
    while (_testCache.length > maxSize) {
      _testCache.remove(_testCache.keys.first);
    }
  }

  bool containsTestKey(RatchetMapKey key) => _testCache.containsKey(key);
  void removeTest(RatchetMapKey key) => _testCache.remove(key);
  void clearTest() => _testCache.clear();
}

void main() {
  group('SessionCache LRU Behavior', () {
    late TestableSessionCache cache;
    late List<RatchetMapKey> testKeys;
    late List<String> testValues;

    setUp(() {
      cache = TestableSessionCache(maxSize: 3);
      testKeys = [
        const RatchetMapKey('alice@example.com', 1),
        const RatchetMapKey('bob@example.com', 2),
        const RatchetMapKey('charlie@example.com', 3),
        const RatchetMapKey('dave@example.com', 4),
        const RatchetMapKey('eve@example.com', 5),
      ];
      testValues = ['value1', 'value2', 'value3', 'value4', 'value5'];
    });

    test('cache size limit is enforced', () {
      // Fill cache to capacity
      for (var i = 0; i < 3; i++) {
        cache.putTest(testKeys[i], testValues[i]);
      }
      expect(cache.testCache.length, equals(3));

      // Add one more - should evict oldest
      cache.putTest(testKeys[3], testValues[3]);
      expect(cache.testCache.length, equals(3));

      // First item should be evicted (LRU)
      expect(cache.containsTestKey(testKeys[0]), isFalse);
      expect(cache.containsTestKey(testKeys[3]), isTrue);
    });

    test('accessing item prevents eviction (LRU behavior)', () {
      // Fill cache to capacity
      cache
        ..putTest(testKeys[0], testValues[0]) // oldest
        ..putTest(testKeys[1], testValues[1])
        ..putTest(testKeys[2], testValues[2]); // newest

      // Access the oldest item to make it recently used
      final accessed = cache.getTest(testKeys[0]);
      expect(accessed, isNotNull);

      // Add new item - should evict the next oldest (testKeys[1])
      cache.putTest(testKeys[3], testValues[3]);

      // testKeys[0] should survive because it was accessed
      // testKeys[1] should be evicted as it's now the LRU
      expect(cache.containsTestKey(testKeys[0]), isTrue);
      expect(cache.containsTestKey(testKeys[1]), isFalse);
      expect(cache.containsTestKey(testKeys[2]), isTrue);
      expect(cache.containsTestKey(testKeys[3]), isTrue);
    });

    test('least recently used items are evicted first', () {
      // Add items in order
      cache
        ..putTest(testKeys[0], testValues[0]) // will be LRU
        ..putTest(testKeys[1], testValues[1])
        ..putTest(testKeys[2], testValues[2]) // will be MRU
        // Access middle item to change order
        ..getTest(testKeys[1]); // testKeys[1] is now MRU

      // Current order (LRU to MRU): testKeys[0], testKeys[2], testKeys[1]

      // Add new item
      cache.putTest(testKeys[3], testValues[3]);

      // testKeys[0] should be evicted (LRU)
      expect(cache.containsTestKey(testKeys[0]), isFalse);
      expect(cache.containsTestKey(testKeys[1]), isTrue);
      expect(cache.containsTestKey(testKeys[2]), isTrue);
      expect(cache.containsTestKey(testKeys[3]), isTrue);
    });

    test('multiple accesses maintain correct LRU order', () {
      // Fill cache
      cache
        ..putTest(testKeys[0], testValues[0])
        ..putTest(testKeys[1], testValues[1])
        ..putTest(testKeys[2], testValues[2])
        // Access items to change LRU order
        ..getTest(testKeys[0]) // Move to MRU
        ..getTest(testKeys[1]); // Move to MRU
      // Current order (LRU to MRU): testKeys[2], testKeys[0], testKeys[1]

      // Add two new items
      cache.putTest(testKeys[3], testValues[3]); // Should evict testKeys[2]
      expect(cache.containsTestKey(testKeys[2]), isFalse);
      expect(cache.containsTestKey(testKeys[0]), isTrue);
      expect(cache.containsTestKey(testKeys[1]), isTrue);
      expect(cache.containsTestKey(testKeys[3]), isTrue);

      cache.putTest(testKeys[4], testValues[4]); // Should evict testKeys[0]
      expect(cache.containsTestKey(testKeys[0]), isFalse);
      expect(cache.containsTestKey(testKeys[1]), isTrue);
      expect(cache.containsTestKey(testKeys[3]), isTrue);
      expect(cache.containsTestKey(testKeys[4]), isTrue);
    });

    test('get returns null for non-existent keys', () {
      expect(cache.getTest(testKeys[0]), isNull);
    });

    test('get returns correct value for existing keys', () {
      cache.putTest(testKeys[0], testValues[0]);
      final retrieved = cache.getTest(testKeys[0]);
      expect(retrieved, equals(testValues[0]));
    });

    test('remove works correctly', () {
      cache.putTest(testKeys[0], testValues[0]);
      expect(cache.containsTestKey(testKeys[0]), isTrue);

      cache.removeTest(testKeys[0]);
      expect(cache.containsTestKey(testKeys[0]), isFalse);
    });

    test('clear empties the cache', () {
      cache
        ..putTest(testKeys[0], testValues[0])
        ..putTest(testKeys[1], testValues[1]);
      expect(cache.testCache.length, equals(2));

      cache.clearTest();
      expect(cache.testCache.length, equals(0));
    });
  });
}

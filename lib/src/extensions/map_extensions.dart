/// Extension methods for Map operations.
extension MapListExtension<K, V> on Map<K, List<V>> {
  /// Create or append [value] to the list identified with key [key].
  ///
  /// If [checkExistence] is true, the value will only be added if it
  /// doesn't already exist in the list.
  void appendOrCreate(
    K key,
    V value, {
    bool checkExistence = false,
  }) {
    if (containsKey(key)) {
      final list = this[key]!;

      if (!checkExistence) {
        list.add(value);
        return;
      }

      if (!list.contains(value)) {
        list.add(value);
      }
    } else {
      this[key] = [value];
    }
  }
}

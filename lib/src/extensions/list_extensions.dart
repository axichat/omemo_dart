/// Extension methods for List operations.
extension ListComparisonExtension<T> on List<T> {
  /// Compares this list with [other] and returns true if they are
  /// index-by-index equal. Returns false if they are not equal.
  bool isEqualTo(List<T> other) {
    if (length != other.length) return false;

    for (var i = 0; i < length; i++) {
      if (this[i] != other[i]) return false;
    }

    return true;
  }
}

/// Describes the differences between two lists in terms of items.
class ListDiff<T> {
  const ListDiff({
    required this.added,
    required this.removed,
  });

  /// The items that were added.
  final List<T> added;

  /// The items that were removed.
  final List<T> removed;
}

/// Flattens [inputs] and concatenates the elements into a single list.
List<int> concat(List<List<int>> inputs) {
  final result = <int>[];

  for (final input in inputs) {
    result.addAll(input);
  }

  return result;
}

/// Compares two lists [a] and [b] and returns true if they are
/// index-by-index equal. Returns false if they are not equal.
///
// TODO(Unknown): Consider using a constant time comparison for security.
bool listsEqual<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;

  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }

  return true;
}

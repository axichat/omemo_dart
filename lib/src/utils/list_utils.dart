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
/// Uses constant-time comparison to prevent timing attacks when used
/// for cryptographic operations like HMAC verification.
bool listsEqual<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;

  var result = 0;
  for (var i = 0; i < a.length; i++) {
    result |= a[i] == b[i] ? 0 : 1;
  }
  return result == 0;
}

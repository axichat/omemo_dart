import 'dart:convert';

/// Extension methods for String operations.
extension Base64Extension on String {
  /// Base64-decode this string.
  ///
  /// Useful for doing `someString?.fromBase64()` instead of
  /// `someString != null ? base64Decode(someString) : null`.
  List<int> fromBase64() => base64Decode(this);
}

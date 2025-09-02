import 'dart:convert';

/// Extension to convert bytes to base64 for test output
extension BytesToBase64 on List<int> {
  String toBase64() => base64Encode(this);
}

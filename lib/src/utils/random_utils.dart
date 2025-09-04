import 'dart:math';

/// Utility functions for secure random number generation.

/// Generates [length] random bytes using Dart's cryptographically
/// secure random number generator.
///
/// Each byte value is between 0 and 255 inclusive.
List<int> generateRandomBytes(int length) {
  final random = Random.secure();
  return List<int>.generate(
    length,
    (_) => random.nextInt(256),
  );
}

/// Generates a random positive 31-bit number suitable for OMEMO device IDs.
///
/// Returns a value between 1 inclusive and 2^31-1 inclusive (2147483647).
/// This ensures compatibility with XEP-0384 device ID requirements.
int generateRandom32BitNumber() {
  // Generate positive 31-bit number (1 to 2147483647)
  return Random.secure().nextInt(2147483647) + 1;
}

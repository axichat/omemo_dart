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

/// Generates a random 32-bit number.
///
/// Returns a value between 0 inclusive and 2^32 exclusive
/// (2^32 - 1 inclusive).
int generateRandom32BitNumber() {
  return Random.secure().nextInt(4294967295);
}

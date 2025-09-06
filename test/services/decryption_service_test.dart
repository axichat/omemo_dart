import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:omemo_dart/src/services/decryption_service.dart';
import 'package:test/test.dart';

void main() {
  group('DecryptionService', () {
    late DecryptionService service;
    final List<String> logMessages = [];

    setUp(() {
      service = const DecryptionService();
      logMessages.clear();

      // Capture log messages
      Logger.root.level = Level.ALL;
      Logger.root.onRecord.listen((record) {
        if (record.loggerName == 'DecryptionService') {
          logMessages.add(record.message);
        }
      });
    });

    test('logs warning for invalid empty message format', () async {
      // Create an invalid empty message (non-zero bytes)
      final invalidKey = List<int>.filled(32, 1); // All ones instead of zeros
      final hmac = List<int>.filled(16, 0);
      final keyAndHmac = [...invalidKey, ...hmac];

      // Decrypt with null ciphertext (empty message)
      final result = await service.decryptAndVerifyHmac(null, keyAndHmac);

      // Should succeed (backwards compatibility)
      expect(result.isType<String?>(), isTrue);
      expect(result.get<String?>(), isNull);

      // Should have logged a warning
      expect(logMessages.length, equals(1));
      expect(logMessages.first, contains('invalid format'));
      expect(logMessages.first, contains('backwards compatibility'));
    });

    test('does not log warning for valid empty message format', () async {
      // Create a valid empty message (32 zero bytes)
      final validKey = List<int>.filled(32, 0); // All zeros as expected
      final hmac = List<int>.filled(16, 0);
      final keyAndHmac = [...validKey, ...hmac];

      // Decrypt with null ciphertext (empty message)
      final result = await service.decryptAndVerifyHmac(null, keyAndHmac);

      // Should succeed
      expect(result.isType<String?>(), isTrue);
      expect(result.get<String?>(), isNull);

      // Should NOT have logged a warning
      expect(logMessages, isEmpty);
    });
  });
}

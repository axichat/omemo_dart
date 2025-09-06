import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';
import 'package:omemo_dart/src/protocol/validators/stanza_validator.dart';
import 'package:test/test.dart';

void main() {
  group('StanzaValidator', () {
    group('validateIncoming', () {
      test('should pass validation for valid incoming stanza', () {
        const stanza = OmemoIncomingStanza(
          'alice@example.com',
          12345,
          [
            EncryptedKey(1, 'base64key', false),
            EncryptedKey(2, 'base64key2', true),
          ],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isTrue);
        expect(result.errors, isEmpty);
      });

      test('should fail validation for empty sender JID', () {
        const stanza = OmemoIncomingStanza(
          '',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Bare sender JID cannot be empty'));
      });

      test('should fail validation for whitespace-only sender JID', () {
        const stanza = OmemoIncomingStanza(
          '   ',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Bare sender JID cannot be empty'));
      });

      test('should fail validation for negative device ID', () {
        const stanza = OmemoIncomingStanza(
          'alice@example.com',
          -1,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isFalse);
        expect(
          result.errors,
          contains('Sender device ID must be non-negative'),
        );
      });

      test('should fail validation for invalid JID format - no @', () {
        const stanza = OmemoIncomingStanza(
          'aliceexample.com',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Invalid JID format for sender'));
      });

      test('should fail validation for invalid JID format - starts with @', () {
        const stanza = OmemoIncomingStanza(
          '@example.com',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Invalid JID format for sender'));
      });

      test('should fail validation for invalid JID format - ends with @', () {
        const stanza = OmemoIncomingStanza(
          'alice@',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Invalid JID format for sender'));
      });

      test('should fail validation for invalid domain with double dots', () {
        const stanza = OmemoIncomingStanza(
          'alice@exam..ple.com',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Invalid JID format for sender'));
      });

      test('should accumulate multiple validation errors', () {
        const stanza = OmemoIncomingStanza(
          '',
          -1,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = StanzaValidator.validateIncoming(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors.length, equals(3));
        expect(result.errors, contains('Bare sender JID cannot be empty'));
        expect(
          result.errors,
          contains('Sender device ID must be non-negative'),
        );
        expect(result.errors, contains('Invalid JID format for sender'));
      });
    });

    group('validateOutgoing', () {
      test('should pass validation for valid outgoing stanza', () {
        const stanza = OmemoOutgoingStanza(
          ['alice@example.com', 'bob@example.org'],
          'payload content',
        );

        final result = StanzaValidator.validateOutgoing(stanza);

        expect(result.isValid, isTrue);
        expect(result.errors, isEmpty);
      });

      test('should pass validation for valid outgoing stanza with null payload',
          () {
        const stanza = OmemoOutgoingStanza(
          ['alice@example.com'],
          null,
        );

        final result = StanzaValidator.validateOutgoing(stanza);

        expect(result.isValid, isTrue);
        expect(result.errors, isEmpty);
      });

      test('should fail validation for empty recipient list', () {
        const stanza = OmemoOutgoingStanza(
          [],
          'payload content',
        );

        final result = StanzaValidator.validateOutgoing(stanza);

        expect(result.isValid, isFalse);
        expect(
          result.errors,
          contains('At least one recipient JID is required'),
        );
      });

      test('should fail validation for empty recipient JID', () {
        const stanza = OmemoOutgoingStanza(
          ['alice@example.com', ''],
          'payload content',
        );

        final result = StanzaValidator.validateOutgoing(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Recipient JID cannot be empty'));
      });

      test('should fail validation for whitespace-only recipient JID', () {
        const stanza = OmemoOutgoingStanza(
          ['alice@example.com', '   '],
          'payload content',
        );

        final result = StanzaValidator.validateOutgoing(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Recipient JID cannot be empty'));
      });

      test('should fail validation for invalid recipient JID format', () {
        const stanza = OmemoOutgoingStanza(
          ['alice@example.com', 'invalidjid'],
          'payload content',
        );

        final result = StanzaValidator.validateOutgoing(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors, contains('Invalid JID format: invalidjid'));
      });

      test('should fail validation for multiple invalid recipient JIDs', () {
        const stanza = OmemoOutgoingStanza(
          ['alice@example.com', 'invalidjid', 'another@bad@jid.com'],
          'payload content',
        );

        final result = StanzaValidator.validateOutgoing(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors.length, equals(2));
        expect(result.errors, contains('Invalid JID format: invalidjid'));
        expect(
          result.errors,
          contains('Invalid JID format: another@bad@jid.com'),
        );
      });

      test('should accumulate multiple validation errors', () {
        const stanza = OmemoOutgoingStanza(
          ['', 'invalidjid'],
          'payload content',
        );

        final result = StanzaValidator.validateOutgoing(stanza);

        expect(result.isValid, isFalse);
        expect(result.errors.length, equals(2));
        expect(result.errors, contains('Recipient JID cannot be empty'));
        expect(result.errors, contains('Invalid JID format: invalidjid'));
      });
    });

    group('JID validation', () {
      test('should accept valid simple JID', () {
        expect(
          StanzaValidator.validateOutgoing(
            const OmemoOutgoingStanza(['user@domain.com'], null),
          ).isValid,
          isTrue,
        );
      });

      test('should accept valid JID with subdomain', () {
        expect(
          StanzaValidator.validateOutgoing(
            const OmemoOutgoingStanza(['user@chat.example.com'], null),
          ).isValid,
          isTrue,
        );
      });

      test('should accept valid JID with numeric domain', () {
        expect(
          StanzaValidator.validateOutgoing(
            const OmemoOutgoingStanza(['user@192.168.1.1'], null),
          ).isValid,
          isTrue,
        );
      });

      test('should reject JID starting with dot in domain', () {
        expect(
          StanzaValidator.validateOutgoing(
            const OmemoOutgoingStanza(['user@.example.com'], null),
          ).isValid,
          isFalse,
        );
      });

      test('should reject JID ending with dot in domain', () {
        expect(
          StanzaValidator.validateOutgoing(
            const OmemoOutgoingStanza(['user@example.com.'], null),
          ).isValid,
          isFalse,
        );
      });
    });
  });
}

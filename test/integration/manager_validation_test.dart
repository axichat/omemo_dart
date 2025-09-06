import 'package:omemo_dart/src/core/manager.dart';
import 'package:omemo_dart/src/models/errors.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';
import 'package:omemo_dart/src/trust/implementations/always.dart';
import 'package:test/test.dart';

void main() {
  group('OmemoManager Validation Integration', () {
    late OmemoManager manager;

    setUp(() async {
      final device = await OmemoDevice.generateNewDevice(
        'test@example.com',
        opkAmount: 25,
      );

      manager = OmemoManager(
        device,
        AlwaysTrustingTrustManager(),
        (result, recipientJid) async {
          // Empty heartbeat callback
        },
        (jid) async => [], // fetchDeviceList
        (jid, id) async => null, // fetchDeviceBundle
        (jid) async {}, // subscribeToDeviceListNode
        (device) async {}, // publishDeviceBundle
      );
    });

    group('onIncomingStanza validation', () {
      test('should reject incoming stanza with empty sender JID', () async {
        const stanza = OmemoIncomingStanza(
          '',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = await manager.onIncomingStanza(stanza);

        expect(result.error, isA<ValidationError>());
        final error = result.error! as ValidationError;
        expect(error.message, contains('Bare sender JID cannot be empty'));
      });

      test('should reject incoming stanza with negative device ID', () async {
        const stanza = OmemoIncomingStanza(
          'alice@example.com',
          -1,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = await manager.onIncomingStanza(stanza);

        expect(result.error, isA<ValidationError>());
        final error = result.error! as ValidationError;
        expect(
          error.message,
          contains('Sender device ID must be non-negative'),
        );
      });

      test('should reject incoming stanza with invalid JID format', () async {
        const stanza = OmemoIncomingStanza(
          'invalid-jid-format',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = await manager.onIncomingStanza(stanza);

        expect(result.error, isA<ValidationError>());
        final error = result.error! as ValidationError;
        expect(error.message, contains('Invalid JID format for sender'));
      });

      test('should accumulate multiple validation errors', () async {
        const stanza = OmemoIncomingStanza(
          '',
          -1,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        final result = await manager.onIncomingStanza(stanza);

        expect(result.error, isA<ValidationError>());
        final error = result.error! as ValidationError;
        expect(error.message, contains('Bare sender JID cannot be empty'));
        expect(
          error.message,
          contains('Sender device ID must be non-negative'),
        );
        expect(error.message, contains('Invalid JID format for sender'));
      });

      test('should proceed with valid incoming stanza', () async {
        const stanza = OmemoIncomingStanza(
          'alice@example.com',
          12345,
          [EncryptedKey(1, 'base64key', false)],
          'base64payload',
          false,
        );

        // This should not throw a validation error
        // (it may fail later for other reasons like missing keys, but validation should pass)
        final result = await manager.onIncomingStanza(stanza);

        // Validation passed, any error should not be ValidationError
        if (result.error != null) {
          expect(result.error, isNot(isA<ValidationError>()));
        }
      });
    });

    group('onOutgoingStanza validation', () {
      test('should reject outgoing stanza with empty recipient list', () async {
        const stanza = OmemoOutgoingStanza(
          [],
          'payload content',
        );

        expect(
          () async => manager.onOutgoingStanza(stanza),
          throwsA(isA<ArgumentError>()),
        );
      });

      test('should reject outgoing stanza with empty recipient JID', () async {
        const stanza = OmemoOutgoingStanza(
          ['alice@example.com', ''],
          'payload content',
        );

        expect(
          () async => manager.onOutgoingStanza(stanza),
          throwsA(isA<ArgumentError>()),
        );
      });

      test('should reject outgoing stanza with invalid JID format', () async {
        const stanza = OmemoOutgoingStanza(
          ['invalid-jid-format'],
          'payload content',
        );

        expect(
          () async => manager.onOutgoingStanza(stanza),
          throwsA(isA<ArgumentError>()),
        );
      });

      test('should include validation error details in exception', () async {
        const stanza = OmemoOutgoingStanza(
          ['invalid-jid'],
          'payload content',
        );

        try {
          await manager.onOutgoingStanza(stanza);
          fail('Expected ArgumentError to be thrown');
        } catch (e) {
          expect(e.toString(), contains('Invalid stanza:'));
          expect(e.toString(), contains('Invalid JID format: invalid-jid'));
        }
      });

      test('should proceed with valid outgoing stanza', () async {
        const stanza = OmemoOutgoingStanza(
          ['alice@example.com'],
          'payload content',
        );

        // This should not throw a validation error
        // (it may fail later for other reasons like missing device bundles, but validation should pass)
        try {
          await manager.onOutgoingStanza(stanza);
        } catch (e) {
          // Any error should not be an ArgumentError from validation
          expect(e, isNot(isA<ArgumentError>()));
        }
      });
    });
  });
}

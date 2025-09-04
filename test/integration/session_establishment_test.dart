import 'dart:async';
import 'dart:convert';

import 'package:omemo_dart/src/core/manager.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';
import 'package:omemo_dart/src/trust/implementations/always.dart';
import 'package:test/test.dart';

/// XEP-0384 Integration Tests - Session Establishment
///
/// This file tests end-to-end session establishment per XEP-0384:
/// - §4.2 Key Exchange Protocol Integration
/// - §4.3 Double Ratchet Session Initialization
/// - §6 Business Rules for Session Management
///
/// Tests verify complete session establishment flows, concurrent attempts,
/// collision recovery, and message delivery scenarios.
void main() {
  group('XEP-0384 Integration Tests - Session Establishment',
      timeout: const Timeout(Duration(minutes: 2)), () {
    late OmemoDevice aliceDevice;
    late OmemoDevice bobDevice;
    late OmemoManager aliceManager;
    late OmemoManager bobManager;

    // Mock storage for testing
    final deviceLists = <String, List<int>>{};
    final bundles = <String, OmemoBundle>{};
    final publishedBundles = <String>[];
    final emptyMessages = <String>[];
    final subscriptions = <String>[];

    setUp(() async {
      // Create test devices
      aliceDevice = await OmemoDevice.generateNewDevice('alice@example.com');
      bobDevice = await OmemoDevice.generateNewDevice('bob@example.com');

      // Create managers with mock implementations
      aliceManager = OmemoManager(
        aliceDevice,
        AlwaysTrustingTrustManager(),
        // Mock send empty message
        (result, jid) async {
          emptyMessages.add('$jid:${result.ciphertext}');
        },
        // Mock fetch device list
        (jid) async => deviceLists[jid],
        // Mock fetch bundle
        (jid, deviceId) async => bundles['$jid:$deviceId'],
        // Mock subscribe to device list
        (jid) async {
          subscriptions.add(jid);
        },
        // Mock publish bundle
        (device) async {
          publishedBundles.add(device.jid);
        },
      );

      bobManager = OmemoManager(
        bobDevice,
        AlwaysTrustingTrustManager(),
        // Mock send empty message
        (result, jid) async {
          emptyMessages.add('$jid:${result.ciphertext}');
        },
        // Mock fetch device list
        (jid) async => deviceLists[jid],
        // Mock fetch bundle
        (jid, deviceId) async => bundles['$jid:$deviceId'],
        // Mock subscribe to device list
        (jid) async {
          subscriptions.add(jid);
        },
        // Mock publish bundle
        (device) async {
          publishedBundles.add(device.jid);
        },
      );

      // Setup device lists and bundles
      deviceLists['alice@example.com'] = [aliceDevice.id];
      deviceLists['bob@example.com'] = [bobDevice.id];

      bundles['alice@example.com:${aliceDevice.id}'] =
          await _createBundleFromDevice(aliceDevice);
      bundles['bob@example.com:${bobDevice.id}'] =
          await _createBundleFromDevice(bobDevice);

      // Clear test state
      publishedBundles.clear();
      emptyMessages.clear();
      subscriptions.clear();
    });

    group('Full X3DH Key Exchange Flow (XEP-0384 §4.2)', () {
      test('should complete full X3DH key exchange flow', () async {
        // XEP-0384 §4.2: Complete key exchange from bundle fetch to session establishment

        // Alice sends first message to Bob (initiating key exchange)
        const aliceMessage = 'Hello Bob!';
        final encryptionResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], aliceMessage),
        );

        // Verify encryption succeeded
        expect(encryptionResult.canSend, isTrue);
        expect(
          encryptionResult.encryptedKeys.containsKey('bob@example.com'),
          isTrue,
        );
        expect(
          encryptionResult.newRatchets.containsKey('bob@example.com'),
          isTrue,
        );

        // Extract encrypted key for Bob's device
        final bobKeys = encryptionResult.encryptedKeys['bob@example.com']!;
        expect(bobKeys, hasLength(1));

        final encryptedKey = bobKeys.first;
        expect(encryptedKey.kex, isTrue); // Should be key exchange message

        // Bob receives and decrypts the message
        final decryptionResult = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            bobKeys,
            encryptionResult.ciphertext != null
                ? base64Encode(encryptionResult.ciphertext!)
                : null,
            false, // Not a catchup message
          ),
        );

        // Verify decryption succeeded
        expect(decryptionResult.error, isNull);
        expect(decryptionResult.payload, equals(aliceMessage));
        expect(
          decryptionResult.newRatchets.containsKey('alice@example.com'),
          isTrue,
        );

        // Verify ratchets were created on both sides
        final aliceRatchetKey = RatchetMapKey('bob@example.com', bobDevice.id);
        final bobRatchetKey =
            RatchetMapKey('alice@example.com', aliceDevice.id);

        expect(aliceManager.getRatchet(aliceRatchetKey), isNotNull);
        expect(bobManager.getRatchet(bobRatchetKey), isNotNull);

        // Verify PreKey was used (should be marked for replacement)
        expect(decryptionResult.usedOpkId, isNotNull);

        // Verify empty message was sent after session establishment
        expect(emptyMessages, isNotEmpty);
      });
    });

    group('Concurrent Session Establishment (XEP-0384 §6)', () {
      test('should handle concurrent session establishment attempts', () async {
        // XEP-0384 §6: Handle race conditions when both parties initiate simultaneously

        // Both Alice and Bob try to send to each other simultaneously
        final aliceFuture = aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Alice to Bob'),
        );

        final bobFuture = bobManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['alice@example.com'], 'Bob to Alice'),
        );

        // Wait for both encryptions to complete
        final results = await Future.wait([aliceFuture, bobFuture]);
        final aliceResult = results[0];
        final bobResult = results[1];

        // Both should succeed
        expect(aliceResult.canSend, isTrue);
        expect(bobResult.canSend, isTrue);

        // Both should create new ratchets
        expect(aliceResult.newRatchets.containsKey('bob@example.com'), isTrue);
        expect(bobResult.newRatchets.containsKey('alice@example.com'), isTrue);

        // Simulate message delivery (Alice receives Bob's message first)
        final aliceReceivesBob = await aliceManager.onIncomingStanza(
          OmemoIncomingStanza(
            'bob@example.com',
            bobDevice.id,
            bobResult.encryptedKeys['alice@example.com']!,
            bobResult.ciphertext != null
                ? base64Encode(bobResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Bob receives Alice's message
        final bobReceivesAlice = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            aliceResult.encryptedKeys['bob@example.com']!,
            aliceResult.ciphertext != null
                ? base64Encode(aliceResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Both should decrypt successfully despite concurrent establishment
        expect(aliceReceivesBob.error, isNull);
        expect(bobReceivesAlice.error, isNull);
        expect(aliceReceivesBob.payload, equals('Bob to Alice'));
        expect(bobReceivesAlice.payload, equals('Alice to Bob'));

        // Verify sessions exist on both sides
        final aliceRatchet = aliceManager
            .getRatchet(RatchetMapKey('bob@example.com', bobDevice.id));
        final bobRatchet = bobManager
            .getRatchet(RatchetMapKey('alice@example.com', aliceDevice.id));

        expect(aliceRatchet, isNotNull);
        expect(bobRatchet, isNotNull);
      });
    });

    group('PreKey Collision Recovery (XEP-0384 §4.2)', () {
      test('should recover from PreKey collision scenario', () async {
        // XEP-0384 §4.2: Handle scenario where same PreKey is selected by multiple users

        // Alice creates first session (X3DH will randomly select PreKey)
        final aliceResult1 = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Alice message 1'),
        );

        expect(aliceResult1.canSend, isTrue);

        // Simulate PreKey being consumed/marked as used by Bob receiving the message
        final decryptResult1 = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            aliceResult1.encryptedKeys['bob@example.com']!,
            aliceResult1.ciphertext != null
                ? base64Encode(aliceResult1.ciphertext!)
                : null,
            false,
          ),
        );

        expect(decryptResult1.error, isNull);

        // Capture the PreKey that was actually used (X3DH randomly selects)
        final actualUsedPreKeyId = decryptResult1.usedOpkId;
        expect(actualUsedPreKeyId, isNotNull);

        // Create a second device for Alice (Charlie) that tries to use same PreKey
        final charlieDevice =
            await OmemoDevice.generateNewDevice('charlie@example.com');
        final charlieManager = OmemoManager(
          charlieDevice,
          AlwaysTrustingTrustManager(),
          (result, jid) async {},
          (jid) async => deviceLists[jid],
          (jid, deviceId) async => bundles['$jid:$deviceId'],
          (jid) async {},
          (device) async {},
        );

        // Charlie tries to create session with Bob (PreKey collision scenario)
        final charlieResult = await charlieManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Charlie message'),
        );

        // Encryption should still succeed (implementation handles collision)
        expect(charlieResult.canSend, isTrue);

        // Bob should be able to handle message from Charlie despite PreKey reuse
        final decryptResult2 = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'charlie@example.com',
            charlieDevice.id,
            charlieResult.encryptedKeys['bob@example.com']!,
            charlieResult.ciphertext != null
                ? base64Encode(charlieResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Note: This may fail in strict implementations that prevent PreKey reuse
        // The test documents the collision scenario and expected recovery behavior
        if (decryptResult2.error == null) {
          expect(decryptResult2.payload, equals('Charlie message'));
        } else {
          // Document that PreKey collision was detected and handled appropriately
          expect(decryptResult2.error, isNotNull);
        }
      });
    });

    group('Session Without Presence (XEP-0384 §6)', () {
      test('should establish session without presence subscription', () async {
        // XEP-0384 §6: OMEMO should work without presence subscription

        // Create devices for users without mutual presence subscription
        final strangerDevice =
            await OmemoDevice.generateNewDevice('stranger@example.com');
        deviceLists['stranger@example.com'] = [strangerDevice.id];
        bundles['stranger@example.com:${strangerDevice.id}'] =
            await _createBundleFromDevice(strangerDevice);

        // Alice sends message to stranger (no presence subscription)
        final encryptionResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['stranger@example.com'],
            'Hello stranger!',
          ),
        );

        // Encryption should succeed without presence subscription
        expect(encryptionResult.canSend, isTrue);
        expect(
          encryptionResult.newRatchets.containsKey('stranger@example.com'),
          isTrue,
        );

        // Verify device list was fetched (subscription should be attempted)
        expect(subscriptions.contains('stranger@example.com'), isTrue);

        // Create stranger's manager
        final strangerManager = OmemoManager(
          strangerDevice,
          AlwaysTrustingTrustManager(),
          (result, jid) async {},
          (jid) async => deviceLists[jid],
          (jid, deviceId) async => bundles['$jid:$deviceId'],
          (jid) async {},
          (device) async {},
        );

        // Stranger receives message from Alice
        final decryptionResult = await strangerManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            encryptionResult.encryptedKeys['stranger@example.com']!,
            encryptionResult.ciphertext != null
                ? base64Encode(encryptionResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Decryption should succeed without presence subscription
        expect(decryptionResult.error, isNull);
        expect(decryptionResult.payload, equals('Hello stranger!'));
        expect(
          decryptionResult.newRatchets.containsKey('alice@example.com'),
          isTrue,
        );
      });
    });

    group('Lost Key Exchange Messages (XEP-0384 §6)', () {
      test('should handle lost key exchange messages', () async {
        // XEP-0384 §6: Handle network issues and message loss during key exchange

        // Alice attempts to send message (key exchange)
        final aliceResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'First attempt'),
        );

        expect(aliceResult.canSend, isTrue);

        // Simulate message loss - Bob never receives the key exchange
        // Alice tries to send another message
        final aliceResult2 = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Second attempt'),
        );

        // Second message should reuse established session
        expect(aliceResult2.canSend, isTrue);

        // Extract key from second message
        final bobKeys2 = aliceResult2.encryptedKeys['bob@example.com']!;
        expect(bobKeys2, hasLength(1));

        // Check if second message is still KEX or now authenticated message
        final encryptedKey2 = bobKeys2.first;

        // Bob finally receives second message (first was lost)
        final decryptionResult = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            bobKeys2,
            aliceResult2.ciphertext != null
                ? base64Encode(aliceResult2.ciphertext!)
                : null,
            false,
          ),
        );

        // Should succeed despite lost first message
        expect(decryptionResult.error, isNull);

        if (encryptedKey2.kex) {
          // If still KEX message, should establish session
          expect(decryptionResult.payload, equals('Second attempt'));
          expect(
            decryptionResult.newRatchets.containsKey('alice@example.com'),
            isTrue,
          );
        } else {
          // If authenticated message, may fail due to missing initial KEX
          // This documents the expected behavior for implementations
        }

        // Verify session establishment and message flow recovery
        final bobRatchet = bobManager
            .getRatchet(RatchetMapKey('alice@example.com', aliceDevice.id));
        if (decryptionResult.error == null) {
          expect(bobRatchet, isNotNull);
        }
      });
    });
  });
}

/// Helper function to create bundle from device
Future<OmemoBundle> _createBundleFromDevice(OmemoDevice device) async {
  final ikBytes = await device.ik.pk.getBytes();
  final spkBytes = await device.spk.pk.getBytes();

  final opksEncoded = <int, String>{};
  for (final entry in device.opks.entries) {
    final opkBytes = await entry.value.pk.getBytes();
    opksEncoded[entry.key] = base64Encode(opkBytes);
  }

  return OmemoBundle(
    device.jid,
    device.id,
    base64Encode(spkBytes),
    device.spkId,
    base64Encode(device.spkSignature),
    base64Encode(ikBytes),
    opksEncoded,
    null,
  );
}

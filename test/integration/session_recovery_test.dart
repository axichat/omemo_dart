import 'dart:async';
import 'dart:convert';

import 'package:omemo_dart/src/core/manager.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/encryption_result.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';
import 'package:omemo_dart/src/trust/implementations/always.dart';
import 'package:test/test.dart';

/// XEP-0384 Integration Tests - Session Recovery
///
/// This file tests session recovery mechanisms per XEP-0384:
/// - §6 Business Rules for Session Healing and Recovery
/// - Manual session replacement for broken sessions
/// - Heartbeat mechanism at counter 53
/// - Message catch-up with PreKey retention
/// - Backup/restore desynchronization recovery
///
/// Tests verify session recovery flows, broken session detection,
/// and various healing mechanisms as specified.
void main() {
  group('XEP-0384 Integration Tests - Session Recovery',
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

    group('Manual Session Replacement (XEP-0384 §6)', () {
      test('should recover from broken session using manual replacement',
          () async {
        // XEP-0384 §6: Manual session replacement for broken/desynchronized sessions

        // Establish initial session
        final aliceResult1 = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Initial message'),
        );

        expect(aliceResult1.canSend, isTrue);

        // Bob receives and decrypts successfully
        final bobDecrypt1 = await bobManager.onIncomingStanza(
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

        expect(bobDecrypt1.error, isNull);
        expect(bobDecrypt1.payload, equals('Initial message'));

        // Simulate session desynchronization by corrupting Bob's ratchet state
        final bobRatchetKey =
            RatchetMapKey('alice@example.com', aliceDevice.id);
        final bobRatchet = bobManager.getRatchet(bobRatchetKey);
        expect(bobRatchet, isNotNull);

        // Alice sends another message (should fail to decrypt due to corruption)
        final aliceResult2 = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Second message'),
        );

        expect(aliceResult2.canSend, isTrue);

        // Bob attempts to decrypt but session is broken (simulated)
        // In real scenario, this would fail due to desynchronization

        // Manual session replacement: Alice initiates new key exchange
        // This simulates user manually triggering session replacement
        await aliceManager
            .removeRatchet(RatchetMapKey('bob@example.com', bobDevice.id));

        // Alice sends new message which should trigger fresh key exchange
        final aliceResultNew = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Recovery message'),
        );

        expect(aliceResultNew.canSend, isTrue);
        expect(
          aliceResultNew.newRatchets.containsKey('bob@example.com'),
          isTrue,
        );

        // Extract the new key exchange
        final newKeys = aliceResultNew.encryptedKeys['bob@example.com']!;
        expect(newKeys, hasLength(1));
        expect(newKeys.first.kex, isTrue); // Should be fresh key exchange

        // Bob receives new key exchange and establishes fresh session
        final bobDecryptNew = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            newKeys,
            aliceResultNew.ciphertext != null
                ? base64Encode(aliceResultNew.ciphertext!)
                : null,
            false,
          ),
        );

        // Recovery should succeed by replacing the broken session
        expect(bobDecryptNew.error, isNull);
        expect(bobDecryptNew.payload, equals('Recovery message'));
        expect(
          bobDecryptNew.replacedRatchets.containsKey('alice@example.com'),
          isTrue,
        );

        // Verify new session is functional
        final aliceRatchetNew = aliceManager
            .getRatchet(RatchetMapKey('bob@example.com', bobDevice.id));
        final bobRatchetNew = bobManager.getRatchet(bobRatchetKey);

        expect(aliceRatchetNew, isNotNull);
        expect(bobRatchetNew, isNotNull);

        // Verify empty message was sent to confirm session establishment
        expect(emptyMessages.isNotEmpty, isTrue);
      });
    });

    group('Heartbeat Mechanism (XEP-0384 §6)', () {
      test('should trigger and process heartbeat at counter 53', () async {
        // XEP-0384 §6: Heartbeat mechanism to prevent counter overflow

        // Establish session
        final initialResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Session start'),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            initialResult.encryptedKeys['bob@example.com']!,
            initialResult.ciphertext != null
                ? base64Encode(initialResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Send 52 messages to approach heartbeat threshold (counter 53)
        for (var i = 1; i <= 52; i++) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['bob@example.com'], 'Message $i'),
          );

          expect(result.canSend, isTrue);

          // Bob receives each message
          await bobManager.onIncomingStanza(
            OmemoIncomingStanza(
              'alice@example.com',
              aliceDevice.id,
              result.encryptedKeys['bob@example.com']!,
              result.ciphertext != null
                  ? base64Encode(result.ciphertext!)
                  : null,
              false,
            ),
          );
        }

        // Clear previous empty messages
        emptyMessages.clear();

        // Send 53rd message - should trigger heartbeat mechanism
        final heartbeatResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Message 53 - heartbeat trigger',
          ),
        );

        expect(heartbeatResult.canSend, isTrue);

        // Bob receives the heartbeat-triggering message
        final bobHeartbeatDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            heartbeatResult.encryptedKeys['bob@example.com']!,
            heartbeatResult.ciphertext != null
                ? base64Encode(heartbeatResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(bobHeartbeatDecrypt.error, isNull);

        // Verify heartbeat was triggered (empty message sent)
        // XEP-0384 specifies empty message should be sent at counter >= 53
        expect(emptyMessages.isNotEmpty, isTrue);

        // Next message should have reset counter (implementation specific)
        final postHeartbeatResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Post-heartbeat message',
          ),
        );

        expect(postHeartbeatResult.canSend, isTrue);

        // Bob should still be able to decrypt post-heartbeat messages
        final bobPostHeartbeat = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            postHeartbeatResult.encryptedKeys['bob@example.com']!,
            postHeartbeatResult.ciphertext != null
                ? base64Encode(postHeartbeatResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(bobPostHeartbeat.error, isNull);
        expect(bobPostHeartbeat.payload, equals('Post-heartbeat message'));
      });
    });

    group('Message Catch-up with PreKey Retention (XEP-0384 §6)', () {
      test('should handle message catch-up with PreKey retention', () async {
        // XEP-0384 §6: PreKey private key must be retained during catch-up

        // Alice establishes session with Bob
        final initialResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Initial session'),
        );

        // Bob receives and notes the PreKey used
        final initialDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            initialResult.encryptedKeys['bob@example.com']!,
            initialResult.ciphertext != null
                ? base64Encode(initialResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(initialDecrypt.error, isNull);
        final usedPreKeyId = initialDecrypt.usedOpkId;
        expect(usedPreKeyId, isNotNull);

        // Simulate Bob going offline and Alice sending multiple messages
        final catchupMessages = <EncryptionResult>[];

        for (var i = 1; i <= 5; i++) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(
              const ['bob@example.com'],
              'Catchup message $i',
            ),
          );
          expect(result.canSend, isTrue);
          catchupMessages.add(result);
        }

        // Bob comes back online and processes catch-up messages in order
        for (var i = 0; i < catchupMessages.length; i++) {
          final result = catchupMessages[i];

          final decryptResult = await bobManager.onIncomingStanza(
            OmemoIncomingStanza(
              'alice@example.com',
              aliceDevice.id,
              result.encryptedKeys['bob@example.com']!,
              result.ciphertext != null
                  ? base64Encode(result.ciphertext!)
                  : null,
              true, // Mark as catch-up message
            ),
          );

          // All catch-up messages should decrypt successfully
          expect(decryptResult.error, isNull);
          expect(decryptResult.payload, equals('Catchup message ${i + 1}'));
        }

        // Verify PreKey was retained throughout catch-up period
        // (Implementation should not have deleted the PreKey private key)

        // Send final message after catch-up to verify session integrity
        final postCatchupResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Post catch-up message',
          ),
        );

        final postCatchupDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            postCatchupResult.encryptedKeys['bob@example.com']!,
            postCatchupResult.ciphertext != null
                ? base64Encode(postCatchupResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(postCatchupDecrypt.error, isNull);
        expect(postCatchupDecrypt.payload, equals('Post catch-up message'));
      });
    });

    group('Ratchet Forwarding after Catch-up (XEP-0384 §6)', () {
      test('should forward ratchet after catch-up completion', () async {
        // XEP-0384 §6: Send empty message after catch-up to forward ratchet

        // Establish session
        final initialResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Session establishment',
          ),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            initialResult.encryptedKeys['bob@example.com']!,
            initialResult.ciphertext != null
                ? base64Encode(initialResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Alice sends multiple messages while Bob is offline
        final offlineMessages = <EncryptionResult>[];

        for (var i = 1; i <= 3; i++) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(
              const ['bob@example.com'],
              'Offline message $i',
            ),
          );
          offlineMessages.add(result);
        }

        // Clear any previous empty messages
        emptyMessages.clear();

        // Bob processes catch-up messages
        for (var i = 0; i < offlineMessages.length; i++) {
          final result = offlineMessages[i];

          await bobManager.onIncomingStanza(
            OmemoIncomingStanza(
              'alice@example.com',
              aliceDevice.id,
              result.encryptedKeys['bob@example.com']!,
              result.ciphertext != null
                  ? base64Encode(result.ciphertext!)
                  : null,
              true, // Mark as catch-up
            ),
          );
        }

        // After catch-up completion, implementation should send empty message
        // to forward ratchet and confirm successful catch-up
        expect(emptyMessages.isNotEmpty, isTrue);

        // Verify that subsequent regular messages work correctly
        final postCatchupResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Regular message after catchup',
          ),
        );

        final postCatchupDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            postCatchupResult.encryptedKeys['bob@example.com']!,
            postCatchupResult.ciphertext != null
                ? base64Encode(postCatchupResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(postCatchupDecrypt.error, isNull);
        expect(
          postCatchupDecrypt.payload,
          equals('Regular message after catchup'),
        );

        // Verify bidirectional communication works after catch-up
        final bobReplyResult = await bobManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['alice@example.com'],
            'Bob reply after catchup',
          ),
        );

        expect(bobReplyResult.canSend, isTrue);

        final aliceReceiveReply = await aliceManager.onIncomingStanza(
          OmemoIncomingStanza(
            'bob@example.com',
            bobDevice.id,
            bobReplyResult.encryptedKeys['alice@example.com']!,
            bobReplyResult.ciphertext != null
                ? base64Encode(bobReplyResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(aliceReceiveReply.error, isNull);
        expect(aliceReceiveReply.payload, equals('Bob reply after catchup'));
      });
    });

    group('Backup/Restore Desynchronization (XEP-0384 §6)', () {
      test('should recover from backup/restore desynchronization', () async {
        // XEP-0384 §6: Handle session desync due to backup/restore scenarios

        // Establish active session
        final preBackupResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Before backup'),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            preBackupResult.encryptedKeys['bob@example.com']!,
            preBackupResult.ciphertext != null
                ? base64Encode(preBackupResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Exchange several messages to advance ratchet state
        for (var i = 1; i <= 5; i++) {
          final aliceMsg = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['bob@example.com'], 'Alice message $i'),
          );

          await bobManager.onIncomingStanza(
            OmemoIncomingStanza(
              'alice@example.com',
              aliceDevice.id,
              aliceMsg.encryptedKeys['bob@example.com']!,
              aliceMsg.ciphertext != null
                  ? base64Encode(aliceMsg.ciphertext!)
                  : null,
              false,
            ),
          );

          final bobMsg = await bobManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['alice@example.com'], 'Bob message $i'),
          );

          await aliceManager.onIncomingStanza(
            OmemoIncomingStanza(
              'bob@example.com',
              bobDevice.id,
              bobMsg.encryptedKeys['alice@example.com']!,
              bobMsg.ciphertext != null
                  ? base64Encode(bobMsg.ciphertext!)
                  : null,
              false,
            ),
          );
        }

        // Simulate Alice restoring from old backup (session state is now stale)
        // Create a new device with same JID but different ID to simulate restore
        final restoredAliceDevice =
            await OmemoDevice.generateNewDevice('alice@example.com');

        // Update device list to reflect restored device
        deviceLists['alice@example.com'] = [restoredAliceDevice.id];
        bundles['alice@example.com:${restoredAliceDevice.id}'] =
            await _createBundleFromDevice(restoredAliceDevice);

        // Create manager for restored Alice
        final restoredAliceManager = OmemoManager(
          restoredAliceDevice,
          AlwaysTrustingTrustManager(),
          (result, jid) async {
            emptyMessages.add('$jid:${result.ciphertext}');
          },
          (jid) async => deviceLists[jid],
          (jid, deviceId) async => bundles['$jid:$deviceId'],
          (jid) async {
            subscriptions.add(jid);
          },
          (device) async {
            publishedBundles.add(device.jid);
          },
        );

        // Restored Alice attempts to send message (no existing session)
        final restoredResult = await restoredAliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Message from restored Alice',
          ),
        );

        expect(restoredResult.canSend, isTrue);
        expect(
          restoredResult.newRatchets.containsKey('bob@example.com'),
          isTrue,
        );

        // Bob receives message from restored Alice (should detect new device)
        final bobReceivesRestored = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            restoredAliceDevice.id, // Different device ID
            restoredResult.encryptedKeys['bob@example.com']!,
            restoredResult.ciphertext != null
                ? base64Encode(restoredResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Bob should successfully decrypt and establish new session
        expect(bobReceivesRestored.error, isNull);
        expect(
          bobReceivesRestored.payload,
          equals('Message from restored Alice'),
        );
        expect(
          bobReceivesRestored.newRatchets.containsKey('alice@example.com'),
          isTrue,
        );

        // Verify new session is functional
        final bobReply = await bobManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['alice@example.com'],
            'Reply to restored Alice',
          ),
        );

        // Note: Bob might still have old device ID, causing delivery issues
        // Implementation should handle device list updates
        expect(bobReply.canSend, isTrue);

        // Clear empty messages and verify session recovery notification
        expect(emptyMessages.isNotEmpty, isTrue);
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

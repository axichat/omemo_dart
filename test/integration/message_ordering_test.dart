import 'dart:async';
import 'dart:convert';

import 'package:omemo_dart/src/core/manager.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/encryption_result.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';
import 'package:omemo_dart/src/trust/implementations/always.dart';
import 'package:test/test.dart';

/// XEP-0384 Integration Tests - Message Ordering
///
/// This file tests message ordering and network resilience per XEP-0384:
/// - Out-of-order message delivery and decryption
/// - Skip key management for delayed messages
/// - Replay attack prevention mechanisms
/// - Message loss recovery scenarios
/// - Session maintenance during network issues
///
/// Tests verify robust message handling under adverse network conditions
/// and proper cryptographic ordering enforcement as specified.
void main() {
  group('XEP-0384 Integration Tests - Message Ordering',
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

    group('Out-of-Order Message Delivery (XEP-0384 Skip Keys)', () {
      test('should handle out-of-order message delivery', () async {
        // XEP-0384: Double Ratchet must handle out-of-order message delivery

        // Establish session
        final sessionResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Session establishment',
          ),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            sessionResult.encryptedKeys['bob@example.com']!,
            sessionResult.ciphertext != null
                ? base64Encode(sessionResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Alice sends multiple messages in sequence
        final messages = <String, EncryptionResult>{};
        final messageContents = [
          'Message 1 - First',
          'Message 2 - Second',
          'Message 3 - Third',
          'Message 4 - Fourth',
          'Message 5 - Fifth',
        ];

        for (final content in messageContents) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['bob@example.com'], content),
          );
          messages[content] = result;
        }

        // Simulate out-of-order delivery: Bob receives messages 1, 3, 5, 2, 4
        final deliveryOrder = [
          'Message 1 - First', // Normal order
          'Message 3 - Third', // Skip message 2
          'Message 5 - Fifth', // Skip message 4
          'Message 2 - Second', // Delayed message
          'Message 4 - Fourth', // Delayed message
        ];

        final decryptedMessages = <String>[];

        for (final content in deliveryOrder) {
          final result = messages[content]!;

          final decryptResult = await bobManager.onIncomingStanza(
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

          // All messages should decrypt successfully despite out-of-order delivery
          expect(decryptResult.error, isNull);
          expect(decryptResult.payload, equals(content));
          decryptedMessages.add(decryptResult.payload!);
        }

        // Verify all messages were decrypted
        expect(decryptedMessages, hasLength(5));
        expect(decryptedMessages, containsAll(messageContents));

        // Verify session is still functional after out-of-order processing
        final followupResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Post out-of-order message',
          ),
        );

        final followupDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            followupResult.encryptedKeys['bob@example.com']!,
            followupResult.ciphertext != null
                ? base64Encode(followupResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(followupDecrypt.error, isNull);
        expect(followupDecrypt.payload, equals('Post out-of-order message'));
      });
    });

    group('Skip Key Management for Delayed Messages (XEP-0384)', () {
      test('should decrypt delayed messages using skipped keys', () async {
        // XEP-0384: Skip keys must be stored to decrypt delayed messages

        // Establish session
        final sessionResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Initial session'),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            sessionResult.encryptedKeys['bob@example.com']!,
            sessionResult.ciphertext != null
                ? base64Encode(sessionResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Alice sends 10 messages but only 1, 3, 5, 7, 9 are received immediately
        final allMessages = <int, EncryptionResult>{};

        for (var i = 1; i <= 10; i++) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['bob@example.com'], 'Message $i'),
          );
          allMessages[i] = result;
        }

        // Bob receives odd-numbered messages first (1, 3, 5, 7, 9)
        final immediateMessages = [1, 3, 5, 7, 9];

        for (final msgNum in immediateMessages) {
          final result = allMessages[msgNum]!;

          final decryptResult = await bobManager.onIncomingStanza(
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

          expect(decryptResult.error, isNull);
          expect(decryptResult.payload, equals('Message $msgNum'));
        }

        // Later, Bob receives the delayed even-numbered messages (2, 4, 6, 8, 10)
        final delayedMessages = [2, 4, 6, 8, 10];

        for (final msgNum in delayedMessages) {
          final result = allMessages[msgNum]!;

          final decryptResult = await bobManager.onIncomingStanza(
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

          // Delayed messages should decrypt using stored skip keys
          expect(decryptResult.error, isNull);
          expect(decryptResult.payload, equals('Message $msgNum'));
        }

        // Verify session remains functional after skip key usage
        final finalResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Final message after delays',
          ),
        );

        final finalDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            finalResult.encryptedKeys['bob@example.com']!,
            finalResult.ciphertext != null
                ? base64Encode(finalResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(finalDecrypt.error, isNull);
        expect(finalDecrypt.payload, equals('Final message after delays'));
      });
    });

    group('Replay Attack Prevention (XEP-0384)', () {
      test('should prevent replay attacks', () async {
        // XEP-0384: Must detect and prevent replay of duplicate messages

        // Establish session
        final sessionResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Session start'),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            sessionResult.encryptedKeys['bob@example.com']!,
            sessionResult.ciphertext != null
                ? base64Encode(sessionResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Alice sends a legitimate message
        final originalResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Original message'),
        );

        // Bob receives and decrypts the original message
        final originalDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            originalResult.encryptedKeys['bob@example.com']!,
            originalResult.ciphertext != null
                ? base64Encode(originalResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(originalDecrypt.error, isNull);
        expect(originalDecrypt.payload, equals('Original message'));

        // Attacker attempts to replay the same message
        final replayDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            originalResult
                .encryptedKeys['bob@example.com']!, // Same encrypted keys
            originalResult.ciphertext != null
                ? base64Encode(originalResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Replay should be detected and rejected
        expect(replayDecrypt.error, isNotNull);
        expect(replayDecrypt.payload, isNull);

        // Session should remain functional despite replay attempt
        final afterReplayResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'After replay attempt',
          ),
        );

        final afterReplayDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            afterReplayResult.encryptedKeys['bob@example.com']!,
            afterReplayResult.ciphertext != null
                ? base64Encode(afterReplayResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(afterReplayDecrypt.error, isNull);
        expect(afterReplayDecrypt.payload, equals('After replay attempt'));

        // Test replay of old message after several new messages
        final newMessages = <EncryptionResult>[];

        for (var i = 1; i <= 5; i++) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['bob@example.com'], 'New message $i'),
          );
          newMessages.add(result);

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

        // Attempt to replay very old message
        final oldReplayDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            originalResult.encryptedKeys['bob@example.com']!,
            originalResult.ciphertext != null
                ? base64Encode(originalResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Old replay should also be rejected
        expect(oldReplayDecrypt.error, isNotNull);
        expect(oldReplayDecrypt.payload, isNull);
      });
    });

    group('Message Loss and Recovery (XEP-0384)', () {
      test('should handle message loss and recovery', () async {
        // XEP-0384: Handle permanent message loss gracefully

        // Establish session
        final sessionResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Session establishment',
          ),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            sessionResult.encryptedKeys['bob@example.com']!,
            sessionResult.ciphertext != null
                ? base64Encode(sessionResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Alice sends messages 1-10, but messages 3, 6, 7 are permanently lost
        final sentMessages = <int, EncryptionResult>{};
        final lostMessages = {3, 6, 7};

        for (var i = 1; i <= 10; i++) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['bob@example.com'], 'Message $i'),
          );
          sentMessages[i] = result;
        }

        // Bob receives all messages except the lost ones
        final receivedMessages = <int>[];

        for (var i = 1; i <= 10; i++) {
          if (lostMessages.contains(i)) {
            // Skip lost messages
            continue;
          }

          final result = sentMessages[i]!;

          final decryptResult = await bobManager.onIncomingStanza(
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

          if (decryptResult.error == null) {
            receivedMessages.add(i);
            expect(decryptResult.payload, equals('Message $i'));
          }
        }

        // Verify most messages were received (except lost ones)
        expect(receivedMessages, hasLength(7)); // 10 - 3 lost messages
        expect(receivedMessages, containsAll([1, 2, 4, 5, 8, 9, 10]));

        // Alice continues sending after message loss
        final continuationResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Continuation after loss',
          ),
        );

        final continuationDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            continuationResult.encryptedKeys['bob@example.com']!,
            continuationResult.ciphertext != null
                ? base64Encode(continuationResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Session should continue working despite permanent message loss
        expect(continuationDecrypt.error, isNull);
        expect(continuationDecrypt.payload, equals('Continuation after loss'));

        // Verify bidirectional communication works
        final bobReplyResult = await bobManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['alice@example.com'],
            'Bob reply after loss',
          ),
        );

        final bobReplyDecrypt = await aliceManager.onIncomingStanza(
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

        expect(bobReplyDecrypt.error, isNull);
        expect(bobReplyDecrypt.payload, equals('Bob reply after loss'));
      });
    });

    group('Session Maintenance During Network Issues (XEP-0384)', () {
      test('should maintain session despite network issues', () async {
        // XEP-0384: Session must remain robust during various network conditions

        // Establish session
        final sessionResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Initial session'),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            sessionResult.encryptedKeys['bob@example.com']!,
            sessionResult.ciphertext != null
                ? base64Encode(sessionResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Scenario 1: Intermittent connectivity with packet loss
        final intermittentMessages = <EncryptionResult>[];
        final receivedIntermittent = <String>[];

        for (var i = 1; i <= 20; i++) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['bob@example.com'], 'Intermittent $i'),
          );
          intermittentMessages.add(result);

          // Simulate 30% packet loss
          if ((i * 37) % 10 >= 3) {
            // Pseudo-random pattern
            final decryptResult = await bobManager.onIncomingStanza(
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

            if (decryptResult.error == null) {
              receivedIntermittent.add(decryptResult.payload!);
            }
          }
        }

        // Verify session survived intermittent connectivity
        expect(receivedIntermittent.length, greaterThan(10));

        // Scenario 2: Long network outage followed by recovery
        final preOutageResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(['bob@example.com'], 'Before outage'),
        );

        await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            preOutageResult.encryptedKeys['bob@example.com']!,
            preOutageResult.ciphertext != null
                ? base64Encode(preOutageResult.ciphertext!)
                : null,
            false,
          ),
        );

        // Simulate messages sent during outage (not delivered)
        final outageMessages = <EncryptionResult>[];

        for (var i = 1; i <= 10; i++) {
          final result = await aliceManager.onOutgoingStanza(
            OmemoOutgoingStanza(const ['bob@example.com'], 'Outage message $i'),
          );
          outageMessages.add(result);
          // Messages are not delivered to Bob during outage
        }

        // Network recovers - some messages arrive out of order
        final recoveryOrder = [0, 2, 4, 1, 6, 8, 3, 9, 5, 7]; // 0-indexed

        for (final index in recoveryOrder) {
          final result = outageMessages[index];

          final decryptResult = await bobManager.onIncomingStanza(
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

          // Messages should decrypt despite outage and reordering
          expect(decryptResult.error, isNull);
          expect(decryptResult.payload, equals('Outage message ${index + 1}'));
        }

        // Verify session is fully functional after network recovery
        final postRecoveryResult = await aliceManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['bob@example.com'],
            'Post recovery message',
          ),
        );

        final postRecoveryDecrypt = await bobManager.onIncomingStanza(
          OmemoIncomingStanza(
            'alice@example.com',
            aliceDevice.id,
            postRecoveryResult.encryptedKeys['bob@example.com']!,
            postRecoveryResult.ciphertext != null
                ? base64Encode(postRecoveryResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(postRecoveryDecrypt.error, isNull);
        expect(postRecoveryDecrypt.payload, equals('Post recovery message'));

        // Verify bidirectional communication works after all network issues
        final bidirectionalResult = await bobManager.onOutgoingStanza(
          const OmemoOutgoingStanza(
            ['alice@example.com'],
            'Bidirectional test',
          ),
        );

        final bidirectionalDecrypt = await aliceManager.onIncomingStanza(
          OmemoIncomingStanza(
            'bob@example.com',
            bobDevice.id,
            bidirectionalResult.encryptedKeys['alice@example.com']!,
            bidirectionalResult.ciphertext != null
                ? base64Encode(bidirectionalResult.ciphertext!)
                : null,
            false,
          ),
        );

        expect(bidirectionalDecrypt.error, isNull);
        expect(bidirectionalDecrypt.payload, equals('Bidirectional test'));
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

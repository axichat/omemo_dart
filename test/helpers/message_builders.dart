import 'dart:convert';
import 'dart:typed_data';

import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';

/// XEP-0384 Message Test Builders
///
/// This file provides builders for creating test OMEMO messages:
/// - Key exchange message construction
/// - Authenticated message creation
/// - Empty OMEMO message generation
/// - Bundle creation utilities
/// - Stanza formatting helpers
///
/// Simplifies test message creation with proper XEP-0384 structure.

class MessageBuilders {
  /// Creates outgoing stanza for testing
  static OmemoOutgoingStanza createOutgoingStanza({
    required List<String> recipients,
    required String message,
  }) {
    return OmemoOutgoingStanza(recipients, message);
  }

  /// Creates incoming stanza for testing
  static OmemoIncomingStanza createIncomingStanza({
    required String senderJid,
    required int senderDeviceId,
    required List<EncryptedKey> encryptedKeys,
    String? payload,
    bool isCatchup = false,
  }) {
    return OmemoIncomingStanza(
      senderJid,
      senderDeviceId,
      encryptedKeys,
      payload,
      isCatchup,
    );
  }

  /// Creates encrypted key for key exchange message
  static EncryptedKey createKeyExchangeEncryptedKey({
    required int recipientId,
    required String encryptedKey,
    bool isPreKeyMessage = true,
  }) {
    return EncryptedKey(
      recipientId,
      encryptedKey,
      isPreKeyMessage, // KEX message
    );
  }

  /// Creates encrypted key for authenticated message
  static EncryptedKey createAuthenticatedEncryptedKey({
    required int recipientId,
    required String encryptedKey,
  }) {
    return EncryptedKey(
      recipientId,
      encryptedKey,
      false, // Not KEX message
    );
  }

  /// Creates OMEMO bundle for testing
  static OmemoBundle createBundle({
    required String jid,
    required int deviceId,
    required String signedPreKey,
    required int signedPreKeyId,
    required String signedPreKeySignature,
    required String identityKey,
    required Map<int, String> preKeys,
    String? deviceLabel,
  }) {
    return OmemoBundle(
      jid,
      deviceId,
      signedPreKey,
      signedPreKeyId,
      signedPreKeySignature,
      identityKey,
      preKeys,
      deviceLabel,
    );
  }

  /// Creates minimal bundle with required fields
  static OmemoBundle createMinimalBundle({
    required String jid,
    required int deviceId,
  }) {
    return OmemoBundle(
      jid,
      deviceId,
      'test_signed_prekey',
      1,
      'test_signature',
      'test_identity_key',
      {1: 'test_prekey'},
      null,
    );
  }

  /// Creates bundle with many PreKeys
  static OmemoBundle createLargeBundle({
    required String jid,
    required int deviceId,
    required int preKeyCount,
  }) {
    final preKeys = <int, String>{};
    for (var i = 1; i <= preKeyCount; i++) {
      preKeys[i] = 'test_prekey_$i';
    }

    return OmemoBundle(
      jid,
      deviceId,
      'test_signed_prekey',
      1,
      'test_signature',
      'test_identity_key',
      preKeys,
      null,
    );
  }

  /// Creates bundle with invalid signature
  static OmemoBundle createInvalidSignatureBundle({
    required String jid,
    required int deviceId,
  }) {
    return OmemoBundle(
      jid,
      deviceId,
      'test_signed_prekey',
      1,
      'invalid_signature_data', // Invalid signature
      'test_identity_key',
      {1: 'test_prekey'},
      null,
    );
  }

  /// Creates series of test messages
  static List<String> createMessageSeries({
    required String prefix,
    required int count,
  }) {
    return List.generate(count, (i) => '$prefix ${i + 1}');
  }

  /// Creates out-of-order message delivery scenario
  static List<String> createOutOfOrderMessages({
    required String prefix,
    required int totalMessages,
    required List<int> deliveryOrder,
  }) {
    final allMessages =
        createMessageSeries(prefix: prefix, count: totalMessages);
    return deliveryOrder.map((index) => allMessages[index - 1]).toList();
  }

  /// Creates empty OMEMO message payload
  static String createEmptyOmemoPayload() {
    final emptyBytes = Uint8List(32); // 32 zero bytes
    return base64Encode(emptyBytes);
  }

  /// Creates heartbeat message
  static OmemoOutgoingStanza createHeartbeatMessage(List<String> recipients) {
    return OmemoOutgoingStanza(recipients, ''); // Empty message content
  }

  /// Creates test message with specific encryption parameters
  static TestMessage createTestMessage({
    required String content,
    required String sender,
    required String recipient,
    required int messageNumber,
    bool isKeyExchange = false,
    bool isHeartbeat = false,
  }) {
    return TestMessage(
      content: isHeartbeat ? '' : content,
      sender: sender,
      recipient: recipient,
      messageNumber: messageNumber,
      isKeyExchange: isKeyExchange,
      isHeartbeat: isHeartbeat,
      timestamp: DateTime.now(),
    );
  }

  /// Creates catch-up message series
  static List<TestMessage> createCatchUpMessages({
    required String sender,
    required String recipient,
    required int startNumber,
    required int count,
  }) {
    return List.generate(
      count,
      (i) => TestMessage(
        content: 'Catchup message ${startNumber + i}',
        sender: sender,
        recipient: recipient,
        messageNumber: startNumber + i,
        isKeyExchange: false,
        isHeartbeat: false,
        timestamp: DateTime.now().subtract(Duration(minutes: count - i)),
        isCatchup: true,
      ),
    );
  }

  /// Creates duplicate message for replay testing
  static TestMessage createDuplicateMessage(TestMessage original) {
    return TestMessage(
      content: original.content,
      sender: original.sender,
      recipient: original.recipient,
      messageNumber: original.messageNumber,
      isKeyExchange: original.isKeyExchange,
      isHeartbeat: original.isHeartbeat,
      timestamp: DateTime.now(), // Different timestamp
      isDuplicate: true,
    );
  }

  /// Creates device list for testing
  static List<int> createDeviceList(List<int> deviceIds) {
    return List.from(deviceIds);
  }

  /// Creates device list with specific constraints
  static List<int> createConstrainedDeviceList({
    required int minDevices,
    required int maxDevices,
    required int baseDeviceId,
  }) {
    final deviceCount = minDevices + (maxDevices - minDevices) ~/ 2;
    return List.generate(deviceCount, (i) => baseDeviceId + i);
  }

  /// Creates session establishment scenario
  static SessionScenario createSessionEstablishmentScenario({
    required String aliceJid,
    required String bobJid,
    required int aliceDeviceId,
    required int bobDeviceId,
  }) {
    return SessionScenario(
      aliceJid: aliceJid,
      bobJid: bobJid,
      aliceDeviceId: aliceDeviceId,
      bobDeviceId: bobDeviceId,
      initialMessage: 'Hello from Alice to Bob!',
      responseMessage: 'Hi Alice, this is Bob!',
    );
  }

  /// Creates multi-device scenario
  static MultiDeviceScenario createMultiDeviceScenario({
    required String userJid,
    required List<int> deviceIds,
    required String message,
  }) {
    return MultiDeviceScenario(
      userJid: userJid,
      deviceIds: deviceIds,
      broadcastMessage: message,
      expectedRecipients: deviceIds.length,
    );
  }

  /// Creates network failure scenario
  static NetworkScenario createNetworkFailureScenario({
    required List<String> messages,
    required List<int> lostMessageIndices,
    required List<int> delayedMessageIndices,
  }) {
    return NetworkScenario(
      allMessages: messages,
      lostMessages: lostMessageIndices,
      delayedMessages: delayedMessageIndices,
      packetLossRate: lostMessageIndices.length / messages.length,
    );
  }

  /// Creates PreKey collision scenario
  static PreKeyCollisionScenario createPreKeyCollisionScenario({
    required String aliceJid,
    required String bobJid,
    required String charlieJid,
    required int bobDeviceId,
    required int sharedPreKeyId,
  }) {
    return PreKeyCollisionScenario(
      aliceJid: aliceJid,
      bobJid: bobJid,
      charlieJid: charlieJid,
      targetDeviceId: bobDeviceId,
      collidingPreKeyId: sharedPreKeyId,
      aliceMessage: 'Alice to Bob',
      charlieMessage: 'Charlie to Bob',
    );
  }

  /// Validates message structure
  static bool validateMessageStructure(TestMessage message) {
    return message.content.isNotEmpty &&
        message.sender.isNotEmpty &&
        message.recipient.isNotEmpty &&
        message.messageNumber >= 0;
  }

  /// Converts test message to outgoing stanza
  static OmemoOutgoingStanza toOutgoingStanza(TestMessage message) {
    return OmemoOutgoingStanza([message.recipient], message.content);
  }

  /// Creates batch of encrypted keys for multiple recipients
  static List<EncryptedKey> createEncryptedKeyBatch({
    required List<int> recipientIds,
    required String baseEncryptedKey,
    bool isKeyExchange = false,
  }) {
    return recipientIds
        .map(
          (id) => EncryptedKey(
            id,
            '${baseEncryptedKey}_$id',
            isKeyExchange,
          ),
        )
        .toList();
  }
}

/// Test message container
class TestMessage {
  const TestMessage({
    required this.content,
    required this.sender,
    required this.recipient,
    required this.messageNumber,
    required this.isKeyExchange,
    required this.isHeartbeat,
    required this.timestamp,
    this.isCatchup = false,
    this.isDuplicate = false,
  });

  final String content;
  final String sender;
  final String recipient;
  final int messageNumber;
  final bool isKeyExchange;
  final bool isHeartbeat;
  final DateTime timestamp;
  final bool isCatchup;
  final bool isDuplicate;

  @override
  String toString() =>
      'TestMessage($content, $sender->$recipient, #$messageNumber)';
}

/// Session establishment scenario
class SessionScenario {
  const SessionScenario({
    required this.aliceJid,
    required this.bobJid,
    required this.aliceDeviceId,
    required this.bobDeviceId,
    required this.initialMessage,
    required this.responseMessage,
  });

  final String aliceJid;
  final String bobJid;
  final int aliceDeviceId;
  final int bobDeviceId;
  final String initialMessage;
  final String responseMessage;
}

/// Multi-device messaging scenario
class MultiDeviceScenario {
  const MultiDeviceScenario({
    required this.userJid,
    required this.deviceIds,
    required this.broadcastMessage,
    required this.expectedRecipients,
  });

  final String userJid;
  final List<int> deviceIds;
  final String broadcastMessage;
  final int expectedRecipients;
}

/// Network failure simulation scenario
class NetworkScenario {
  const NetworkScenario({
    required this.allMessages,
    required this.lostMessages,
    required this.delayedMessages,
    required this.packetLossRate,
  });

  final List<String> allMessages;
  final List<int> lostMessages;
  final List<int> delayedMessages;
  final double packetLossRate;
}

/// PreKey collision test scenario
class PreKeyCollisionScenario {
  const PreKeyCollisionScenario({
    required this.aliceJid,
    required this.bobJid,
    required this.charlieJid,
    required this.targetDeviceId,
    required this.collidingPreKeyId,
    required this.aliceMessage,
    required this.charlieMessage,
  });

  final String aliceJid;
  final String bobJid;
  final String charlieJid;
  final int targetDeviceId;
  final int collidingPreKeyId;
  final String aliceMessage;
  final String charlieMessage;
}

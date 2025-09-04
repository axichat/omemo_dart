import 'dart:typed_data';
import 'package:omemo_dart/src/protocol/omemo/empty_message_handler.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:test/test.dart';

void main() {
  group('EmptyMessageHandler', () {
    test('creates 32 zero-byte empty payload', () {
      final payload = EmptyMessageHandler.createEmptyPayload();

      expect(payload.length, equals(32));
      expect(payload.every((byte) => byte == 0), isTrue);
    });

    test('validates empty payload correctly', () {
      final validPayload = Uint8List(32);
      final invalidShortPayload = Uint8List(16);
      final invalidLongPayload = Uint8List(64);
      final invalidNonZeroPayload = Uint8List.fromList([1, 0, 0, 0]);

      expect(EmptyMessageHandler.isValidEmptyPayload(validPayload), isTrue);
      expect(
        EmptyMessageHandler.isValidEmptyPayload(invalidShortPayload),
        isFalse,
      );
      expect(
        EmptyMessageHandler.isValidEmptyPayload(invalidLongPayload),
        isFalse,
      );
      expect(
        EmptyMessageHandler.isValidEmptyPayload(invalidNonZeroPayload),
        isFalse,
      );
      expect(EmptyMessageHandler.isValidEmptyPayload(null), isFalse);
    });

    test('creates empty message XML without payload element', () {
      const senderDeviceId = 12345;
      const recipientJid = 'alice@example.com';
      const encryptedKey = EncryptedKey(67890, 'ZW1wdHlLZXk=', false);
      final recipientKeys = {
        recipientJid: [encryptedKey],
      };

      final xml = EmptyMessageHandler.createEmptyMessageXml(
        senderDeviceId: senderDeviceId,
        recipientKeys: recipientKeys,
      );

      expect(xml, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
      expect(xml, contains("<header sid='$senderDeviceId'>"));
      expect(xml, contains("<keys jid='$recipientJid'>"));
      expect(xml, contains("<key rid='67890'>ZW1wdHlLZXk=</key>"));
      expect(xml, isNot(contains('<payload>')));
      expect(xml, contains('</encrypted>'));
    });

    test('creates complete empty message stanza', () {
      const fromJid = 'sender@example.com';
      const toJid = 'recipient@example.com';
      const senderDeviceId = 12345;
      const messageId = 'empty-msg-1';
      const encryptedKey = EncryptedKey(67890, 'ZW1wdHlLZXk=', false);
      final recipientKeys = {
        toJid: [encryptedKey],
      };

      final stanza = EmptyMessageHandler.createEmptyMessageStanza(
        fromJid: fromJid,
        toJid: toJid,
        senderDeviceId: senderDeviceId,
        recipientKeys: recipientKeys,
        messageId: messageId,
      );

      expect(
        stanza,
        contains(
          "<message from='$fromJid' to='$toJid' type='chat' id='$messageId'>",
        ),
      );
      expect(stanza, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
      expect(stanza, isNot(contains('<payload>')));
      expect(stanza, contains('</message>'));
    });

    group('Factory methods', () {
      const recipientJid = 'bob@example.com';
      const senderDeviceId = 12345;
      final encryptedKeys = [
        const EncryptedKey(11111, 'aGVhcnRiZWF0', false),
        const EncryptedKey(22222, 'c2Vzc2lvbk1n', true),
      ];

      test('creates heartbeat message', () {
        final heartbeat = EmptyMessageHandler.createHeartbeat(
          recipientJid: recipientJid,
          senderDeviceId: senderDeviceId,
          encryptedKeys: encryptedKeys,
        );

        expect(heartbeat.type, equals(EmptyMessageType.heartbeat));
        expect(heartbeat.recipientJid, equals(recipientJid));
        expect(heartbeat.senderDeviceId, equals(senderDeviceId));
        expect(heartbeat.encryptedKeys, equals(encryptedKeys));
        expect(heartbeat.payload.length, equals(32));
        expect(heartbeat.payload.every((byte) => byte == 0), isTrue);
      });

      test('creates session management message', () {
        final sessionMsg = EmptyMessageHandler.createSessionManagement(
          recipientJid: recipientJid,
          senderDeviceId: senderDeviceId,
          encryptedKeys: encryptedKeys,
        );

        expect(sessionMsg.type, equals(EmptyMessageType.sessionManagement));
        expect(sessionMsg.recipientJid, equals(recipientJid));
        expect(sessionMsg.senderDeviceId, equals(senderDeviceId));
      });

      test('creates key exchange acknowledgment message', () {
        final ackMsg = EmptyMessageHandler.createKeyExchangeAcknowledgment(
          recipientJid: recipientJid,
          senderDeviceId: senderDeviceId,
          encryptedKeys: encryptedKeys,
        );

        expect(ackMsg.type, equals(EmptyMessageType.keyExchangeAck));
        expect(ackMsg.recipientJid, equals(recipientJid));
        expect(ackMsg.senderDeviceId, equals(senderDeviceId));
      });
    });

    group('EmptyMessage', () {
      const recipientJid = 'bob@example.com';
      const senderDeviceId = 12345;
      final encryptedKeys = [const EncryptedKey(67890, 'dGVzdEtleQ==', false)];

      test('converts to XML encrypted element', () {
        final heartbeat = EmptyMessageHandler.createHeartbeat(
          recipientJid: recipientJid,
          senderDeviceId: senderDeviceId,
          encryptedKeys: encryptedKeys,
        );

        final xml = heartbeat.toXmlEncryptedElement();

        expect(xml, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
        expect(xml, contains("<header sid='$senderDeviceId'>"));
        expect(xml, contains("<keys jid='$recipientJid'>"));
        expect(xml, isNot(contains('<payload>')));
      });

      test('converts to complete message stanza', () {
        const fromJid = 'alice@example.com';
        const messageId = 'heartbeat-123';

        final heartbeat = EmptyMessageHandler.createHeartbeat(
          recipientJid: recipientJid,
          senderDeviceId: senderDeviceId,
          encryptedKeys: encryptedKeys,
        );

        final stanza = heartbeat.toMessageStanza(
          fromJid: fromJid,
          messageId: messageId,
        );

        expect(
          stanza,
          contains(
            "<message from='$fromJid' to='$recipientJid' type='chat' id='$messageId'>",
          ),
        );
        expect(stanza, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
        expect(stanza, contains('</message>'));
      });

      test('implements equality correctly', () {
        final msg1 = EmptyMessageHandler.createHeartbeat(
          recipientJid: recipientJid,
          senderDeviceId: senderDeviceId,
          encryptedKeys: encryptedKeys,
        );

        final msg2 = EmptyMessageHandler.createHeartbeat(
          recipientJid: recipientJid,
          senderDeviceId: senderDeviceId,
          encryptedKeys: encryptedKeys,
        );

        final msg3 = EmptyMessageHandler.createSessionManagement(
          recipientJid: recipientJid,
          senderDeviceId: senderDeviceId,
          encryptedKeys: encryptedKeys,
        );

        expect(msg1, equals(msg2));
        expect(msg1, isNot(equals(msg3)));
        expect(msg1.hashCode, equals(msg2.hashCode));
      });
    });
  });
}

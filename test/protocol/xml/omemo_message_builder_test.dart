import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/protocol/xml/omemo_message_builder.dart';
import 'package:test/test.dart';

void main() {
  group('OmemoMessageBuilder', () {
    test('builds basic encrypted element', () {
      const senderDeviceId = 27183;
      const recipientJid = 'juliet@capulet.lit';
      const key = EncryptedKey(31415, 'dGVzdEVuY3J5cHRlZEtleQ==', false);

      final xml = OmemoMessageBuilder()
          .withSenderDeviceId(senderDeviceId)
          .withKeyForRecipient(recipientJid, key)
          .withPayload('dGVzdFBheWxvYWQ=')
          .buildEncryptedElement();

      expect(xml, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
      expect(xml, contains("<header sid='$senderDeviceId'>"));
      expect(xml, contains("<keys jid='$recipientJid'>"));
      expect(
        xml,
        contains("<key rid='31415'>dGVzdEVuY3J5cHRlZEtleQ==</key>"),
      );
      expect(xml, contains('<payload>dGVzdFBheWxvYWQ=</payload>'));
      expect(xml, contains('</encrypted>'));
    });

    test('builds key exchange message with kex attribute', () {
      const senderDeviceId = 27183;
      const recipientJid = 'juliet@capulet.lit';
      const keyExchangeKey = EncryptedKey(31415, 'a2V4S2V5', true);
      const regularKey = EncryptedKey(12321, 'cmVnS2V5', false);

      final xml = OmemoMessageBuilder()
          .withSenderDeviceId(senderDeviceId)
          .withKeysForRecipient(recipientJid, [keyExchangeKey, regularKey])
          .withPayload('dGVzdFBheWxvYWQ=')
          .buildEncryptedElement();

      expect(xml, contains("<key rid='31415' kex='true'>a2V4S2V5</key>"));
      expect(xml, contains("<key rid='12321'>cmVnS2V5</key>"));
    });

    test('builds empty OMEMO message without payload', () {
      const senderDeviceId = 27183;
      const recipientJid = 'juliet@capulet.lit';
      const key = EncryptedKey(31415, 'ZW1wdHlLZXk=', false);

      final xml = OmemoMessageBuilder()
          .withSenderDeviceId(senderDeviceId)
          .withKeyForRecipient(recipientJid, key)
          .asEmptyMessage()
          .buildEncryptedElement();

      expect(xml, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
      expect(xml, contains("<header sid='$senderDeviceId'>"));
      expect(xml, contains("<keys jid='$recipientJid'>"));
      expect(xml, contains("<key rid='31415'>ZW1wdHlLZXk=</key>"));
      expect(xml, isNot(contains('<payload>')));
      expect(xml, contains('</encrypted>'));
    });

    test('builds message with multiple recipients', () {
      const senderDeviceId = 27183;
      const recipient1 = 'juliet@capulet.lit';
      const recipient2 = 'romeo@montague.lit';
      const key1 = EncryptedKey(31415, 'anVsaWV0S2V5', false);
      const key2 = EncryptedKey(1337, 'cm9tZW9LZXk=', true);

      final xml = OmemoMessageBuilder()
          .withSenderDeviceId(senderDeviceId)
          .withKeyForRecipient(recipient1, key1)
          .withKeyForRecipient(recipient2, key2)
          .withPayload('dGVzdFBheWxvYWQ=')
          .buildEncryptedElement();

      expect(xml, contains("<keys jid='$recipient1'>"));
      expect(xml, contains("<key rid='31415'>anVsaWV0S2V5</key>"));
      expect(xml, contains("<keys jid='$recipient2'>"));
      expect(
        xml,
        contains("<key rid='1337' kex='true'>cm9tZW9LZXk=</key>"),
      );
    });

    test('builds complete message stanza', () {
      const senderDeviceId = 27183;
      const fromJid = 'romeo@montague.lit';
      const toJid = 'juliet@capulet.lit';
      const messageId = 'send1';
      const key = EncryptedKey(31415, 'dGVzdEVuY3J5cHRlZEtleQ==', false);

      final xml = OmemoMessageBuilder()
          .withSenderDeviceId(senderDeviceId)
          .withKeyForRecipient(toJid, key)
          .withPayload('dGVzdFBheWxvYWQ=')
          .buildMessageStanza(
            fromJid: fromJid,
            toJid: toJid,
            messageId: messageId,
          );

      expect(
        xml,
        contains(
          "<message from='$fromJid' to='$toJid' type='chat' id='$messageId'>",
        ),
      );
      expect(xml, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
      expect(xml, contains('</message>'));
    });

    test('validates required fields', () {
      expect(
        () => OmemoMessageBuilder().buildEncryptedElement(),
        throwsArgumentError,
      );

      expect(
        () => OmemoMessageBuilder()
            .withSenderDeviceId(123)
            .buildEncryptedElement(),
        throwsArgumentError,
      );

      expect(
        () =>
            OmemoMessageBuilder().withSenderDeviceId(123).withKeysForRecipient(
          'test@example.com',
          [],
        ).buildEncryptedElement(),
        throwsArgumentError,
      );
    });

    test('validates empty message constraints', () {
      const key = EncryptedKey(123, 'dGVzdA==', false);

      expect(
        () => OmemoMessageBuilder()
            .withSenderDeviceId(123)
            .withKeyForRecipient('test@example.com', key)
            .asEmptyMessage()
            .withPayload('payload')
            .buildEncryptedElement(),
        throwsArgumentError,
      );
    });

    test('validates non-empty message constraints', () {
      const key = EncryptedKey(123, 'dGVzdA==', false);

      expect(
        () => OmemoMessageBuilder()
            .withSenderDeviceId(123)
            .withKeyForRecipient('test@example.com', key)
            .buildEncryptedElement(),
        throwsArgumentError,
      );
    });

    group('factory methods', () {
      test('creates heartbeat message builder', () {
        const senderDeviceId = 123;
        const key = EncryptedKey(456, 'aGVhcnRiZWF0', false);

        final xml = OmemoMessageBuilder.heartbeat(senderDeviceId)
            .withKeyForRecipient('test@example.com', key)
            .buildEncryptedElement();

        expect(xml, contains("<header sid='$senderDeviceId'>"));
        expect(xml, isNot(contains('<payload>')));
      });

      test('creates key exchange message builder', () {
        const senderDeviceId = 123;
        const key = EncryptedKey(456, 'a2V4TWVzc2FnZQ==', true);

        final xml = OmemoMessageBuilder.keyExchange(senderDeviceId)
            .withKeyForRecipient('test@example.com', key)
            .withPayload('dGVzdA==')
            .buildEncryptedElement();

        expect(xml, contains("<header sid='$senderDeviceId'>"));
        expect(xml, contains('<payload>dGVzdA==</payload>'));
        expect(xml, contains("kex='true'"));
      });

      test('creates regular message builder', () {
        const senderDeviceId = 123;
        const payload = 'cmVndWxhck1zZw==';
        const key = EncryptedKey(456, 'cmVndWxhcktleQ==', false);

        final xml = OmemoMessageBuilder.regular(senderDeviceId, payload)
            .withKeyForRecipient('test@example.com', key)
            .buildEncryptedElement();

        expect(xml, contains("<header sid='$senderDeviceId'>"));
        expect(xml, contains('<payload>$payload</payload>'));
        expect(xml, isNot(contains("kex='true'")));
      });
    });
  });
}

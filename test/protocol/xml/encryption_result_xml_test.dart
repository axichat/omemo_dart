import 'dart:convert';

import 'package:omemo_dart/src/models/omemo/encryption_result.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:test/test.dart';

void main() {
  group('EncryptionResult XML Builder Tests', () {
    test('should build XML element for empty message', () {
      const result = EncryptionResult(
        null, // no ciphertext
        {
          'bob@example.com': [
            EncryptedKey(123, 'dGVzdEtleQ==', true),
          ],
        },
        {},
        {},
        {},
        true,
        isEmptyMessage: true,
      );

      final xml = result.buildXmlElement(456);

      expect(xml, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
      expect(xml, contains("<header sid='456'>"));
      expect(xml, contains("<keys jid='bob@example.com'>"));
      expect(xml, contains("<key rid='123' kex='true'>dGVzdEtleQ==</key>"));
      expect(xml, contains('</keys>'));
      expect(xml, contains('</header>'));
      expect(xml, contains('</encrypted>'));
      // Empty messages should not have payload element
      expect(xml, isNot(contains('<payload>')));
    });

    test('should build XML element for regular message', () {
      const testPayload = 'test payload content';
      final testCiphertext = utf8.encode(testPayload);

      final result = EncryptionResult(
        testCiphertext,
        const {
          'alice@example.com': [
            EncryptedKey(789, 'YWxpY2VLZXk=', false),
          ],
          'bob@example.com': [
            EncryptedKey(101, 'Ym9iS2V5', true),
          ],
        },
        const {},
        const {},
        const {},
        true,
      );

      final xml = result.buildXmlElement(456);

      expect(xml, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
      expect(xml, contains("<header sid='456'>"));
      expect(xml, contains("<keys jid='alice@example.com'>"));
      expect(xml, contains("<key rid='789'>YWxpY2VLZXk=</key>"));
      expect(xml, contains("<keys jid='bob@example.com'>"));
      expect(xml, contains("<key rid='101' kex='true'>Ym9iS2V5</key>"));
      expect(xml, contains('</keys>'));
      expect(xml, contains('</header>'));
      expect(xml, contains('<payload>'));
      expect(xml, contains(base64.encode(testCiphertext)));
      expect(xml, contains('</payload>'));
      expect(xml, contains('</encrypted>'));
    });

    test('should build complete message stanza', () {
      const result = EncryptionResult(
        null,
        {
          'bob@example.com': [
            EncryptedKey(123, 'dGVzdEtleQ==', true),
          ],
        },
        {},
        {},
        {},
        true,
        isEmptyMessage: true,
      );

      final xml = result.buildMessageStanza(
        senderDeviceId: 456,
        fromJid: 'alice@example.com',
        toJid: 'bob@example.com',
        messageId: 'msg123',
      );

      expect(
        xml,
        contains(
          "<message from='alice@example.com' to='bob@example.com' type='chat' id='msg123'>",
        ),
      );
      expect(xml, contains("<encrypted xmlns='urn:xmpp:omemo:2'>"));
      expect(xml, contains("<header sid='456'>"));
      expect(xml, contains("<keys jid='bob@example.com'>"));
      expect(xml, contains("<key rid='123' kex='true'>dGVzdEtleQ==</key>"));
      expect(xml, contains('</message>'));
    });

    test('should build message stanza without optional parameters', () {
      const result = EncryptionResult(
        null,
        {
          'bob@example.com': [
            EncryptedKey(123, 'dGVzdEtleQ==', true),
          ],
        },
        {},
        {},
        {},
        true,
        isEmptyMessage: true,
      );

      final xml = result.buildMessageStanza(
        senderDeviceId: 456,
        fromJid: 'alice@example.com',
        toJid: 'bob@example.com',
      );

      expect(
        xml,
        contains(
          "<message from='alice@example.com' to='bob@example.com' type='chat'>",
        ),
      );
      expect(xml, isNot(contains(' id=')));
      expect(xml, contains('</message>'));
    });
  });
}

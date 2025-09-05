import 'dart:convert';
import 'package:meta/meta.dart';
import 'package:omemo_dart/src/models/omemo/errors.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/protocol/xml/omemo_message_builder.dart';

@immutable
class EncryptionResult {
  const EncryptionResult(
    this.ciphertext,
    this.encryptedKeys,
    this.deviceEncryptionErrors,
    this.newRatchets,
    this.replacedRatchets,
    this.canSend, {
    this.isEmptyMessage = false,
  });

  /// The actual message that was encrypted.
  final List<int>? ciphertext;

  /// Mapping of the device Id to the key for decrypting ciphertext, encrypted
  /// for the ratchet with said device Id.
  final Map<String, List<EncryptedKey>> encryptedKeys;

  /// Mapping of a JID to
  final Map<String, List<EncryptToJidError>> deviceEncryptionErrors;

  /// Mapping of JIDs to a list of device ids for which we created a new ratchet session.
  final Map<String, List<int>> newRatchets;

  /// Similar to [newRatchets], but the ratchets listed in [replacedRatchets] where also existent before
  /// and replaced with the new ratchet.
  final Map<String, List<int>> replacedRatchets;

  /// A flag indicating that the message could be sent like that, i.e. we were able
  /// to encrypt to at-least one device per recipient.
  final bool canSend;

  /// A flag indicating this is an empty OMEMO message (heartbeat).
  final bool isEmptyMessage;

  /// Builds the XML representation using OmemoMessageBuilder
  String buildXmlElement(int senderDeviceId) {
    final builder = isEmptyMessage
        ? OmemoMessageBuilder.heartbeat(senderDeviceId)
        : OmemoMessageBuilder.keyExchange(senderDeviceId);

    for (final entry in encryptedKeys.entries) {
      builder.withKeysForRecipient(entry.key, entry.value);
    }

    if (!isEmptyMessage && ciphertext != null) {
      builder.withPayload(base64.encode(ciphertext!));
    }

    return builder.buildEncryptedElement();
  }

  /// Builds a complete message stanza with the encrypted element
  String buildMessageStanza({
    required int senderDeviceId,
    required String fromJid,
    required String toJid,
    String? messageId,
    String messageType = 'chat',
  }) {
    final builder = isEmptyMessage
        ? OmemoMessageBuilder.heartbeat(senderDeviceId)
        : OmemoMessageBuilder.keyExchange(senderDeviceId);

    for (final entry in encryptedKeys.entries) {
      builder.withKeysForRecipient(entry.key, entry.value);
    }

    if (!isEmptyMessage && ciphertext != null) {
      builder.withPayload(base64.encode(ciphertext!));
    }

    return builder.buildMessageStanza(
      fromJid: fromJid,
      toJid: toJid,
      messageId: messageId,
      messageType: messageType,
    );
  }
}

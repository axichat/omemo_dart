import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/protocol/xml/omemo_message_builder.dart';

/// Handler for creating and managing empty OMEMO messages as specified in XEP-0384
///
/// Empty OMEMO messages are used for:
/// - Heartbeat messages
/// - Session management
/// - Ratchet advancement
/// - Acknowledging KeyExchange messages
class EmptyMessageHandler {
  /// Creates the standard 32 zero-byte payload for empty OMEMO messages
  ///
  /// According to XEP-0384: "Instead of encrypting the key and authentication tag
  /// of the <payload/> ciphertext with the Double Ratchet session, 32 zero-bytes
  /// are encrypted with the Double Ratchet session directly."
  static Uint8List createEmptyPayload() {
    return Uint8List(32); // 32 zero bytes
  }

  /// Creates an empty OMEMO message XML structure (no <payload> element)
  ///
  /// This creates the XML structure for empty OMEMO messages where the
  /// <encrypted> element contains only a <header> and no <payload>.
  static String createEmptyMessageXml({
    required int senderDeviceId,
    required Map<String, List<EncryptedKey>> recipientKeys,
  }) {
    final builder = OmemoMessageBuilder.heartbeat(senderDeviceId);

    for (final entry in recipientKeys.entries) {
      builder.withKeysForRecipient(entry.key, entry.value);
    }

    return builder.buildEncryptedElement();
  }

  /// Creates a complete empty message stanza
  static String createEmptyMessageStanza({
    required String fromJid,
    required String toJid,
    required int senderDeviceId,
    required Map<String, List<EncryptedKey>> recipientKeys,
    String? messageId,
    String messageType = 'chat',
  }) {
    final builder = OmemoMessageBuilder.heartbeat(senderDeviceId);

    for (final entry in recipientKeys.entries) {
      builder.withKeysForRecipient(entry.key, entry.value);
    }

    return builder.buildMessageStanza(
      fromJid: fromJid,
      toJid: toJid,
      messageId: messageId,
      messageType: messageType,
    );
  }

  /// Validates that a payload is the correct empty OMEMO message format
  static bool isValidEmptyPayload(Uint8List? payload) {
    if (payload == null) return false;
    if (payload.length != 32) return false;
    return payload.every((byte) => byte == 0);
  }

  /// Creates an empty message for heartbeat purposes
  ///
  /// Heartbeats are sent to maintain session state and prevent timeouts
  static EmptyMessage createHeartbeat({
    required String recipientJid,
    required int senderDeviceId,
    required List<EncryptedKey> encryptedKeys,
  }) {
    return EmptyMessage._(
      type: EmptyMessageType.heartbeat,
      recipientJid: recipientJid,
      senderDeviceId: senderDeviceId,
      encryptedKeys: encryptedKeys,
      payload: createEmptyPayload(),
    );
  }

  /// Creates an empty message for session management
  ///
  /// Used after establishing new sessions or for ratchet advancement
  static EmptyMessage createSessionManagement({
    required String recipientJid,
    required int senderDeviceId,
    required List<EncryptedKey> encryptedKeys,
  }) {
    return EmptyMessage._(
      type: EmptyMessageType.sessionManagement,
      recipientJid: recipientJid,
      senderDeviceId: senderDeviceId,
      encryptedKeys: encryptedKeys,
      payload: createEmptyPayload(),
    );
  }

  /// Creates an empty message for acknowledging KeyExchange
  ///
  /// Sent to acknowledge receipt of OMEMOKeyExchange messages
  static EmptyMessage createKeyExchangeAcknowledgment({
    required String recipientJid,
    required int senderDeviceId,
    required List<EncryptedKey> encryptedKeys,
  }) {
    return EmptyMessage._(
      type: EmptyMessageType.keyExchangeAck,
      recipientJid: recipientJid,
      senderDeviceId: senderDeviceId,
      encryptedKeys: encryptedKeys,
      payload: createEmptyPayload(),
    );
  }
}

/// Types of empty OMEMO messages
enum EmptyMessageType {
  heartbeat,
  sessionManagement,
  keyExchangeAck,
}

/// Represents an empty OMEMO message with its metadata
@immutable
class EmptyMessage {
  const EmptyMessage._({
    required this.type,
    required this.recipientJid,
    required this.senderDeviceId,
    required this.encryptedKeys,
    required this.payload,
  });

  final EmptyMessageType type;
  final String recipientJid;
  final int senderDeviceId;
  final List<EncryptedKey> encryptedKeys;
  final Uint8List payload;

  /// Converts to XML encrypted element (no payload)
  String toXmlEncryptedElement() {
    final recipientKeys = <String, List<EncryptedKey>>{
      recipientJid: encryptedKeys,
    };

    return EmptyMessageHandler.createEmptyMessageXml(
      senderDeviceId: senderDeviceId,
      recipientKeys: recipientKeys,
    );
  }

  /// Converts to complete message stanza
  String toMessageStanza({
    required String fromJid,
    String? messageId,
    String messageType = 'chat',
  }) {
    final recipientKeys = <String, List<EncryptedKey>>{
      recipientJid: encryptedKeys,
    };

    return EmptyMessageHandler.createEmptyMessageStanza(
      fromJid: fromJid,
      toJid: recipientJid,
      senderDeviceId: senderDeviceId,
      recipientKeys: recipientKeys,
      messageId: messageId,
      messageType: messageType,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmptyMessage &&
        other.type == type &&
        other.recipientJid == recipientJid &&
        other.senderDeviceId == senderDeviceId &&
        _listEquals(other.encryptedKeys, encryptedKeys) &&
        _uint8ListEquals(other.payload, payload);
  }

  @override
  int get hashCode {
    return Object.hash(
      type,
      recipientJid,
      senderDeviceId,
      Object.hashAll(encryptedKeys),
      Object.hashAll(payload),
    );
  }

  bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool _uint8ListEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';

/// Builder for creating OMEMO XML message structures compliant with XEP-0384
class OmemoMessageBuilder {
  int? _senderDeviceId;
  final Map<String, List<EncryptedKey>> _recipientKeys = {};
  String? _payload;
  bool _isEmptyMessage = false;

  /// Sets the sender device ID (required for header 'sid' attribute)
  // ignore: avoid_returning_this
  OmemoMessageBuilder withSenderDeviceId(int deviceId) {
    _senderDeviceId = deviceId;
    return this;
  }

  /// Adds encrypted keys for a specific recipient JID
  // ignore: avoid_returning_this
  OmemoMessageBuilder withKeysForRecipient(
    String recipientJid,
    List<EncryptedKey> keys,
  ) {
    _recipientKeys[recipientJid] = keys;
    return this;
  }

  /// Adds a single encrypted key for a recipient
  // ignore: avoid_returning_this
  OmemoMessageBuilder withKeyForRecipient(
    String recipientJid,
    EncryptedKey key,
  ) {
    _recipientKeys[recipientJid] = [
      ...(_recipientKeys[recipientJid] ?? []),
      key,
    ];
    return this;
  }

  /// Sets the encrypted payload (base64 encoded envelope)
  // ignore: avoid_returning_this
  OmemoMessageBuilder withPayload(String base64Payload) {
    if (_isEmptyMessage) {
      throw ArgumentError('Cannot set payload on empty message');
    }
    _payload = base64Payload;
    return this;
  }

  /// Marks this as an empty OMEMO message (no payload element)
  // ignore: avoid_returning_this
  OmemoMessageBuilder asEmptyMessage() {
    if (_payload != null) {
      throw ArgumentError('Cannot mark message as empty when payload is set');
    }
    _isEmptyMessage = true;
    return this;
  }

  /// Builds the complete OMEMO encrypted XML structure
  String buildEncryptedElement() {
    _validate();

    final buffer = StringBuffer()
      ..write("<encrypted xmlns='urn:xmpp:omemo:2'>")
      // Header element with sender device ID
      ..write("<header sid='$_senderDeviceId'>");

    // Keys elements grouped by recipient JID
    for (final entry in _recipientKeys.entries) {
      final recipientJid = entry.key;
      final keys = entry.value;

      if (keys.isNotEmpty) {
        buffer.write("<keys jid='$recipientJid'>");

        for (final key in keys) {
          buffer.write("<key rid='${key.rid}'");
          if (key.kex) {
            buffer.write(" kex='true'");
          }
          buffer
            ..write('>')
            ..write(key.value)
            ..write('</key>');
        }

        buffer.write('</keys>');
      }
    }

    buffer.write('</header>');

    // Payload element (only if not empty message)
    if (!_isEmptyMessage && _payload != null) {
      buffer
        ..write('<payload>')
        ..write(_payload)
        ..write('</payload>');
    }

    buffer.write('</encrypted>');
    return buffer.toString();
  }

  /// Builds a complete message stanza with the encrypted element
  String buildMessageStanza({
    required String fromJid,
    required String toJid,
    String? messageId,
    String messageType = 'chat',
  }) {
    final buffer = StringBuffer()
      ..write('<message')
      ..write(" from='$fromJid'")
      ..write(" to='$toJid'")
      ..write(" type='$messageType'");
    if (messageId != null) {
      buffer.write(" id='$messageId'");
    }
    buffer
      ..write('>')
      ..write(buildEncryptedElement())
      ..write('</message>');
    return buffer.toString();
  }

  /// Validates the builder state before building
  void _validate() {
    if (_senderDeviceId == null) {
      throw ArgumentError('Sender device ID is required');
    }

    if (_recipientKeys.isEmpty) {
      throw ArgumentError('At least one recipient with keys is required');
    }

    // Validate that all recipients have at least one key
    for (final entry in _recipientKeys.entries) {
      if (entry.value.isEmpty) {
        throw ArgumentError('Recipient ${entry.key} has no keys');
      }
    }

    // For empty messages, payload should not be set
    if (_isEmptyMessage && _payload != null) {
      throw ArgumentError('Empty messages cannot have a payload');
    }

    // For non-empty messages, payload should be set
    if (!_isEmptyMessage && _payload == null) {
      throw ArgumentError('Non-empty messages must have a payload');
    }
  }

  /// Creates a pre-configured builder for heartbeat messages
  // ignore: prefer_constructors_over_static_methods
  static OmemoMessageBuilder heartbeat(int senderDeviceId) {
    return OmemoMessageBuilder()
        .withSenderDeviceId(senderDeviceId)
        .asEmptyMessage();
  }

  /// Creates a pre-configured builder for key exchange messages
  // ignore: prefer_constructors_over_static_methods
  static OmemoMessageBuilder keyExchange(int senderDeviceId) {
    return OmemoMessageBuilder().withSenderDeviceId(senderDeviceId);
  }

  /// Creates a pre-configured builder for regular messages
  // ignore: prefer_constructors_over_static_methods
  static OmemoMessageBuilder regular(int senderDeviceId, String payload) {
    return OmemoMessageBuilder()
        .withSenderDeviceId(senderDeviceId)
        .withPayload(payload);
  }
}

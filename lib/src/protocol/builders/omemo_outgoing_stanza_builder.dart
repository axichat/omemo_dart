import 'package:omemo_dart/src/protocol/sce/envelope_builder.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';

/// Builder for constructing OmemoOutgoingStanza instances with validation.
class OmemoOutgoingStanzaBuilder {
  List<String>? _recipientJids;
  String? _payload;
  String? _senderJid;
  bool _isGroupChat = false;

  /// Sets the recipient JIDs for the stanza.
  void withRecipients(List<String> recipientJids) {
    _recipientJids = recipientJids;
  }

  /// Adds a single recipient JID to the stanza.
  void addRecipient(String recipientJid) {
    _recipientJids ??= [];
    _recipientJids!.add(recipientJid);
  }

  /// Sets the sender's JID for SCE envelope
  void withSender(String senderJid) {
    _senderJid = senderJid;
  }

  /// Marks this as a group chat message (requires 'to' elements in SCE envelope)
  void asGroupChat() {
    _isGroupChat = true;
  }

  /// Sets the payload for the stanza.
  void withPayload(String? payload) {
    _payload = payload;
  }

  /// Creates an SCE envelope from the provided content and wraps it as payload
  void withSceEnvelope({
    required String content,
    String? customPadding,
    String? timestamp,
  }) {
    final builder = SceEnvelopeBuilder().withContent(content);

    if (customPadding != null) {
      builder.withRandomPadding(customPadding);
    }

    if (_senderJid != null) {
      builder.withFrom(_senderJid!);
    }

    if (_isGroupChat && _recipientJids != null && _recipientJids!.isNotEmpty) {
      builder.withTo(_recipientJids!.first).asGroupChatMessage();
    }

    if (timestamp != null) {
      builder.withTimestamp(timestamp);
    }

    final envelope = builder.build();
    _payload = envelope.toXml();
  }

  /// Builds and validates the OmemoOutgoingStanza.
  OmemoOutgoingStanza build() {
    if (_recipientJids == null || _recipientJids!.isEmpty) {
      throw ArgumentError('At least one recipient JID is required');
    }

    for (final jid in _recipientJids!) {
      if (jid.trim().isEmpty) {
        throw ArgumentError('Recipient JID cannot be empty');
      }
    }

    return OmemoOutgoingStanza(_recipientJids!, _payload);
  }
}

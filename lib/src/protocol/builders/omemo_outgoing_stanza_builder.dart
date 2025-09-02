import 'package:omemo_dart/src/protocol/stanza/stanza.dart';

/// Builder for constructing OmemoOutgoingStanza instances with validation.
class OmemoOutgoingStanzaBuilder {
  List<String>? _recipientJids;
  String? _payload;

  /// Sets the recipient JIDs for the stanza.
  OmemoOutgoingStanzaBuilder withRecipients(List<String> recipientJids) {
    _recipientJids = recipientJids;
    return this;
  }

  /// Adds a single recipient JID to the stanza.
  OmemoOutgoingStanzaBuilder addRecipient(String recipientJid) {
    _recipientJids ??= [];
    _recipientJids!.add(recipientJid);
    return this;
  }

  /// Sets the payload for the stanza.
  OmemoOutgoingStanzaBuilder withPayload(String? payload) {
    _payload = payload;
    return this;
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

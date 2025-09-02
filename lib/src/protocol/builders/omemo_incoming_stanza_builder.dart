import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';

/// Builder for constructing OmemoIncomingStanza instances with validation.
class OmemoIncomingStanzaBuilder {
  String? _bareSenderJid;
  int? _senderDeviceId;
  List<EncryptedKey>? _keys;
  String? _payload;
  bool _isCatchup = false;

  /// Sets the bare sender JID for the stanza.
  OmemoIncomingStanzaBuilder withSender(String bareSenderJid) {
    _bareSenderJid = bareSenderJid;
    return this;
  }

  /// Sets the sender device ID for the stanza.
  OmemoIncomingStanzaBuilder withDeviceId(int senderDeviceId) {
    _senderDeviceId = senderDeviceId;
    return this;
  }

  /// Sets the encrypted keys for the stanza.
  OmemoIncomingStanzaBuilder withKeys(List<EncryptedKey> keys) {
    _keys = keys;
    return this;
  }

  /// Adds a single encrypted key to the stanza.
  OmemoIncomingStanzaBuilder addKey(EncryptedKey key) {
    _keys ??= [];
    _keys!.add(key);
    return this;
  }

  /// Sets the payload for the stanza.
  OmemoIncomingStanzaBuilder withPayload(String? payload) {
    _payload = payload;
    return this;
  }

  /// Marks the stanza as a catchup message.
  OmemoIncomingStanzaBuilder asCatchup([bool isCatchup = true]) {
    _isCatchup = isCatchup;
    return this;
  }

  /// Builds and validates the OmemoIncomingStanza.
  OmemoIncomingStanza build() {
    if (_bareSenderJid == null || _bareSenderJid!.trim().isEmpty) {
      throw ArgumentError('Bare sender JID is required and cannot be empty');
    }

    if (_senderDeviceId == null || _senderDeviceId! < 0) {
      throw ArgumentError('Valid sender device ID is required');
    }

    if (_keys == null) {
      throw ArgumentError('Keys list is required (can be empty)');
    }

    return OmemoIncomingStanza(
      _bareSenderJid!,
      _senderDeviceId!,
      _keys!,
      _payload,
      _isCatchup,
    );
  }
}

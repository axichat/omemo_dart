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
  void withSender(String bareSenderJid) {
    _bareSenderJid = bareSenderJid;
  }

  /// Sets the sender device ID for the stanza.
  void withDeviceId(int senderDeviceId) {
    _senderDeviceId = senderDeviceId;
  }

  /// Sets the encrypted keys for the stanza.
  void withKeys(List<EncryptedKey> keys) {
    _keys = keys;
  }

  /// Adds a single encrypted key to the stanza.
  void addKey(EncryptedKey key) {
    _keys ??= [];
    _keys!.add(key);
  }

  /// Sets the payload for the stanza.
  void withPayload(String? payload) {
    _payload = payload;
  }

  /// Marks the stanza as a catchup message.
  void asCatchup([bool isCatchup = true]) {
    _isCatchup = isCatchup;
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

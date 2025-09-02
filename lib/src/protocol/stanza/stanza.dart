import 'package:meta/meta.dart';
import 'package:omemo_dart/src/protocol/stanza/encrypted_key.dart';

/// Describes a stanza that was received by the underlying XMPP library.
@immutable
class OmemoIncomingStanza {
  const OmemoIncomingStanza(
    this.bareSenderJid,
    this.senderDeviceId,
    this.keys,
    this.payload,
    this.isCatchup,
  );

  /// The bare JID of the sender of the stanza.
  final String bareSenderJid;

  /// The device ID of the sender.
  final int senderDeviceId;

  /// The included encrypted keys for our own JID
  final List<EncryptedKey> keys;

  /// The string payload included in the <encrypted /> element.
  final String? payload;

  /// Flag indicating whether the message was received due to a catchup.
  final bool isCatchup;

  /// Creates a copy of this stanza with optionally modified fields.
  OmemoIncomingStanza copyWith({
    String? bareSenderJid,
    int? senderDeviceId,
    List<EncryptedKey>? keys,
    String? payload,
    bool? isCatchup,
  }) {
    return OmemoIncomingStanza(
      bareSenderJid ?? this.bareSenderJid,
      senderDeviceId ?? this.senderDeviceId,
      keys ?? this.keys,
      payload ?? this.payload,
      isCatchup ?? this.isCatchup,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OmemoIncomingStanza &&
        other.bareSenderJid == bareSenderJid &&
        other.senderDeviceId == senderDeviceId &&
        _listEquals(other.keys, keys) &&
        other.payload == payload &&
        other.isCatchup == isCatchup;
  }

  @override
  int get hashCode {
    return Object.hash(
      bareSenderJid,
      senderDeviceId,
      Object.hashAll(keys),
      payload,
      isCatchup,
    );
  }

  bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Describes a stanza that is to be sent out
@immutable
class OmemoOutgoingStanza {
  const OmemoOutgoingStanza(
    this.recipientJids,
    this.payload,
  );

  /// The JIDs the stanza will be sent to.
  final List<String> recipientJids;

  /// The serialised XML data that should be encrypted.
  final String? payload;

  /// Creates a copy of this stanza with optionally modified fields.
  OmemoOutgoingStanza copyWith({
    List<String>? recipientJids,
    String? payload,
  }) {
    return OmemoOutgoingStanza(
      recipientJids ?? this.recipientJids,
      payload ?? this.payload,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OmemoOutgoingStanza &&
        _listEquals(other.recipientJids, recipientJids) &&
        other.payload == payload;
  }

  @override
  int get hashCode {
    return Object.hash(
      Object.hashAll(recipientJids),
      payload,
    );
  }

  bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

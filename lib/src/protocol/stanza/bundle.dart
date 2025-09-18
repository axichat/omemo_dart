import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:hex/hex.dart';
import 'package:omemo_dart/src/models/keys.dart';

class OmemoBundle {
  const OmemoBundle(
    this.jid,
    this.id,
    this.spkEncoded,
    this.spkId,
    this.spkSignatureEncoded,
    this.ikEncoded,
    this.opksEncoded,
    this.label,
  );

  /// The bare Jid the Bundle belongs to
  final String jid;

  /// The device Id
  final int id;

  /// The SPK but base64 encoded
  final String spkEncoded;
  final int spkId;

  /// The SPK signature but base64 encoded
  final String spkSignatureEncoded;

  /// The IK but base64 encoded
  final String ikEncoded;

  /// The mapping of a OPK's id to the base64 encoded data
  final Map<int, String> opksEncoded;

  final String? label;

  Map<String, dynamic> toSerializable() => {
        'jid': jid,
        'id': id,
        'spk': spkEncoded,
        'spkId': spkId,
        'spkSignature': spkSignatureEncoded,
        'ik': ikEncoded,
        'opks': opksEncoded.map(
          (key, value) => MapEntry(key.toString(), value),
        ),
        'label': label,
      };

  static OmemoBundle fromSerializable(Map<String, dynamic> json) {
    return OmemoBundle(
      json['jid'] as String,
      json['id'] as int,
      json['spk'] as String,
      json['spkId'] as int,
      json['spkSignature'] as String,
      json['ik'] as String,
      (json['opks'] as Map<String, dynamic>).map(
        (key, value) => MapEntry(int.parse(key), value as String),
      ),
      json['label'] as String?,
    );
  }

  OmemoPublicKey get spk {
    final data = base64Decode(spkEncoded);
    return OmemoPublicKey.fromBytes(data, KeyPairType.x25519);
  }

  OmemoPublicKey get ik {
    final data = base64Decode(ikEncoded);
    return OmemoPublicKey.fromBytes(data, KeyPairType.ed25519);
  }

  OmemoPublicKey getOpk(int id) {
    final data = base64Decode(opksEncoded[id]!);
    return OmemoPublicKey.fromBytes(data, KeyPairType.x25519);
  }

  List<int> get spkSignature => base64Decode(spkSignatureEncoded);

  /// Calculates the fingerprint of the bundle (See
  /// https://xmpp.org/extensions/xep-0384.html#security § 2).
  Future<String> getFingerprint() async {
    return HEX.encode(await ik.getBytes());
  }
}

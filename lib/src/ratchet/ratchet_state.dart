import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:omemo_dart/src/models/keys.dart';

/// Immutable state for a double ratchet session.
@immutable
class RatchetState {
  const RatchetState({
    required this.dhs,
    required this.dhr,
    required this.rk,
    required this.cks,
    required this.ckr,
    required this.ns,
    required this.nr,
    required this.pn,
    required this.ik,
    required this.sessionAd,
    required this.acknowledged,
    required this.kex,
  });

  /// Sending DH keypair
  final OmemoKeyPair dhs;

  /// Receiving Public key
  final OmemoPublicKey? dhr;

  /// 32 byte Root Key
  final List<int> rk;

  /// Sending and receiving Chain Keys
  final List<int>? cks;
  final List<int>? ckr;

  /// Sending and receiving message numbers
  final int ns;
  final int nr;

  /// Previous sending chain number
  final int pn;

  /// The IK public key from the chat partner.
  final OmemoPublicKey ik;

  /// Associated data for this ratchet.
  final List<int> sessionAd;

  /// Indicates whether we received an empty OMEMO message.
  final bool acknowledged;

  /// The key exchange data used for initiating the session.
  final KeyExchangeData kex;

  /// Creates a copy of this state with updated values.
  RatchetState copyWith({
    OmemoKeyPair? dhs,
    OmemoPublicKey? dhr,
    List<int>? rk,
    List<int>? cks,
    List<int>? ckr,
    int? ns,
    int? nr,
    int? pn,
    OmemoPublicKey? ik,
    List<int>? sessionAd,
    bool? acknowledged,
    KeyExchangeData? kex,
  }) {
    return RatchetState(
      dhs: dhs ?? this.dhs,
      dhr: dhr ?? this.dhr,
      rk: rk != null ? List.from(rk) : List.from(this.rk),
      cks: cks != null
          ? List.from(cks)
          : (this.cks != null ? List.from(this.cks!) : null),
      ckr: ckr != null
          ? List.from(ckr)
          : (this.ckr != null ? List.from(this.ckr!) : null),
      ns: ns ?? this.ns,
      nr: nr ?? this.nr,
      pn: pn ?? this.pn,
      ik: ik ?? this.ik,
      sessionAd:
          sessionAd != null ? List.from(sessionAd) : List.from(this.sessionAd),
      acknowledged: acknowledged ?? this.acknowledged,
      kex: kex ?? this.kex,
    );
  }

  Future<Map<String, dynamic>> toSerializable() async => {
        'dhs': await dhs.toSerializable(),
        'dhr': dhr != null ? await dhr!.toSerializable() : null,
        'rk': base64Encode(rk),
        'cks': cks != null ? base64Encode(cks!) : null,
        'ckr': ckr != null ? base64Encode(ckr!) : null,
        'ns': ns,
        'nr': nr,
        'pn': pn,
        'ik': await ik.toSerializable(),
        'sessionAd': base64Encode(sessionAd),
        'acknowledged': acknowledged,
        'kex': await kex.toSerializable(),
      };

  static Future<RatchetState> fromSerializable(
    Map<String, dynamic> json,
  ) async {
    final dhrJson = json['dhr'];

    return RatchetState(
      dhs: await OmemoKeyPair.fromSerializable(
        Map<String, dynamic>.from(json['dhs'] as Map),
      ),
      dhr: dhrJson != null
          ? OmemoPublicKey.fromSerializable(
              Map<String, dynamic>.from(dhrJson as Map),
            )
          : null,
      rk: base64Decode(json['rk'] as String),
      cks: json['cks'] != null ? base64Decode(json['cks'] as String) : null,
      ckr: json['ckr'] != null ? base64Decode(json['ckr'] as String) : null,
      ns: json['ns'] as int,
      nr: json['nr'] as int,
      pn: json['pn'] as int,
      ik: OmemoPublicKey.fromSerializable(
        Map<String, dynamic>.from(json['ik'] as Map),
      ),
      sessionAd: base64Decode(json['sessionAd'] as String),
      acknowledged: json['acknowledged'] as bool,
      kex: await KeyExchangeData.fromSerializable(
        Map<String, dynamic>.from(json['kex'] as Map),
      ),
    );
  }
}

/// Key exchange data for ratchet initialization.
@immutable
class KeyExchangeData {
  const KeyExchangeData(
    this.pkId,
    this.spkId,
    this.ik,
    this.ek,
  );

  /// The id of the used OPK.
  final int pkId;

  /// The id of the used SPK.
  final int spkId;

  /// The ephemeral key used during key exchange.
  final OmemoPublicKey ek;

  /// The identity key used in the key exchange.
  final OmemoPublicKey ik;

  Future<Map<String, dynamic>> toSerializable() async => {
        'pkId': pkId,
        'spkId': spkId,
        'ik': await ik.toSerializable(),
        'ek': await ek.toSerializable(),
      };

  static Future<KeyExchangeData> fromSerializable(
    Map<String, dynamic> json,
  ) async {
    return KeyExchangeData(
      json['pkId'] as int,
      json['spkId'] as int,
      OmemoPublicKey.fromSerializable(
        Map<String, dynamic>.from(json['ik'] as Map),
      ),
      OmemoPublicKey.fromSerializable(
        Map<String, dynamic>.from(json['ek'] as Map),
      ),
    );
  }
}

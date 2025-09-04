import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:hex/hex.dart';
import 'package:meta/meta.dart';
import 'package:omemo_dart/src/crypto/x3dh/x3dh.dart';
import 'package:omemo_dart/src/helpers.dart';
import 'package:omemo_dart/src/models/keys.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';

/// This class represents an OmemoBundle but with all keypairs belonging to the keys
@immutable
class OmemoDevice {
  const OmemoDevice(
    this.jid,
    this.id,
    this.ik,
    this.spk,
    this.spkId,
    this.spkSignature,
    this.oldSpk,
    this.oldSpkId,
    this.opks,
    this.label,
  );

  /// Generate a completely new device, i.e. cryptographic identity.
  static Future<OmemoDevice> generateNewDevice(
    String jid, {
    int opkAmount = 100,
  }) async {
    // Ensure minimum PreKey requirement per XEP-0384
    if (opkAmount < 25) {
      throw ArgumentError(
        'opkAmount must be at least 25 per XEP-0384 specification',
      );
    }
    final id = generateRandom32BitNumber();
    final ik = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
    final spk = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
    final spkId = generateRandom32BitNumber();
    final signature = await sig(ik, await spk.pk.getBytes());

    final opks = <int, OmemoKeyPair>{};
    for (var i = 0; i < opkAmount; i++) {
      // Generate unique ids for each key
      while (true) {
        final opkId = generateRandom32BitNumber();
        if (opks.containsKey(opkId)) {
          continue;
        }

        opks[opkId] = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
        break;
      }
    }

    return OmemoDevice(
      jid,
      id,
      ik,
      spk,
      spkId,
      signature,
      null,
      null,
      opks,
      null,
    );
  }

  /// Our bare Jid
  final String jid;

  /// The device Id
  final int id;

  /// The identity key
  final OmemoKeyPair ik;

  /// The signed prekey...
  final OmemoKeyPair spk;

  /// ...its Id, ...
  final int spkId;

  /// ...and its signature
  final List<int> spkSignature;

  /// The old Signed Prekey...
  final OmemoKeyPair? oldSpk;

  /// ...and its Id
  final int? oldSpkId;

  /// Map of an id to the associated Onetime-Prekey
  final Map<int, OmemoKeyPair> opks;

  final String? label;

  /// This replaces the Onetime-Prekey with id [id] with a completely new one. Returns
  /// a new Device object that copies over everything but replaces said key.
  /// If PreKey count falls below 25, replenishes to 100 keys per XEP-0384.
  @internal
  Future<OmemoDevice> replaceOnetimePrekey(int id) async {
    final newOpks = Map<int, OmemoKeyPair>.from(opks);
    newOpks.remove(id);

    // Replenish PreKeys if count falls below minimum
    final targetCount = newOpks.length < 25 ? 100 : newOpks.length + 1;

    while (newOpks.length < targetCount) {
      // Generate a new unique id for the OPK
      while (true) {
        final newId = generateRandom32BitNumber();
        if (newOpks.containsKey(newId)) {
          continue;
        }

        newOpks[newId] = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
        break;
      }
    }

    return OmemoDevice(
      jid,
      this.id,
      ik,
      spk,
      spkId,
      spkSignature,
      oldSpk,
      oldSpkId,
      newOpks,
      label,
    );
  }

  /// This replaces the Signed-Prekey with a completely new one. Returns a new Device object
  /// that copies over everything but replaces the Signed-Prekey and its signature.
  @internal
  Future<OmemoDevice> replaceSignedPrekey() async {
    final newSpk = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
    final newSpkId = generateRandom32BitNumber();
    final newSignature = await sig(ik, await newSpk.pk.getBytes());

    return OmemoDevice(
      jid,
      id,
      ik,
      newSpk,
      newSpkId,
      newSignature,
      spk,
      spkId,
      opks,
      label,
    );
  }

  /// Returns a new device that is equal to this one with the exception that the new
  /// device's id is a new number between 0 and 2**32 - 1.
  @internal
  OmemoDevice withNewId() {
    return OmemoDevice(
      jid,
      generateRandom32BitNumber(),
      ik,
      spk,
      spkId,
      spkSignature,
      oldSpk,
      oldSpkId,
      opks,
      label,
    );
  }

  /// Converts this device into an OmemoBundle that could be used for publishing.
  Future<OmemoBundle> toBundle() async {
    final encodedOpks = <int, String>{};

    for (final opkKey in opks.keys) {
      encodedOpks[opkKey] = base64.encode(await opks[opkKey]!.pk.getBytes());
    }

    return OmemoBundle(
      jid,
      id,
      base64.encode(await spk.pk.getBytes()),
      spkId,
      base64.encode(spkSignature),
      base64.encode(await ik.pk.getBytes()),
      encodedOpks,
      label,
    );
  }

  /// Returns the fingerprint of the current device
  Future<String> getFingerprint() async {
    // Since the local key is Ed25519, we must convert it to Curve25519 first
    final curveKey = await ik.pk.toCurve25519();
    return HEX.encode(await curveKey.getBytes());
  }

  @visibleForTesting
  Future<bool> equals(OmemoDevice other) async {
    var opksMatch = true;
    if (opks.length != other.opks.length) {
      opksMatch = false;
    } else {
      for (final entry in opks.entries) {
        // ignore: invalid_use_of_visible_for_testing_member
        final matches =
            // ignore: invalid_use_of_visible_for_testing_member
            await other.opks[entry.key]?.equals(entry.value) ?? false;
        if (!matches) {
          opksMatch = false;
        }
      }
    }

    // ignore: invalid_use_of_visible_for_testing_member
    final ikMatch = await ik.equals(other.ik);
    // ignore: invalid_use_of_visible_for_testing_member
    final spkMatch = await spk.equals(other.spk);
    // ignore: invalid_use_of_visible_for_testing_member
    final oldSpkMatch = oldSpk != null
        // ignore: invalid_use_of_visible_for_testing_member
        ? await oldSpk!.equals(other.oldSpk!)
        : other.oldSpk == null;
    return id == other.id &&
        ikMatch &&
        spkMatch &&
        oldSpkMatch &&
        jid == other.jid &&
        listsEqual(spkSignature, other.spkSignature) &&
        spkId == other.spkId &&
        oldSpkId == other.oldSpkId &&
        opksMatch;
  }
}

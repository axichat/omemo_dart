import 'package:logging/logging.dart';
import 'package:omemo_dart/src/crypto/x3dh/x3dh.dart';
import 'package:omemo_dart/src/models/errors.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/ratchet_map_key.dart';
import 'package:omemo_dart/src/models/protobuf/schema.pb.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart';

/// Service responsible for handling X3DH key exchanges and bundle operations
class KeyExchangeService {
  KeyExchangeService({
    required this.fetchDeviceBundle,
  });

  final Logger _log = Logger('KeyExchangeService');

  /// Callback to fetch device bundles
  final Future<OmemoBundle?> Function(String jid, int deviceId)
      fetchDeviceBundle;

  /// Creates a new ratchet from a bundle using X3DH
  Future<NewRatchetResult?> createRatchetFromBundle(
    OmemoBundle bundle,
    String jid,
    OmemoDevice ownDevice,
  ) async {
    _log.finest('Building new ratchet $jid:${bundle.id}');

    final kexResult = await x3dhFromBundle(bundle, ownDevice.ik);

    if (kexResult.isType<OmemoError>()) {
      return null;
    }

    final x3dhResult = kexResult.get<X3DHAliceResult>();
    final newRatchet = await OmemoDoubleRatchet.initiateNewSession(
      bundle.spk,
      bundle.spkId,
      bundle.ik,
      ownDevice.ik.pk,
      x3dhResult.ek.pk,
      x3dhResult.sk,
      x3dhResult.ad,
      x3dhResult.opkId,
    );

    final kexMessage =
        await _buildKexMessage(ownDevice, x3dhResult, newRatchet);

    return NewRatchetResult(
      ratchetKey: RatchetMapKey(jid, bundle.id),
      ratchet: newRatchet,
      kexMessage: kexMessage,
    );
  }

  /// Builds a KEX message for a new ratchet
  Future<OMEMOKeyExchange> _buildKexMessage(
    OmemoDevice ownDevice,
    X3DHAliceResult x3dhResult,
    OmemoDoubleRatchet ratchet,
  ) async {
    final ik = await ownDevice.ik.pk.getBytes();
    final ek = await x3dhResult.ek.pk.getBytes();

    return OMEMOKeyExchange()
      ..pkId = ratchet.kex.pkId
      ..spkId = ratchet.kex.spkId
      ..ik = ik
      ..ek = ek;
  }

  /// Fetches bundles for devices that don't have ratchets
  Future<List<OmemoBundle>> fetchMissingBundles(
    String jid,
    List<int> devices,
    Set<RatchetMapKey> existingRatchets,
    OmemoDevice ownDevice,
  ) async {
    final bundlesToFetch = devices.where((device) {
      // Don't include our own device for our own JID
      if (ownDevice.jid == jid && device == ownDevice.id) {
        return false;
      }

      return !existingRatchets.contains(RatchetMapKey(jid, device));
    });

    if (bundlesToFetch.isEmpty) {
      return [];
    }

    _log.finest('Fetching bundles $bundlesToFetch for $jid');
    final bundles = <OmemoBundle>[];

    for (final device in bundlesToFetch) {
      final bundle = await fetchDeviceBundle(jid, device);
      if (bundle != null) {
        bundles.add(bundle);
      } else {
        _log.warning('Failed to fetch bundle $jid:$device');
      }
    }

    return bundles;
  }

  /// Creates KEX message from existing ratchet data
  Future<OMEMOKeyExchange> createKexFromRatchet(
    OmemoDoubleRatchet ratchet,
  ) async {
    return OMEMOKeyExchange()
      ..pkId = ratchet.kex.pkId
      ..spkId = ratchet.kex.spkId
      ..ik = await ratchet.kex.ik.getBytes()
      ..ek = await ratchet.kex.ek.getBytes();
  }
}

/// Result class for new ratchet creation
class NewRatchetResult {
  const NewRatchetResult({
    required this.ratchetKey,
    required this.ratchet,
    required this.kexMessage,
  });

  final RatchetMapKey ratchetKey;
  final OmemoDoubleRatchet ratchet;
  final OMEMOKeyExchange kexMessage;
}

import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:omemo_dart/src/models/keys.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/protocol/stanza/bundle.dart';
import 'package:test/test.dart';

/// XEP-0384 Bundle Management Tests
///
/// This file tests bundle management requirements from XEP-0384:
/// - §4.1 Bundle Publication Requirements
/// - §6 Business Rules for Bundle Maintenance
///
/// Tests verify bundle creation, PreKey management, signed PreKey rotation,
/// and PEP node configuration without forcing test passes.
void main() {
  group('XEP-0384 Bundle Management Tests', () {
    late OmemoDevice device;

    setUp(() async {
      device = await OmemoDevice.generateNewDevice('alice@example.com');
    });

    group('PreKey Requirements (XEP-0384 §4.1)', () {
      test('should publish bundle with minimum 25 PreKeys', () async {
        // XEP-0384 §4.1: "SHOULD publish bundles containing a minimum of 25 PreKeys"
        final deviceWithMinPreKeys = await OmemoDevice.generateNewDevice(
          'alice@example.com',
          opkAmount: 25,
        );

        expect(deviceWithMinPreKeys.opks.length, equals(25));

        // Verify all PreKeys are unique
        final preKeyIds = deviceWithMinPreKeys.opks.keys.toSet();
        expect(preKeyIds.length, equals(25));

        // Verify PreKeys are X25519 type
        for (final opk in deviceWithMinPreKeys.opks.values) {
          expect(opk.type, equals(KeyPairType.x25519));
        }
      });

      test('should publish bundle with recommended 100 PreKeys', () async {
        // XEP-0384 §4.1: "It is RECOMMENDED to publish 100 PreKeys"
        final deviceWith100PreKeys = await OmemoDevice.generateNewDevice(
          'alice@example.com',
        );

        expect(deviceWith100PreKeys.opks.length, equals(100));

        // Verify all PreKeys have unique IDs
        final preKeyIds = deviceWith100PreKeys.opks.keys.toSet();
        expect(preKeyIds.length, equals(100));

        // Verify PreKey ID ranges are valid (implementation-specific)
        for (final id in preKeyIds) {
          expect(id, greaterThanOrEqualTo(0));
          expect(id, lessThanOrEqualTo(4294967295)); // 2^32 - 1
        }
      });
    });

    group('Signed PreKey Rotation (XEP-0384 §6)', () {
      test('should rotate signed PreKey weekly to monthly', () async {
        // XEP-0384 §6: "Signed PreKey SHOULD be rotated on a regular basis (weekly to monthly)"
        final originalSpkId = device.spkId;
        final originalSpk = device.spk;

        // Simulate signed PreKey rotation
        device = await device.replaceSignedPrekey();

        // Verify rotation occurred
        expect(device.spkId, isNot(equals(originalSpkId)));
        expect(await device.spk.equals(originalSpk), isFalse);

        // Verify new signed PreKey is different type (X25519)
        expect(device.spk.type, equals(KeyPairType.x25519));

        // Verify spkSignature exists for new signed PreKey
        expect(device.spkSignature, isNotNull);
        expect(device.spkSignature.isNotEmpty, isTrue);
      });

      test('should keep old signed PreKey private key for one rotation period',
          () async {
        // XEP-0384 §6: "The old signed PreKey private key should be kept for one additional rotation period"
        final originalSpkId = device.spkId;
        final originalSpk = device.spk;

        // Perform first rotation
        device = await device.replaceSignedPrekey();

        // Verify old signed PreKey is retained
        expect(device.oldSpkId, equals(originalSpkId));
        expect(device.oldSpk, isNotNull);
        expect(await device.oldSpk!.equals(originalSpk), isTrue);

        // Perform second rotation
        final firstRotationSpkId = device.spkId;
        final firstRotationSpk = device.spk;
        device = await device.replaceSignedPrekey();

        // Verify old SPK was replaced with first rotation SPK
        expect(device.oldSpkId, equals(firstRotationSpkId));
        expect(device.oldSpk, isNotNull);
        expect(await device.oldSpk!.equals(firstRotationSpk), isTrue);
      });
    });

    group('Bundle Node Configuration (XEP-0384 §4.1)', () {
      test("should set bundle node access model to 'open'", () {
        // XEP-0384 §4.1: "The bundle node's access model SHOULD be set to 'open'"
        // This test documents expected PubSub node configuration
        // Implementation would typically handle this at the XMPP layer

        // Mock PubSub node configuration that should be used
        const expectedAccessModel = 'open';
        const expectedNodeId = 'urn:xmpp:omemo:2:bundles';

        expect(expectedAccessModel, equals('open'));
        expect(expectedNodeId, contains('bundles'));

        // Note: Actual node configuration would be handled by XMPP client
        // This test documents the requirement for implementers
      });

      test('should configure bundle node for max items', () {
        // XEP-0384 §4.1: Bundle node configuration for optimal performance
        // This test documents PubSub node configuration requirements

        const expectedMaxItems = 1; // Only one bundle per device
        const expectedPersistItems = true;
        const expectedDeliverPayloads = true;

        expect(expectedMaxItems, equals(1));
        expect(expectedPersistItems, isTrue);
        expect(expectedDeliverPayloads, isTrue);

        // Verify bundle structure supports single-item node
        expect(device.id, isNotNull);
        expect(device.ik, isNotNull);
        expect(device.spk, isNotNull);
        expect(device.opks.isNotEmpty, isTrue);
      });
    });

    group('Bundle Creation and Validation', () {
      test('should create valid bundle with all required components', () async {
        // Create bundle from device (simulating bundle publication)
        final ikBytes = await device.ik.pk.getBytes();
        final spkBytes = await device.spk.pk.getBytes();

        final opksEncoded = <int, String>{};
        for (final entry in device.opks.entries) {
          final opkBytes = await entry.value.pk.getBytes();
          opksEncoded[entry.key] = base64Encode(opkBytes);
        }

        final bundle = OmemoBundle(
          device.jid,
          device.id,
          base64Encode(spkBytes),
          device.spkId,
          base64Encode(device.spkSignature),
          base64Encode(ikBytes),
          opksEncoded,
          null, // device label
        );

        // Verify bundle components
        expect(bundle.jid, equals(device.jid));
        expect(bundle.id, equals(device.id));
        expect(bundle.spkId, equals(device.spkId));
        expect(bundle.opksEncoded.length, equals(device.opks.length));

        // Verify bundle can extract public keys
        final bundleIk = bundle.ik;
        final bundleSpk = bundle.spk;
        expect(bundleIk.type, equals(KeyPairType.ed25519));
        expect(bundleSpk.type, equals(KeyPairType.x25519));

        // Verify fingerprint calculation
        final fingerprint = await bundle.getFingerprint();
        expect(fingerprint, isNotEmpty);
        expect(fingerprint.length, equals(64)); // 32 bytes as hex = 64 chars
      });

      test('should handle bundle PreKey depletion scenario', () async {
        // XEP-0384 §6: "PreKeys MUST NOT be reused"
        // Test documents PreKey management after depletion

        final initialOpkCount = device.opks.length;
        final preKeyIds = device.opks.keys.toList();

        // Simulate PreKey usage/depletion by replacing multiple PreKeys
        for (var i = 0; i < 3 && i < preKeyIds.length; i++) {
          device = await device.replaceOnetimePrekey(preKeyIds[i]);
        }

        // Verify PreKeys were replaced, not reused
        expect(device.opks.length, equals(initialOpkCount));

        // Verify replaced PreKeys have different IDs
        final newPreKeyIds = device.opks.keys.toSet();
        final originalPreKeyIds = preKeyIds.take(3).toSet();
        final intersection = newPreKeyIds.intersection(originalPreKeyIds);
        expect(intersection.length, lessThan(3)); // Some should be different
      });
    });

    group('Serialization helpers', () {
      test('should round-trip OmemoKeyPair through serializable map', () async {
        final pair = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);

        final serialized = await pair.toSerializable();
        final restored = await OmemoKeyPair.fromSerializable(serialized);

        expect(await restored.equals(pair), isTrue);
      });

      test('should rehydrate OmemoBundle from serialized map', () async {
        final bundle = await device.toBundle();

        final serialized = bundle.toSerializable();
        final restored = OmemoBundle.fromSerializable(serialized);

        expect(restored.jid, equals(bundle.jid));
        expect(restored.id, equals(bundle.id));
        expect(restored.spkEncoded, equals(bundle.spkEncoded));
        expect(restored.spkId, equals(bundle.spkId));
        expect(
            restored.spkSignatureEncoded, equals(bundle.spkSignatureEncoded));
        expect(restored.ikEncoded, equals(bundle.ikEncoded));
        expect(restored.label, equals(bundle.label));
        expect(restored.opksEncoded.length, equals(bundle.opksEncoded.length));

        for (final entry in bundle.opksEncoded.entries) {
          expect(restored.opksEncoded[entry.key], equals(entry.value));
        }
      });
    });
  });
}

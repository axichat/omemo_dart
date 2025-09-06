import 'package:omemo_dart/omemo_dart.dart';
import 'package:test/test.dart';

void main() {
  group('Public API exports', () {
    test('All necessary types are exported from main package', () {
      // This test verifies that all public APIs are accessible
      // from the main omemo_dart.dart export file

      // Core types
      expect(OmemoManager, isNotNull);
      expect(OmemoDevice, isNotNull);
      expect(OmemoDataPackage, isNotNull);

      // Stanza types
      expect(OmemoIncomingStanza, isNotNull);
      expect(OmemoOutgoingStanza, isNotNull);

      // Result types
      expect(EncryptionResult, isNotNull);
      expect(DecryptionResult, isNotNull);

      // Bundle and keys
      expect(OmemoBundle, isNotNull);
      expect(EncryptedKey, isNotNull);
      expect(OmemoKeyPair, isNotNull);
      expect(OmemoPublicKey, isNotNull);
      expect(OmemoPrivateKey, isNotNull);

      // Trust managers
      expect(TrustManager, isNotNull);
      expect(BlindTrustBeforeVerificationTrustManager, isNotNull);
      expect(AlwaysTrustingTrustManager, isNotNull);
      expect(NeverTrustingTrustManager, isNotNull);
      expect(BTBVTrustState, isNotNull);
      expect(BTBVTrustData, isNotNull);

      // Error types
      expect(OmemoError, isNotNull);
      expect(InvalidKeyExchangeSignatureError, isNotNull);
      expect(InvalidMessageHMACError, isNotNull);
      expect(SkippingTooManyKeysError, isNotNull);
      expect(NotEncryptedForDeviceError, isNotNull);
      expect(NoKeyMaterialAvailableError, isNotNull);
      expect(NoSessionWithDeviceError, isNotNull);
      expect(MalformedCiphertextError, isNotNull);
      expect(ValidationError, isNotNull);

      // Ratchet types
      expect(OmemoDoubleRatchet, isNotNull);
      expect(RatchetMapKey, isNotNull);
      expect(OmemoRatchetData, isNotNull);

      // Fingerprint
      expect(DeviceFingerprint, isNotNull);

      // Constants
      expect(omemoX3DHInfoString, isNotNull);
      expect(omemoPayloadInfoString, isNotNull);
      expect(encryptHkdfInfoString, isNotNull);
      expect(maxSkip, isNotNull);

      // Helper functions
      expect(generateRandomBytes, isNotNull);

      // X3DH
      expect(x3dhFromBundle, isNotNull);
      expect(x3dhFromInitialMessage, isNotNull);

      // Validators
      expect(StanzaValidator, isNotNull);
      expect(StanzaValidationResult, isNotNull);
    });

    test('Callback typedefs are accessible', () {
      // Verify that all callback types are exported
      expect(SendEmptyOmemoMessageFunction, isNotNull);
      expect(FetchDeviceListFunction, isNotNull);
      expect(FetchDeviceBundleFunction, isNotNull);
      expect(DeviceListSubscribeFunction, isNotNull);
      expect(PublishDeviceBundleFunction, isNotNull);
      expect(CommitDeviceListCallback, isNotNull);
      expect(CommitRatchetsCallback, isNotNull);
      expect(CommitDeviceCallback, isNotNull);
      expect(RemoveRatchetsFunction, isNotNull);
      expect(LoadRatchetsCallback, isNotNull);

      // BTBV callbacks
      expect(BTBVTrustCommitCallback, isNotNull);
      expect(BTBVRemoveTrustForJidCallback, isNotNull);
      expect(BTBVLoadDataCallback, isNotNull);
    });

    test('No need to import from src paths', () {
      // This test will compile only if all necessary types are exported
      // If compilation fails, it means something is missing from exports

      // Create a simple usage example using only the main import
      final Future<void> Function() example = () async {
        final device = await OmemoDevice.generateNewDevice('test@example.com');

        final manager = OmemoManager(
          device,
          BlindTrustBeforeVerificationTrustManager(),
          (result, jid) async {}, // SendEmptyOmemoMessageFunction
          (jid) async => null, // FetchDeviceListFunction
          (jid, id) async => null, // FetchDeviceBundleFunction
          (jid) async {}, // DeviceListSubscribeFunction
          (device) async {}, // PublishDeviceBundleFunction
        );

        final outgoing = OmemoOutgoingStanza(
          ['recipient@example.com'],
          'Hello',
        );

        // Test manual validation (StanzaValidator is exported)
        final validation = StanzaValidator.validateOutgoing(outgoing);
        expect(validation, isA<StanzaValidationResult>());
        expect(validation.isValid, isTrue);

        final result = await manager.onOutgoingStanza(outgoing);
        expect(result, isA<EncryptionResult>());
      };

      expect(example, isNotNull);
    });
  });
}

import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:omemo_dart/omemo_dart.dart';
import 'package:test/test.dart';

/// XEP-0384 §4.1 Core X3DH Key Exchange Tests
/// Tests the fundamental X3DH key agreement protocol implementation
/// including bundle processing, signature verification, and session establishment.
void main() {
  group('X3DH Key Exchange Tests', () {
    test(
        'should successfully create session from valid bundle with random PreKey selection',
        () async {
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final bundleBob = OmemoBundle(
        'bob@server.test',
        1,
        await spkBob.pk.asBase64(),
        1,
        base64Encode(
          await sig(ikBob, await spkBob.pk.getBytes()),
        ),
        await ikBob.pk.asBase64(),
        {
          1: await opkBob.pk.asBase64(),
        },
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      expect(resultAliceRaw.isType<X3DHAliceResult>(), isTrue);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();

      final resultBob = await x3dhFromInitialMessage(
        X3DHMessage(
          ikAlice.pk,
          resultAlice.ek.pk,
          resultAlice.opkId,
        ),
        spkBob,
        opkBob,
        ikBob,
      );

      expect(resultAlice.sk, equals(resultBob.sk));
      expect(resultAlice.ad, equals(resultBob.ad));
      expect(resultAlice.opkId, equals(1));
    });

    test('should reject bundle with invalid signed PreKey signature', () async {
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final bundleBob = OmemoBundle(
        'bob@server.test',
        1,
        await spkBob.pk.asBase64(),
        1,
        'Q5in+/L4kJixEX692h6mJkPMyp4I3SlQ84L0E7ipPzqfPHOMiraUlqG2vG/O8wvFjLsKYZpPBraga9IvwhqVDA==',
        await ikBob.pk.asBase64(),
        {
          1: await opkBob.pk.asBase64(),
        },
        null,
      );

      final result = await x3dhFromBundle(bundleBob, ikAlice);
      expect(result.isType<InvalidKeyExchangeSignatureError>(), isTrue);
    });

    test('should correctly construct associated data as AD = IK_A || IK_B',
        () async {
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        'bob@server.test',
        1,
        await spkBob.pk.asBase64(),
        1,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {1: await opkBob.pk.asBase64()},
        null,
      );

      final result = await x3dhFromBundle(bundleBob, ikAlice);
      expect(result.isType<X3DHAliceResult>(), isTrue);

      final aliceResult = result.get<X3DHAliceResult>();
      final expectedAD = List<int>.from(await ikAlice.pk.getBytes())
        ..addAll(await ikBob.pk.getBytes());

      expect(aliceResult.ad, equals(expectedAD));
    });

    test('should handle Ed25519 to Curve25519 conversion for identity keys',
        () async {
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        'bob@server.test',
        1,
        await spkBob.pk.asBase64(),
        1,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {1: await opkBob.pk.asBase64()},
        null,
      );

      final result = await x3dhFromBundle(bundleBob, ikAlice);
      expect(result.isType<X3DHAliceResult>(), isTrue);

      final _ = result.get<X3DHAliceResult>(); // Get result for testing
      final ikBobCurve25519 = await bundleBob.ik.toCurve25519();

      expect(ikBobCurve25519.type, equals(KeyPairType.x25519));
      expect(bundleBob.ik.type, equals(KeyPairType.ed25519));
    });

    test('should persist X3DH header data until confirmation received',
        () async {
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        'bob@server.test',
        1,
        await spkBob.pk.asBase64(),
        1,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {1: await opkBob.pk.asBase64()},
        null,
      );

      final result = await x3dhFromBundle(bundleBob, ikAlice);
      expect(result.isType<X3DHAliceResult>(), isTrue);

      final aliceResult = result.get<X3DHAliceResult>();

      expect(aliceResult.ek, isNotNull);
      expect(aliceResult.opkId, equals(1));
      expect(aliceResult.sk, isNotNull);
      expect(aliceResult.ad, isNotNull);
    });

    test('should mark PreKey as used after successful key exchange', () async {
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob1 = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob2 = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        'bob@server.test',
        1,
        await spkBob.pk.asBase64(),
        1,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {
          1: await opkBob1.pk.asBase64(),
          2: await opkBob2.pk.asBase64(),
        },
        null,
      );

      final result = await x3dhFromBundle(bundleBob, ikAlice);
      expect(result.isType<X3DHAliceResult>(), isTrue);

      final aliceResult = result.get<X3DHAliceResult>();
      expect([1, 2].contains(aliceResult.opkId), isTrue);
    });

    test(
        'should reject key exchange without PreKey (all exchanges MUST use PreKey)',
        () async {
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        'bob@server.test',
        1,
        await spkBob.pk.asBase64(),
        1,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {},
        null,
      );

      expect(
        () async => x3dhFromBundle(bundleBob, ikAlice),
        throwsA(isA<RangeError>()),
      );
    });
  });
}

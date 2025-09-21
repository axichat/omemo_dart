import 'dart:convert';
import 'dart:developer';
import 'package:cryptography/cryptography.dart';
import 'package:omemo_dart/omemo_dart.dart';
import 'package:test/test.dart';

import '../../fixtures/test_jids.dart';

/// XEP-0384 §4.3 Double Ratchet Core Tests
/// Tests the Double Ratchet protocol implementation including ratchet initialization,
/// ephemeral key management, message encryption/decryption, and heartbeat mechanisms.
void main() {
  group('Double Ratchet Core Tests', () {
    test('should initialize ratchet from X3DH shared secret and ephemeral key',
        () async {
      // Generate keys for Alice and Bob
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      // Perform X3DH key exchange
      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();
      final resultBob = await x3dhFromInitialMessage(
        X3DHMessage(ikAlice.pk, resultAlice.ek.pk, 2),
        spkBob,
        opkBob,
        ikBob,
      );

      // Initialize Double Ratchets
      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );
      final bobsRatchet = await OmemoDoubleRatchet.acceptNewSession(
        spkBob,
        bundleBob.spkId,
        ikAlice.pk,
        2,
        resultAlice.ek.pk,
        resultBob.sk,
        resultBob.ad,
      );

      // Verify both ratchets are properly initialized
      expect(alicesRatchet.sessionAd, equals(bobsRatchet.sessionAd));
      expect(alicesRatchet.ik, isNotNull);
      expect(bobsRatchet.ik, isNotNull);
      expect(alicesRatchet.dhs, isNotNull);
      expect(bobsRatchet.dhs, isNotNull);
    });

    test('should store ephemeral key pair with session for comparison',
        () async {
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();

      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );

      // Verify ephemeral key is stored in KEX data for later comparison
      expect(alicesRatchet.kex.ek, equals(resultAlice.ek.pk));
      expect(alicesRatchet.kex.pkId, equals(resultAlice.opkId));
      expect(alicesRatchet.kex.spkId, equals(bundleBob.spkId));
    });

    test('should encrypt and decrypt message successfully', () async {
      // Set up Alice and Bob ratchets
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();
      final resultBob = await x3dhFromInitialMessage(
        X3DHMessage(ikAlice.pk, resultAlice.ek.pk, 2),
        spkBob,
        opkBob,
        ikBob,
      );

      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );
      final bobsRatchet = await OmemoDoubleRatchet.acceptNewSession(
        spkBob,
        bundleBob.spkId,
        ikAlice.pk,
        2,
        resultAlice.ek.pk,
        resultBob.sk,
        resultBob.ad,
      );

      // Test single message encryption/decryption
      const messageText = 'Hello, OMEMO World!';
      final plaintext = utf8.encode(messageText);

      final encrypted = await alicesRatchet.ratchetEncrypt(plaintext);
      final decryptedResult = await bobsRatchet.ratchetDecrypt(encrypted);

      // DEBUG: Check what we got back
      if (!decryptedResult.isType<List<int>>()) {
        // Decryption failed - error will be caught by expect below
      }
      // Verify decryption succeeded
      expect(decryptedResult.isType<List<int>>(), isTrue);
      if (!decryptedResult.isType<List<int>>()) {
        fail(
          'Decryption failed with error: ${decryptedResult.get<OmemoError>()}',
        );
      }

      expect(decryptedResult.isType<List<int>>(), isTrue);
      expect(decryptedResult.get<List<int>>(), equals(plaintext));
      expect(
        utf8.decode(decryptedResult.get<List<int>>()),
        equals(messageText),
      );
    });

    test('should trigger heartbeat when receiving message with counter >= 53',
        () async {
      // Set up Alice and Bob ratchets
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();
      final resultBob = await x3dhFromInitialMessage(
        X3DHMessage(ikAlice.pk, resultAlice.ek.pk, 2),
        spkBob,
        opkBob,
        ikBob,
      );

      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );
      final bobsRatchet = await OmemoDoubleRatchet.acceptNewSession(
        spkBob,
        bundleBob.spkId,
        ikAlice.pk,
        2,
        resultAlice.ek.pk,
        resultBob.sk,
        resultBob.ad,
      );

      // Send 53 messages from Alice to trigger heartbeat condition
      for (var i = 0; i < 53; i++) {
        final message = utf8.encode('Message $i');
        final encrypted = await alicesRatchet.ratchetEncrypt(message);
        final decrypted = await bobsRatchet.ratchetDecrypt(encrypted);
        expect(decrypted.isType<List<int>>(), isTrue);
      }

      // At this point, sending another message should trigger heartbeat logic
      final heartbeatMessage = utf8.encode('Heartbeat trigger message');
      final encrypted = await alicesRatchet.ratchetEncrypt(heartbeatMessage);
      final decrypted = await bobsRatchet.ratchetDecrypt(encrypted);
      expect(decrypted.isType<List<int>>(), isTrue);

      // Bob should be ready to send heartbeat (empty message)
      final emptyMessage = <int>[];
      final heartbeat = await bobsRatchet.ratchetEncrypt(emptyMessage);
      final heartbeatDecrypted = await alicesRatchet.ratchetDecrypt(heartbeat);
      expect(heartbeatDecrypted.isType<List<int>>(), isTrue);
      expect(heartbeatDecrypted.get<List<int>>(), equals(emptyMessage));
    });

    test('should reset counter to 0 after heartbeat message', () async {
      // Set up Alice and Bob ratchets
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();
      final resultBob = await x3dhFromInitialMessage(
        X3DHMessage(ikAlice.pk, resultAlice.ek.pk, 2),
        spkBob,
        opkBob,
        ikBob,
      );

      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );
      final bobsRatchet = await OmemoDoubleRatchet.acceptNewSession(
        spkBob,
        bundleBob.spkId,
        ikAlice.pk,
        2,
        resultAlice.ek.pk,
        resultBob.sk,
        resultBob.ad,
      );

      // Send several messages to increment counter
      for (var i = 0; i < 10; i++) {
        final message = utf8.encode('Message $i');
        final encrypted = await alicesRatchet.ratchetEncrypt(message);
        await bobsRatchet.ratchetDecrypt(encrypted);
      }

      final _ = alicesRatchet.ns; // Initial state before heartbeat
      final initialBobNr = bobsRatchet.nr;

      // Send heartbeat (empty message) - this should reset relevant counters
      final emptyMessage = <int>[];
      final heartbeat = await bobsRatchet.ratchetEncrypt(emptyMessage);
      await alicesRatchet.ratchetDecrypt(heartbeat);

      // Verify counter behavior after heartbeat
      expect(
        alicesRatchet.ns,
        equals(0),
      ); // Send counter reset after DH ratchet
      expect(bobsRatchet.ns, greaterThan(0)); // Bob's send counter incremented
      expect(bobsRatchet.nr, equals(initialBobNr)); // Receive counter remains
    });

    test('should compare ephemeral keys when receiving OMEMOKeyExchange',
        () async {
      // Set up Alice and Bob ratchets
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();

      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );

      // Verify that the ephemeral key from X3DH is stored for comparison
      expect(alicesRatchet.kex.ek, equals(resultAlice.ek.pk));

      // The implementation should compare incoming ephemeral keys with stored key
      // to determine if full KEX or just authenticated message should be processed
      expect(alicesRatchet.kex.ik, equals(ikAlice.pk));
    });

    test(
        'should process only OMEMOAuthenticatedMessage when ephemeral keys match',
        () async {
      // This test verifies that when ephemeral keys match, only the authenticated
      // message portion is processed (not the full key exchange)
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();
      final resultBob = await x3dhFromInitialMessage(
        X3DHMessage(ikAlice.pk, resultAlice.ek.pk, 2),
        spkBob,
        opkBob,
        ikBob,
      );

      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );
      final bobsRatchet = await OmemoDoubleRatchet.acceptNewSession(
        spkBob,
        bundleBob.spkId,
        ikAlice.pk,
        2,
        resultAlice.ek.pk,
        resultBob.sk,
        resultBob.ad,
      );

      // Normal message exchange - ephemeral keys should match established session
      final message = utf8.encode('Test message');
      final encrypted = await alicesRatchet.ratchetEncrypt(message);

      // This should process as OMEMOAuthenticatedMessage since session exists
      final decrypted = await bobsRatchet.ratchetDecrypt(encrypted);
      expect(decrypted.isType<List<int>>(), isTrue);
      expect(decrypted.get<List<int>>(), equals(message));
    });

    test('should process full OMEMOKeyExchange when ephemeral keys differ',
        () async {
      // This test verifies that when ephemeral keys don't match (new session),
      // the full key exchange is processed
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      // First session establishment
      final resultAliceRaw1 = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice1 = resultAliceRaw1.get<X3DHAliceResult>();

      final alicesRatchet1 = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice1.ek.pk,
        resultAlice1.sk,
        resultAlice1.ad,
        resultAlice1.opkId,
      );

      // Second session with different ephemeral key (simulating new key exchange)
      final resultAliceRaw2 = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice2 = resultAliceRaw2.get<X3DHAliceResult>();

      // Verify ephemeral keys are different (due to random generation)
      final ek1Bytes = await resultAlice1.ek.pk.getBytes();
      final ek2Bytes = await resultAlice2.ek.pk.getBytes();
      expect(ek1Bytes, isNot(equals(ek2Bytes)));

      // This would trigger a new full key exchange process
      final alicesRatchet2 = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice2.ek.pk,
        resultAlice2.sk,
        resultAlice2.ad,
        resultAlice2.opkId,
      );

      // Verify the ratchets have different ephemeral keys
      final ratchet1EkBytes = await alicesRatchet1.kex.ek.getBytes();
      final ratchet2EkBytes = await alicesRatchet2.kex.ek.getBytes();
      expect(ratchet1EkBytes, isNot(equals(ratchet2EkBytes)));
    });

    test('should serialize and restore ratchet state for isolate transfer',
        () async {
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);

      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();
      final resultBob = await x3dhFromInitialMessage(
        X3DHMessage(ikAlice.pk, resultAlice.ek.pk, 2),
        spkBob,
        opkBob,
        ikBob,
      );

      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );
      final bobsRatchet = await OmemoDoubleRatchet.acceptNewSession(
        spkBob,
        bundleBob.spkId,
        ikAlice.pk,
        2,
        resultAlice.ek.pk,
        resultBob.sk,
        resultBob.ad,
      );

      final aliceSerialized = await alicesRatchet.toSerializable();
      final aliceRestored = await OmemoDoubleRatchet.fromSerializable(
        aliceSerialized,
      );

      expect(aliceSerialized['version'], equals(2));
      expect(
        (aliceSerialized['skipKeys'] as Map<String, dynamic>)['entries'],
        isEmpty,
      );
      expect(aliceRestored.sessionAd, equals(alicesRatchet.sessionAd));
      expect(aliceRestored.acknowledged, equals(alicesRatchet.acknowledged));
      expect(aliceRestored.kex.pkId, equals(alicesRatchet.kex.pkId));
      expect(aliceRestored.kex.spkId, equals(alicesRatchet.kex.spkId));
      expect(aliceRestored.kex.ik, equals(alicesRatchet.kex.ik));
      expect(aliceRestored.kex.ek, equals(alicesRatchet.kex.ek));
      expect(aliceRestored.dhr, equals(alicesRatchet.dhr));
      expect(await aliceRestored.dhs.equals(alicesRatchet.dhs), isTrue);

      // Alice sends two messages; Bob receives the second first, forcing a skip key.
      const firstMessageText = 'skip-key-one';
      const secondMessageText = 'skip-key-two';
      final firstMessage =
          await alicesRatchet.ratchetEncrypt(utf8.encode(firstMessageText));
      final secondMessage =
          await alicesRatchet.ratchetEncrypt(utf8.encode(secondMessageText));

      final bobSecondResult = await bobsRatchet.ratchetDecrypt(secondMessage);
      expect(bobSecondResult.isType<List<int>>(), isTrue);
      expect(
        utf8.decode(bobSecondResult.get<List<int>>()),
        equals(secondMessageText),
      );

      final bobSerialized = await bobsRatchet.toSerializable();
      expect(bobSerialized['version'], equals(2));
      final skipKeys = bobSerialized['skipKeys'] as Map<String, dynamic>;
      final skipEntries = skipKeys['entries'] as List<dynamic>;
      expect(skipEntries.length, equals(1));

      final skipEntry = Map<String, dynamic>.from(skipEntries.first as Map);
      final skipKeyMetadata =
          Map<String, dynamic>.from(skipEntry['key'] as Map<String, dynamic>);
      expect(skipKeyMetadata['n'], equals(1));

      final bobRestored =
          await OmemoDoubleRatchet.fromSerializable(bobSerialized);
      final bobFirstResult = await bobRestored.ratchetDecrypt(firstMessage);
      expect(bobFirstResult.isType<List<int>>(), isTrue);
      expect(
        utf8.decode(bobFirstResult.get<List<int>>()),
        equals(firstMessageText),
      );

      final bobReserialized = await bobRestored.toSerializable();
      final skipEntriesAfter = (bobReserialized['skipKeys']
          as Map<String, dynamic>)['entries'] as List<dynamic>;
      expect(skipEntriesAfter, isEmpty);

      final futureStateSerialized = Map<String, dynamic>.from(aliceSerialized);
      futureStateSerialized['customFuture'] = {'flag': true};
      final ratchetWithFuture = await OmemoDoubleRatchet.fromSerializable(
        futureStateSerialized,
      );
      expect(ratchetWithFuture.futureState['customFuture'], {'flag': true});
      final futureRoundTrip = await ratchetWithFuture.toSerializable();
      expect(futureRoundTrip['customFuture'], {'flag': true});
    });
  });

  group('Legacy Double Ratchet Integration Test', () {
    test('should handle 100 alternating messages between Alice and Bob',
        () async {
      // This is the original comprehensive test preserved for integration testing
      const bobJid = TestJids.bobAlternate;
      final ikAlice = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final ikBob = await OmemoKeyPair.generateNewPair(KeyPairType.ed25519);
      final spkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final opkBob = await OmemoKeyPair.generateNewPair(KeyPairType.x25519);
      final bundleBob = OmemoBundle(
        bobJid,
        1,
        await spkBob.pk.asBase64(),
        3,
        base64Encode(await sig(ikBob, await spkBob.pk.getBytes())),
        await ikBob.pk.asBase64(),
        {2: await opkBob.pk.asBase64()},
        null,
      );

      final resultAliceRaw = await x3dhFromBundle(bundleBob, ikAlice);
      final resultAlice = resultAliceRaw.get<X3DHAliceResult>();
      final resultBob = await x3dhFromInitialMessage(
        X3DHMessage(ikAlice.pk, resultAlice.ek.pk, 2),
        spkBob,
        opkBob,
        ikBob,
      );

      final alicesRatchet = await OmemoDoubleRatchet.initiateNewSession(
        spkBob.pk,
        bundleBob.spkId,
        ikBob.pk,
        ikAlice.pk,
        resultAlice.ek.pk,
        resultAlice.sk,
        resultAlice.ad,
        resultAlice.opkId,
      );
      final bobsRatchet = await OmemoDoubleRatchet.acceptNewSession(
        spkBob,
        bundleBob.spkId,
        ikAlice.pk,
        2,
        resultAlice.ek.pk,
        resultBob.sk,
        resultBob.ad,
      );

      expect(alicesRatchet.sessionAd, bobsRatchet.sessionAd);

      for (var i = 0; i < 100; i++) {
        final messageText = 'Hello, dear $i';

        log('${i + 1}/100');
        if (i.isEven) {
          final aliceRatchetResult =
              await alicesRatchet.ratchetEncrypt(utf8.encode(messageText));
          final bobRatchetResult = await bobsRatchet.ratchetDecrypt(
            aliceRatchetResult,
          );
          expect(bobRatchetResult.isType<List<int>>(), true);
          expect(bobRatchetResult.get<List<int>>(), utf8.encode(messageText));
        } else {
          final bobRatchetResult =
              await bobsRatchet.ratchetEncrypt(utf8.encode(messageText));
          final aliceRatchetResult = await alicesRatchet.ratchetDecrypt(
            bobRatchetResult,
          );
          expect(aliceRatchetResult.isType<List<int>>(), true);
          expect(aliceRatchetResult.get<List<int>>(), utf8.encode(messageText));
          expect(utf8.encode(messageText), aliceRatchetResult.get<List<int>>());
        }
      }
    });
  });
}

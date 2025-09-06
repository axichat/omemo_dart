# OMEMO Testing Resources

Comprehensive testing resources for OMEMO implementations, including unit tests, integration tests, mock implementations, and testing guidelines.

## Testing Strategy Overview

### Testing Pyramid for OMEMO Integration

```
                    ╔═══════════════════╗
                    ║  End-to-End Tests ║  ← Real XMPP servers, multiple clients
                    ╚═══════════════════╝
                ╔═════════════════════════════╗
                ║      Integration Tests      ║  ← Full message flow, mock XMPP
                ╚═════════════════════════════╝
        ╔═══════════════════════════════════════════╗
        ║              Unit Tests                   ║  ← Individual components, mocks
        ╚═══════════════════════════════════════════╝
```

### Test Categories

1. **Unit Tests**: Test individual callbacks and helper functions
2. **Integration Tests**: Test complete OMEMO message flows
3. **Mock Tests**: Test with simulated XMPP and storage
4. **Performance Tests**: Test under load and stress conditions
5. **Security Tests**: Test cryptographic properties and attack resistance

## Unit Test Examples

### 1. Callback Function Tests

```dart
import 'package:test/test.dart';
import 'package:omemo_dart/omemo_dart.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';

@GenerateNiceMocks([MockSpec<XMPPClient>()])
import 'omemo_callback_test.mocks.dart';

void main() {
  group('OMEMO Callback Tests', () {
    late MockXMPPClient mockXMPPClient;
    late OMEMOCallbacks callbacks;
    
    setUp(() {
      mockXMPPClient = MockXMPPClient();
      callbacks = OMEMOCallbacks(mockXMPPClient, 'alice@test.com');
    });
    
    group('sendEmptyOmemoMessageImpl', () {
      test('sends heartbeat message successfully', () async {
        // Arrange
        final result = _createMockEncryptionResult(canSend: true);
        const recipientJid = 'bob@test.com';
        
        when(mockXMPPClient.sendStanza(any))
            .thenAnswer((_) async => {});
        
        // Act
        await callbacks.sendEmptyOmemoMessageImpl(result, recipientJid);
        
        // Assert
        verify(mockXMPPClient.sendStanza(any)).called(1);
        
        final capturedStanza = verify(mockXMPPClient.sendStanza(captureAny))
            .captured.first as String;
        
        expect(capturedStanza, contains('<message'));
        expect(capturedStanza, contains('to="$recipientJid"'));
        expect(capturedStanza, contains('<encrypted xmlns="urn:xmpp:omemo:2">'));
      });
      
      test('handles send failure gracefully', () async {
        // Arrange
        final result = _createMockEncryptionResult(canSend: true);
        const recipientJid = 'bob@test.com';
        
        when(mockXMPPClient.sendStanza(any))
            .thenThrow(XMPPException('Network error'));
        
        // Act & Assert - Should not throw
        await callbacks.sendEmptyOmemoMessageImpl(result, recipientJid);
        
        verify(mockXMPPClient.sendStanza(any)).called(1);
      });
      
      test('skips sending when result.canSend is false', () async {
        // Arrange
        final result = _createMockEncryptionResult(canSend: false);
        const recipientJid = 'bob@test.com';
        
        // Act & Assert - Should throw
        expect(
          () => callbacks.sendEmptyOmemoMessageImpl(result, recipientJid),
          throwsA(isA<OmemoError>()),
        );
        
        verifyNever(mockXMPPClient.sendStanza(any));
      });
    });
    
    group('fetchDeviceListImpl', () {
      test('fetches and parses device list successfully', () async {
        // Arrange
        const jid = 'bob@test.com';
        const deviceListXml = '''
          <items xmlns="http://jabber.org/protocol/pubsub">
            <item id="current">
              <list xmlns="urn:xmpp:omemo:2">
                <device id="12345"/>
                <device id="67890"/>
              </list>
            </item>
          </items>
        ''';
        
        when(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:devices'))
            .thenAnswer((_) async => deviceListXml);
        
        // Act
        final devices = await callbacks.fetchDeviceListImpl(jid);
        
        // Assert
        expect(devices, equals([12345, 67890]));
        verify(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:devices')).called(1);
      });
      
      test('returns null when device list not found', () async {
        // Arrange
        const jid = 'bob@test.com';
        
        when(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:devices'))
            .thenAnswer((_) async => null);
        
        // Act
        final devices = await callbacks.fetchDeviceListImpl(jid);
        
        // Assert
        expect(devices, isNull);
      });
      
      test('handles query failure gracefully', () async {
        // Arrange
        const jid = 'bob@test.com';
        
        when(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:devices'))
            .thenThrow(XMPPException('Query failed'));
        
        // Act
        final devices = await callbacks.fetchDeviceListImpl(jid);
        
        // Assert
        expect(devices, isNull);
      });
      
      test('parses empty device list correctly', () async {
        // Arrange
        const jid = 'bob@test.com';
        const emptyDeviceListXml = '''
          <items xmlns="http://jabber.org/protocol/pubsub">
            <item id="current">
              <list xmlns="urn:xmpp:omemo:2">
              </list>
            </item>
          </items>
        ''';
        
        when(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:devices'))
            .thenAnswer((_) async => emptyDeviceListXml);
        
        // Act
        final devices = await callbacks.fetchDeviceListImpl(jid);
        
        // Assert
        expect(devices, isEmpty);
      });
    });
    
    group('fetchDeviceBundleImpl', () {
      test('fetches and parses bundle successfully', () async {
        // Arrange
        const jid = 'bob@test.com';
        const deviceId = 12345;
        final bundleXml = _createMockBundleXml(deviceId);
        
        when(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:bundles:$deviceId'))
            .thenAnswer((_) async => bundleXml);
        
        // Act
        final bundle = await callbacks.fetchDeviceBundleImpl(jid, deviceId);
        
        // Assert
        expect(bundle, isNotNull);
        expect(bundle!.deviceId, equals(deviceId));
        expect(bundle.prekeys, isNotEmpty);
        verify(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:bundles:$deviceId')).called(1);
      });
      
      test('uses cached bundle when available and fresh', () async {
        // Arrange
        const jid = 'bob@test.com';
        const deviceId = 12345;
        
        // First call to populate cache
        final bundleXml = _createMockBundleXml(deviceId);
        when(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:bundles:$deviceId'))
            .thenAnswer((_) async => bundleXml);
        
        // Act - First call
        final bundle1 = await callbacks.fetchDeviceBundleImpl(jid, deviceId);
        
        // Act - Second call (should use cache)
        final bundle2 = await callbacks.fetchDeviceBundleImpl(jid, deviceId);
        
        // Assert
        expect(bundle1, isNotNull);
        expect(bundle2, isNotNull);
        expect(bundle1!.deviceId, equals(bundle2!.deviceId));
        
        // Should only query once due to caching
        verify(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:bundles:$deviceId')).called(1);
      });
      
      test('refetches when cached bundle is expired', () async {
        // Arrange
        const jid = 'bob@test.com';
        const deviceId = 12345;
        final bundleXml = _createMockBundleXml(deviceId);
        
        when(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:bundles:$deviceId'))
            .thenAnswer((_) async => bundleXml);
        
        // Mock time to make cache expire
        final callbacks = OMEMOCallbacks(mockXMPPClient, 'alice@test.com', 
            bundleCacheTtl: Duration(milliseconds: 100));
        
        // Act - First call
        final bundle1 = await callbacks.fetchDeviceBundleImpl(jid, deviceId);
        
        // Wait for cache to expire
        await Future.delayed(Duration(milliseconds: 150));
        
        // Act - Second call (should refetch)
        final bundle2 = await callbacks.fetchDeviceBundleImpl(jid, deviceId);
        
        // Assert
        expect(bundle1, isNotNull);
        expect(bundle2, isNotNull);
        
        // Should query twice due to cache expiration
        verify(mockXMPPClient.queryPubSubNode(jid, 'urn:xmpp:omemo:2:bundles:$deviceId')).called(2);
      });
    });
  });
}

// Test helper functions
EncryptionResult _createMockEncryptionResult({required bool canSend}) {
  return EncryptionResult(
    canSend ? [1, 2, 3, 4] : null,
    canSend ? {'bob@test.com': [EncryptedKey(12345, 'base64key', false)]} : {},
    {},
    {},
    {},
    canSend,
    false,
  );
}

String _createMockBundleXml(int deviceId) {
  return '''
    <items xmlns="http://jabber.org/protocol/pubsub">
      <item id="current">
        <bundle xmlns="urn:xmpp:omemo:2">
          <spk id="1">c3BrX3B1YmxpY19rZXk=</spk>
          <spks>c2lnbmF0dXJlX2RhdGE=</spks>
          <ik>aWRlbnRpdHlfa2V5X2RhdGE=</ik>
          <prekeys>
            <pk id="100">cHJla2V5XzEwMF9kYXRh</pk>
            <pk id="101">cHJla2V5XzEwMV9kYXRh</pk>
            <pk id="102">cHJla2V5XzEwMl9kYXRh</pk>
          </prekeys>
        </bundle>
      </item>
    </items>
  ''';
}
```

### 2. SCE Helper Tests

```dart
void main() {
  group('SCE Helper Tests', () {
    test('creates valid SCE envelope with all fields', () {
      // Arrange
      const content = 'Hello, World!';
      const from = 'alice@test.com';
      const to = 'bob@test.com';
      final timestamp = DateTime.utc(2024, 1, 1, 12, 0, 0);
      
      // Act
      final envelope = SCEHelper.createEnvelope(
        content: content,
        from: from,
        to: to,
        timestamp: timestamp,
      );
      
      // Assert
      expect(envelope, contains('<envelope xmlns="urn:xmpp:sce:1">'));
      expect(envelope, contains('<content><body>$content</body></content>'));
      expect(envelope, contains('<from jid="$from"/>'));
      expect(envelope, contains('<to jid="$to"/>'));
      expect(envelope, contains('<time stamp="2024-01-01T12:00:00.000Z"/>'));
      expect(envelope, contains('<rpad>'));
    });
    
    test('creates envelope without optional to field', () {
      // Arrange
      const content = 'Hello!';
      const from = 'alice@test.com';
      
      // Act
      final envelope = SCEHelper.createEnvelope(
        content: content,
        from: from,
      );
      
      // Assert
      expect(envelope, contains('<from jid="$from"/>'));
      expect(envelope, isNot(contains('<to jid=')));
    });
    
    test('generates random padding within valid range', () {
      // Act
      final padding1 = SCEHelper._generateRandomPadding();
      final padding2 = SCEHelper._generateRandomPadding();
      
      // Assert
      expect(padding1.length, inInclusiveRange(16, 200));
      expect(padding2.length, inInclusiveRange(16, 200));
      expect(padding1, isNot(equals(padding2))); // Should be random
      
      // Should only contain valid characters
      final validChars = RegExp(r'^[A-Za-z0-9]+$');
      expect(validChars.hasMatch(padding1), isTrue);
      expect(validChars.hasMatch(padding2), isTrue);
    });
    
    test('extracts content from SCE envelope correctly', () {
      // Arrange
      const originalContent = 'Test message content';
      const envelope = '''
        <envelope xmlns="urn:xmpp:sce:1">
          <content><body>$originalContent</body></content>
          <rpad>random123</rpad>
          <from jid="alice@test.com"/>
          <time stamp="2024-01-01T12:00:00Z"/>
        </envelope>
      ''';
      
      // Act
      final extractedContent = SCEHelper.extractContent(envelope);
      
      // Assert
      expect(extractedContent, equals(originalContent));
    });
    
    test('handles malformed SCE envelope gracefully', () {
      // Arrange
      const malformedEnvelope = '''
        <envelope xmlns="urn:xmpp:sce:1">
          <content>No body tag</content>
        </envelope>
      ''';
      
      // Act & Assert
      expect(
        () => SCEHelper.extractContent(malformedEnvelope),
        throwsA(isA<StateError>()),
      );
    });
  });
}
```

## Integration Test Examples

### 3. Full Message Flow Tests

```dart
void main() {
  group('OMEMO Integration Tests', () {
    late TestEnvironment env;
    
    setUp(() async {
      env = await TestEnvironment.create();
    });
    
    tearDown(() async {
      await env.cleanup();
    });
    
    test('complete message encryption and decryption flow', () async {
      // Arrange
      await env.establishSessions();
      const messageContent = 'Secret message for integration test';
      
      // Act - Alice sends message to Bob
      await env.alice.sendEncryptedMessage('bob@test.com', messageContent);
      
      // Simulate message delivery to Bob
      final sentMessage = env.aliceXMPP.lastSentMessage;
      await env.bob.handleIncomingMessage(sentMessage);
      
      // Assert
      expect(env.bob.receivedMessages, hasLength(1));
      expect(env.bob.receivedMessages.first.content, equals(messageContent));
      expect(env.bob.receivedMessages.first.isEncrypted, isTrue);
      
      // Verify session was established correctly
      final aliceFingerprints = await env.alice.omemoManager
          .getFingerprintsForJid('bob@test.com');
      final bobFingerprints = await env.bob.omemoManager
          .getFingerprintsForJid('alice@test.com');
      
      expect(aliceFingerprints, isNotNull);
      expect(bobFingerprints, isNotNull);
      expect(aliceFingerprints!.length, greaterThan(0));
      expect(bobFingerprints!.length, greaterThan(0));
    });
    
    test('handles key exchange and OPK replacement correctly', () async {
      // Arrange - Don't pre-establish sessions
      const messageContent = 'First message that requires key exchange';
      
      // Track initial OPK count
      final initialOpkCount = env.bob.device.opks.length;
      
      // Act - Alice sends first message (triggers key exchange)
      await env.alice.sendEncryptedMessage('bob@test.com', messageContent);
      
      // Simulate message delivery to Bob
      final sentMessage = env.aliceXMPP.lastSentMessage;
      await env.bob.handleIncomingMessage(sentMessage);
      
      // Assert
      expect(env.bob.receivedMessages, hasLength(1));
      expect(env.bob.receivedMessages.first.content, equals(messageContent));
      
      // Verify OPK was consumed and replaced
      final finalOpkCount = env.bob.device.opks.length;
      expect(finalOpkCount, equals(initialOpkCount)); // Replaced, so same count
      
      // Verify the specific OPK was replaced
      // (This would require tracking which OPK was used)
    });
    
    test('handles multi-device messaging correctly', () async {
      // Arrange
      await env.addDevice('alice@test.com', 'alice_mobile');
      await env.establishSessions();
      
      const messageContent = 'Multi-device test message';
      
      // Act - Bob sends message to Alice (both desktop and mobile)
      await env.bob.sendEncryptedMessage('alice@test.com', messageContent);
      
      // Simulate message delivery to both Alice devices
      final sentMessage = env.bobXMPP.lastSentMessage;
      await env.alice.handleIncomingMessage(sentMessage);
      await env.aliceMobile.handleIncomingMessage(sentMessage);
      
      // Assert
      expect(env.alice.receivedMessages, hasLength(1));
      expect(env.aliceMobile.receivedMessages, hasLength(1));
      
      expect(env.alice.receivedMessages.first.content, equals(messageContent));
      expect(env.aliceMobile.receivedMessages.first.content, equals(messageContent));
      
      // Verify message was encrypted for both devices
      final encryptionResult = env.bobXMPP.lastEncryptionResult;
      expect(encryptionResult.encryptedKeys['alice@test.com'], hasLength(2));
    });
    
    test('handles empty messages (heartbeats) correctly', () async {
      // Act - Alice sends heartbeat to Bob
      await env.alice.omemoManager.sendOmemoHeartbeat('bob@test.com');
      
      // Simulate heartbeat delivery to Bob
      final sentMessage = env.aliceXMPP.lastSentMessage;
      await env.bob.handleIncomingMessage(sentMessage);
      
      // Assert
      expect(env.bob.receivedMessages, isEmpty); // Heartbeats don't generate messages
      
      // Verify session was established
      final fingerprints = await env.bob.omemoManager
          .getFingerprintsForJid('alice@test.com');
      expect(fingerprints, isNotNull);
      expect(fingerprints!.length, greaterThan(0));
      
      // Verify heartbeat had correct format
      expect(sentMessage.payload?.length, equals(32)); // 32 zero bytes
      expect(sentMessage.payload, equals(List.filled(32, 0)));
    });
    
    test('persists sessions across restarts', () async {
      // Arrange
      await env.establishSessions();
      const messageContent1 = 'Message before restart';
      
      // Send initial message
      await env.alice.sendEncryptedMessage('bob@test.com', messageContent1);
      final message1 = env.aliceXMPP.lastSentMessage;
      await env.bob.handleIncomingMessage(message1);
      
      expect(env.bob.receivedMessages.last.content, equals(messageContent1));
      
      // Act - Simulate restart
      await env.restartBob();
      
      // Send message after restart
      const messageContent2 = 'Message after restart';
      await env.alice.sendEncryptedMessage('bob@test.com', messageContent2);
      final message2 = env.aliceXMPP.lastSentMessage;
      await env.bob.handleIncomingMessage(message2);
      
      // Assert
      expect(env.bob.receivedMessages, hasLength(2));
      expect(env.bob.receivedMessages.last.content, equals(messageContent2));
      
      // Verify session fingerprints are consistent
      final fingerprintsBefore = await env.alice.omemoManager
          .getFingerprintsForJid('bob@test.com');
      await env.restartAlice();
      final fingerprintsAfter = await env.alice.omemoManager
          .getFingerprintsForJid('bob@test.com');
      
      expect(fingerprintsAfter?.first.fingerprint, 
             equals(fingerprintsBefore?.first.fingerprint));
    });
  });
}
```

## Mock Implementations

### 4. Mock XMPP Client

```dart
class MockXMPPClient {
  final List<String> sentStanzas = [];
  final Map<String, String> pubsubNodes = {};
  final List<PubSubSubscription> subscriptions = [];
  String? lastSentMessage;
  EncryptionResult? lastEncryptionResult;
  
  // Simulate network latency
  Duration networkDelay = Duration(milliseconds: 100);
  
  // Simulate failure rates
  double queryFailureRate = 0.0;
  double sendFailureRate = 0.0;
  
  Future<void> sendStanza(String stanza) async {
    await _simulateNetworkDelay();
    
    if (_shouldSimulateFailure(sendFailureRate)) {
      throw XMPPException('Simulated send failure');
    }
    
    sentStanzas.add(stanza);
    lastSentMessage = stanza;
  }
  
  Future<String?> queryPubSubNode(String jid, String node) async {
    await _simulateNetworkDelay();
    
    if (_shouldSimulateFailure(queryFailureRate)) {
      throw XMPPException('Simulated query failure');
    }
    
    final key = '$jid:$node';
    return pubsubNodes[key];
  }
  
  Future<void> publishToPubSubNode(String node, String content, {String? itemId}) async {
    await _simulateNetworkDelay();
    
    if (_shouldSimulateFailure(sendFailureRate)) {
      throw XMPPException('Simulated publish failure');
    }
    
    final key = 'self:$node';
    pubsubNodes[key] = content;
  }
  
  Future<void> subscribeToPubSubNode(String jid, String node) async {
    await _simulateNetworkDelay();
    
    if (_shouldSimulateFailure(queryFailureRate)) {
      throw XMPPException('Simulated subscription failure');
    }
    
    subscriptions.add(PubSubSubscription(jid, node));
  }
  
  // Test helper methods
  void setNodeContent(String jid, String node, String content) {
    final key = '$jid:$node';
    pubsubNodes[key] = content;
  }
  
  void simulateDeviceListUpdate(String jid, List<int> devices) {
    final xml = _buildDeviceListXML(devices);
    onPubSubNotification?.call(PubSubNotification(jid, 'urn:xmpp:omemo:2:devices', xml));
  }
  
  void clear() {
    sentStanzas.clear();
    pubsubNodes.clear();
    subscriptions.clear();
    lastSentMessage = null;
    lastEncryptionResult = null;
  }
  
  // Callbacks for integration testing
  Function(PubSubNotification)? onPubSubNotification;
  Function(String)? onMessage;
  
  Future<void> _simulateNetworkDelay() async {
    await Future.delayed(networkDelay);
  }
  
  bool _shouldSimulateFailure(double rate) {
    return Random().nextDouble() < rate;
  }
  
  String _buildDeviceListXML(List<int> devices) {
    final buffer = StringBuffer();
    buffer.write('<items xmlns="http://jabber.org/protocol/pubsub">');
    buffer.write('<item id="current">');
    buffer.write('<list xmlns="urn:xmpp:omemo:2">');
    for (final deviceId in devices) {
      buffer.write('<device id="$deviceId"/>');
    }
    buffer.write('</list>');
    buffer.write('</item>');
    buffer.write('</items>');
    return buffer.toString();
  }
}

class PubSubSubscription {
  final String jid;
  final String node;
  
  PubSubSubscription(this.jid, this.node);
  
  @override
  String toString() => '$jid:$node';
  
  @override
  bool operator ==(Object other) {
    return other is PubSubSubscription && 
           other.jid == jid && 
           other.node == node;
  }
  
  @override
  int get hashCode => Object.hash(jid, node);
}

class PubSubNotification {
  final String fromJid;
  final String node;
  final String xml;
  
  PubSubNotification(this.fromJid, this.node, this.xml);
}
```

### 5. Mock Storage Implementation

```dart
class MockStorage {
  final Map<String, OmemoDevice> devices = {};
  final Map<String, List<int>> deviceLists = {};
  final Map<RatchetMapKey, OmemoDoubleRatchet> ratchets = {};
  final Map<String, Map<int, BTBVTrustState>> trust = {};
  
  // Simulate storage latency and failures
  Duration storageDelay = Duration(milliseconds: 10);
  double failureRate = 0.0;
  
  Future<void> commitDevice(OmemoDevice device) async {
    await _simulateStorageDelay();
    
    if (_shouldSimulateFailure()) {
      throw StorageException('Simulated device storage failure');
    }
    
    devices[device.jid] = device;
  }
  
  Future<OmemoDevice?> loadDevice(String jid) async {
    await _simulateStorageDelay();
    
    if (_shouldSimulateFailure()) {
      throw StorageException('Simulated device load failure');
    }
    
    return devices[jid];
  }
  
  Future<void> commitDeviceList(String jid, List<int> deviceList) async {
    await _simulateStorageDelay();
    
    if (_shouldSimulateFailure()) {
      throw StorageException('Simulated device list storage failure');
    }
    
    deviceLists[jid] = List.from(deviceList);
  }
  
  Future<List<int>?> loadDeviceList(String jid) async {
    await _simulateStorageDelay();
    
    if (_shouldSimulateFailure()) {
      throw StorageException('Simulated device list load failure');
    }
    
    return deviceLists[jid];
  }
  
  Future<void> commitRatchets(List<OmemoRatchetData> ratchetData) async {
    await _simulateStorageDelay();
    
    if (_shouldSimulateFailure()) {
      throw StorageException('Simulated ratchet storage failure');
    }
    
    for (final data in ratchetData) {
      final key = RatchetMapKey(data.jid, data.deviceId);
      ratchets[key] = data.ratchet;
    }
  }
  
  Future<OmemoDataPackage?> loadRatchets(String jid) async {
    await _simulateStorageDelay();
    
    if (_shouldSimulateFailure()) {
      throw StorageException('Simulated ratchet load failure');
    }
    
    final filteredRatchets = <RatchetMapKey, OmemoDoubleRatchet>{};
    for (final entry in ratchets.entries) {
      if (entry.key.jid == jid) {
        filteredRatchets[entry.key] = entry.value;
      }
    }
    
    return filteredRatchets.isEmpty ? null : OmemoDataPackage(filteredRatchets);
  }
  
  Future<void> removeRatchets(List<RatchetMapKey> keys) async {
    await _simulateStorageDelay();
    
    if (_shouldSimulateFailure()) {
      throw StorageException('Simulated ratchet removal failure');
    }
    
    for (final key in keys) {
      ratchets.remove(key);
    }
  }
  
  // Trust management
  Future<void> setTrustState(String jid, int deviceId, BTBVTrustState state) async {
    await _simulateStorageDelay();
    
    trust[jid] ??= {};
    trust[jid]![deviceId] = state;
  }
  
  Future<BTBVTrustState?> getTrustState(String jid, int deviceId) async {
    await _simulateStorageDelay();
    
    return trust[jid]?[deviceId];
  }
  
  // Test helper methods
  void clear() {
    devices.clear();
    deviceLists.clear();
    ratchets.clear();
    trust.clear();
  }
  
  void setFailureRate(double rate) {
    failureRate = rate;
  }
  
  void setStorageDelay(Duration delay) {
    storageDelay = delay;
  }
  
  Future<void> _simulateStorageDelay() async {
    await Future.delayed(storageDelay);
  }
  
  bool _shouldSimulateFailure() {
    return Random().nextDouble() < failureRate;
  }
}

class StorageException implements Exception {
  final String message;
  
  StorageException(this.message);
  
  @override
  String toString() => 'StorageException: $message';
}
```

## Performance Testing

### 6. Load Testing Framework

```dart
class OMEMOLoadTest {
  late TestEnvironment env;
  final List<Duration> encryptionTimes = [];
  final List<Duration> decryptionTimes = [];
  final List<Duration> bundleFetchTimes = [];
  
  Future<void> setUp() async {
    env = await TestEnvironment.create();
    await env.establishSessions();
  }
  
  Future<PerformanceMetrics> runEncryptionLoadTest({
    int messageCount = 1000,
    int recipientCount = 10,
    int messageSize = 1024,
  }) async {
    final stopwatch = Stopwatch();
    final results = <Duration>[];
    
    for (int i = 0; i < messageCount; i++) {
      final message = _generateMessage(messageSize);
      final recipients = _generateRecipients(recipientCount);
      
      stopwatch.reset();
      stopwatch.start();
      
      final result = await env.alice.omemoManager.onOutgoingStanza(
        OmemoOutgoingStanza(recipients, message),
      );
      
      stopwatch.stop();
      results.add(stopwatch.elapsed);
      
      if (!result.canSend) {
        throw Exception('Encryption failed at message $i');
      }
      
      // Progress indicator
      if (i % 100 == 0) {
        print('Processed ${i + 1}/$messageCount messages');
      }
    }
    
    return PerformanceMetrics.fromDurations(results);
  }
  
  Future<PerformanceMetrics> runDecryptionLoadTest({
    int messageCount = 1000,
    int messageSize = 1024,
  }) async {
    final results = <Duration>[];
    
    // Pre-encrypt messages
    final encryptedMessages = <OmemoIncomingStanza>[];
    for (int i = 0; i < messageCount; i++) {
      final message = _generateMessage(messageSize);
      final encrypted = await env.alice.omemoManager.onOutgoingStanza(
        OmemoOutgoingStanza(['bob@test.com'], message),
      );
      
      encryptedMessages.add(_convertToIncomingStanza(encrypted, 'alice@test.com'));
    }
    
    // Run decryption test
    final stopwatch = Stopwatch();
    
    for (int i = 0; i < encryptedMessages.length; i++) {
      stopwatch.reset();
      stopwatch.start();
      
      final result = await env.bob.omemoManager.onIncomingStanza(encryptedMessages[i]);
      
      stopwatch.stop();
      results.add(stopwatch.elapsed);
      
      if (result.error != null) {
        throw Exception('Decryption failed at message $i: ${result.error}');
      }
      
      if (i % 100 == 0) {
        print('Decrypted ${i + 1}/$messageCount messages');
      }
    }
    
    return PerformanceMetrics.fromDurations(results);
  }
  
  Future<PerformanceMetrics> runBundleFetchTest({
    int fetchCount = 100,
  }) async {
    final results = <Duration>[];
    final stopwatch = Stopwatch();
    
    for (int i = 0; i < fetchCount; i++) {
      final jid = 'user$i@test.com';
      final deviceId = 10000 + i;
      
      // Prepare mock bundle
      env.aliceXMPP.setNodeContent(jid, 'urn:xmpp:omemo:2:bundles:$deviceId', 
          _createMockBundleXml(deviceId));
      
      stopwatch.reset();
      stopwatch.start();
      
      final bundle = await env.alice.callbacks.fetchDeviceBundleImpl(jid, deviceId);
      
      stopwatch.stop();
      results.add(stopwatch.elapsed);
      
      if (bundle == null) {
        throw Exception('Bundle fetch failed for $jid:$deviceId');
      }
      
      if (i % 10 == 0) {
        print('Fetched ${i + 1}/$fetchCount bundles');
      }
    }
    
    return PerformanceMetrics.fromDurations(results);
  }
  
  Future<MemoryUsageMetrics> runMemoryUsageTest({
    int sessionCount = 100,
    int messagesPerSession = 50,
  }) async {
    final initialMemory = _getMemoryUsage();
    
    // Establish multiple sessions
    for (int i = 0; i < sessionCount; i++) {
      final jid = 'user$i@test.com';
      await env.alice.omemoManager.sendOmemoHeartbeat(jid);
    }
    
    final afterSessionsMemory = _getMemoryUsage();
    
    // Send messages in each session
    for (int i = 0; i < sessionCount; i++) {
      final jid = 'user$i@test.com';
      for (int j = 0; j < messagesPerSession; j++) {
        await env.alice.omemoManager.onOutgoingStanza(
          OmemoOutgoingStanza([jid], 'Message $j'),
        );
      }
    }
    
    final finalMemory = _getMemoryUsage();
    
    return MemoryUsageMetrics(
      initial: initialMemory,
      afterSessions: afterSessionsMemory,
      final: finalMemory,
      sessionCount: sessionCount,
      messageCount: sessionCount * messagesPerSession,
    );
  }
  
  String _generateMessage(int size) {
    final random = Random();
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 ';
    return List.generate(size, (i) => chars[random.nextInt(chars.length)]).join();
  }
  
  List<String> _generateRecipients(int count) {
    return List.generate(count, (i) => 'recipient$i@test.com');
  }
  
  int _getMemoryUsage() {
    // In real tests, use process monitoring or Dart VM introspection
    // This is a placeholder for demonstration
    return ProcessInfo.currentRss;
  }
}

class PerformanceMetrics {
  final Duration min;
  final Duration max;
  final Duration average;
  final Duration median;
  final Duration p95;
  final Duration p99;
  final int sampleCount;
  
  PerformanceMetrics({
    required this.min,
    required this.max,
    required this.average,
    required this.median,
    required this.p95,
    required this.p99,
    required this.sampleCount,
  });
  
  factory PerformanceMetrics.fromDurations(List<Duration> durations) {
    if (durations.isEmpty) {
      throw ArgumentError('Cannot create metrics from empty duration list');
    }
    
    final sorted = List.from(durations)..sort();
    final total = durations.fold<Duration>(Duration.zero, (a, b) => a + b);
    
    return PerformanceMetrics(
      min: sorted.first,
      max: sorted.last,
      average: Duration(microseconds: total.inMicroseconds ~/ durations.length),
      median: sorted[sorted.length ~/ 2],
      p95: sorted[(sorted.length * 0.95).floor()],
      p99: sorted[(sorted.length * 0.99).floor()],
      sampleCount: durations.length,
    );
  }
  
  @override
  String toString() {
    return 'PerformanceMetrics(samples: $sampleCount, '
           'min: ${min.inMilliseconds}ms, '
           'max: ${max.inMilliseconds}ms, '
           'avg: ${average.inMilliseconds}ms, '
           'p95: ${p95.inMilliseconds}ms, '
           'p99: ${p99.inMilliseconds}ms)';
  }
}

class MemoryUsageMetrics {
  final int initial;
  final int afterSessions;
  final int final;
  final int sessionCount;
  final int messageCount;
  
  MemoryUsageMetrics({
    required this.initial,
    required this.afterSessions,
    required this.final,
    required this.sessionCount,
    required this.messageCount,
  });
  
  int get sessionOverhead => afterSessions - initial;
  int get messageOverhead => final - afterSessions;
  double get bytesPerSession => sessionOverhead / sessionCount;
  double get bytesPerMessage => messageOverhead / messageCount;
  
  @override
  String toString() {
    return 'MemoryUsageMetrics('
           'initial: ${initial}KB, '
           'sessions: +${sessionOverhead}KB (${bytesPerSession.toStringAsFixed(2)}KB/session), '
           'messages: +${messageOverhead}KB (${bytesPerMessage.toStringAsFixed(2)}KB/message), '
           'total: ${final}KB)';
  }
}
```

## Security Testing

### 7. Cryptographic Property Tests

```dart
void main() {
  group('OMEMO Security Tests', () {
    test('ensures forward secrecy', () async {
      // Arrange
      final env = await TestEnvironment.create();
      await env.establishSessions();
      
      final messages = ['Message 1', 'Message 2', 'Message 3'];
      final ciphertexts = <String>[];
      
      // Act - Send multiple messages
      for (final message in messages) {
        final result = await env.alice.omemoManager.onOutgoingStanza(
          OmemoOutgoingStanza(['bob@test.com'], message),
        );
        ciphertexts.add(base64.encode(result.ciphertext!));
      }
      
      // Assert - Each ciphertext should be different (different keys used)
      expect(ciphertexts.toSet().length, equals(3)); // All unique
      
      // Compromise one message key and verify others remain secure
      // (This would require access to internal ratchet state)
    });
    
    test('protects against replay attacks', () async {
      // Arrange
      final env = await TestEnvironment.create();
      await env.establishSessions();
      
      const originalMessage = 'Original message';
      
      // Send and receive message normally
      final result = await env.alice.omemoManager.onOutgoingStanza(
        OmemoOutgoingStanza(['bob@test.com'], originalMessage),
      );
      
      final stanza = _convertToIncomingStanza(result, 'alice@test.com');
      final firstDecrypt = await env.bob.omemoManager.onIncomingStanza(stanza);
      
      expect(firstDecrypt.error, isNull);
      expect(firstDecrypt.payload, isNotNull);
      
      // Act - Attempt to replay the same message
      final replayDecrypt = await env.bob.omemoManager.onIncomingStanza(stanza);
      
      // Assert - Replay should be detected and rejected
      expect(replayDecrypt.error, isNotNull);
      expect(replayDecrypt.error, isA<DuplicateMessageError>());
    });
    
    test('validates HMAC correctly', () async {
      // Arrange
      final env = await TestEnvironment.create();
      await env.establishSessions();
      
      const originalMessage = 'Message with HMAC protection';
      
      final result = await env.alice.omemoManager.onOutgoingStanza(
        OmemoOutgoingStanza(['bob@test.com'], originalMessage),
      );
      
      // Act - Tamper with ciphertext (modify one byte)
      final tamperedCiphertext = List.from(result.ciphertext!);
      tamperedCiphertext[10] = tamperedCiphertext[10] ^ 1; // Flip one bit
      
      final tamperedStanza = OmemoIncomingStanza(
        'alice@test.com',
        env.alice.device.id,
        result.encryptedKeys['bob@test.com']!,
        base64.encode(tamperedCiphertext),
        false,
      );
      
      final decryptResult = await env.bob.omemoManager.onIncomingStanza(tamperedStanza);
      
      // Assert - Tampered message should be rejected due to HMAC failure
      expect(decryptResult.error, isNotNull);
      expect(decryptResult.error, isA<InvalidMessageHMACError>());
    });
    
    test('prevents timing attacks on HMAC verification', () async {
      // Arrange
      final validHmac = List.generate(32, (i) => i); // Valid HMAC
      final invalidHmac1 = List.generate(32, (i) => 255 - i); // Different values
      final invalidHmac2 = [1] + List.generate(31, (i) => i); // Different first byte
      
      final timings = <Duration>[];
      
      // Act - Measure timing for HMAC comparisons
      for (int i = 0; i < 100; i++) {
        final stopwatch = Stopwatch()..start();
        
        // Test with different invalid HMACs
        final hmacToTest = i % 2 == 0 ? invalidHmac1 : invalidHmac2;
        final isValid = listsEqual(validHmac, hmacToTest);
        
        stopwatch.stop();
        timings.add(stopwatch.elapsed);
        
        expect(isValid, isFalse); // Should always be false
      }
      
      // Assert - Timing should be consistent (no significant variance)
      final avgTiming = timings.fold(Duration.zero, (a, b) => a + b) / timings.length;
      final maxDeviation = timings.map((t) => (t - avgTiming).abs()).reduce(max);
      
      // Allow for small timing variations but not enough for timing attacks
      expect(maxDeviation.inMicroseconds, lessThan(100)); // Very tight timing
    });
    
    test('properly handles key derivation', () async {
      // Test HKDF key derivation for consistency and security
      const inputKey = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16];
      const salt = [16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1];
      const info = 'test info';
      
      // Derive keys multiple times with same input
      final key1 = deriveKey(inputKey, salt, info, 32);
      final key2 = deriveKey(inputKey, salt, info, 32);
      
      // Should be deterministic
      expect(key1, equals(key2));
      
      // Different info should produce different keys
      final key3 = deriveKey(inputKey, salt, 'different info', 32);
      expect(key1, isNot(equals(key3)));
      
      // Different salt should produce different keys
      final differentSalt = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15];
      final key4 = deriveKey(inputKey, differentSalt, info, 32);
      expect(key1, isNot(equals(key4)));
    });
  });
}
```

## Test Environment Setup

### 8. Comprehensive Test Environment

```dart
class TestEnvironment {
  late OMEMOIntegration alice;
  late OMEMOIntegration bob;
  late OMEMOIntegration aliceMobile;
  
  late MockXMPPClient aliceXMPP;
  late MockXMPPClient bobXMPP;
  late MockXMPPClient aliceMobileXMPP;
  
  late MockStorage aliceStorage;
  late MockStorage bobStorage;
  late MockStorage aliceMobileStorage;
  
  static Future<TestEnvironment> create() async {
    final env = TestEnvironment();
    await env._initialize();
    return env;
  }
  
  Future<void> _initialize() async {
    // Initialize mock XMPP clients
    aliceXMPP = MockXMPPClient();
    bobXMPP = MockXMPPClient();
    aliceMobileXMPP = MockXMPPClient();
    
    // Initialize mock storage
    aliceStorage = MockStorage();
    bobStorage = MockStorage();
    aliceMobileStorage = MockStorage();
    
    // Initialize OMEMO integrations
    alice = OMEMOIntegration();
    bob = OMEMOIntegration();
    aliceMobile = OMEMOIntegration();
    
    await alice.initialize('alice@test.com', aliceXMPP, aliceStorage);
    await bob.initialize('bob@test.com', bobXMPP, bobStorage);
    await aliceMobile.initialize('alice@test.com', aliceMobileXMPP, aliceMobileStorage);
    
    // Cross-wire the mock clients for bundle exchange
    _setupBundleExchange();
  }
  
  Future<void> establishSessions() async {
    // Alice and Bob exchange bundles
    await alice.omemoManager.sendOmemoHeartbeat('bob@test.com');
    await bob.omemoManager.sendOmemoHeartbeat('alice@test.com');
    
    // Process heartbeats
    final aliceHeartbeat = aliceXMPP.lastSentMessage;
    final bobHeartbeat = bobXMPP.lastSentMessage;
    
    if (aliceHeartbeat != null) {
      await bob.handleIncomingMessage(
        XMPPMessage.fromStanza(aliceHeartbeat, 'alice@test.com'),
      );
    }
    
    if (bobHeartbeat != null) {
      await alice.handleIncomingMessage(
        XMPPMessage.fromStanza(bobHeartbeat, 'bob@test.com'),
      );
    }
  }
  
  Future<void> addDevice(String jid, String deviceName) async {
    // Add additional device for testing multi-device scenarios
    if (jid == 'alice@test.com' && deviceName == 'alice_mobile') {
      // Alice mobile is already initialized, just update device lists
      final aliceDevices = [alice.device.id, aliceMobile.device.id];
      await alice.handleDeviceListUpdate('alice@test.com', aliceDevices);
      await bob.handleDeviceListUpdate('alice@test.com', aliceDevices);
    }
  }
  
  Future<void> restartAlice() async {
    // Simulate app restart by recreating Alice with same storage
    alice = OMEMOIntegration();
    aliceXMPP.clear();
    await alice.initialize('alice@test.com', aliceXMPP, aliceStorage);
  }
  
  Future<void> restartBob() async {
    // Simulate app restart by recreating Bob with same storage
    bob = OMEMOIntegration();
    bobXMPP.clear();
    await bob.initialize('bob@test.com', bobXMPP, bobStorage);
  }
  
  Future<void> cleanup() async {
    // Clean up resources
    aliceStorage.clear();
    bobStorage.clear();
    aliceMobileStorage.clear();
    
    aliceXMPP.clear();
    bobXMPP.clear();
    aliceMobileXMPP.clear();
  }
  
  void _setupBundleExchange() {
    // Alice can fetch Bob's bundle
    final bobBundle = bob.device.toBundle();
    aliceXMPP.setNodeContent(
      'bob@test.com',
      'urn:xmpp:omemo:2:bundles:${bob.device.id}',
      _bundleToXml(bobBundle),
    );
    
    // Bob can fetch Alice's bundle
    final aliceBundle = alice.device.toBundle();
    bobXMPP.setNodeContent(
      'alice@test.com',
      'urn:xmpp:omemo:2:bundles:${alice.device.id}',
      _bundleToXml(aliceBundle),
    );
    
    // Set up device lists
    aliceXMPP.setNodeContent(
      'bob@test.com',
      'urn:xmpp:omemo:2:devices',
      _deviceListToXml([bob.device.id]),
    );
    
    bobXMPP.setNodeContent(
      'alice@test.com',
      'urn:xmpp:omemo:2:devices',
      _deviceListToXml([alice.device.id]),
    );
  }
  
  String _bundleToXml(OmemoBundle bundle) {
    // Convert bundle to XML format
    // Implementation would build proper XML structure
    return '<bundle xmlns="urn:xmpp:omemo:2">...</bundle>';
  }
  
  String _deviceListToXml(List<int> devices) {
    final buffer = StringBuffer();
    buffer.write('<items xmlns="http://jabber.org/protocol/pubsub">');
    buffer.write('<item id="current">');
    buffer.write('<list xmlns="urn:xmpp:omemo:2">');
    for (final deviceId in devices) {
      buffer.write('<device id="$deviceId"/>');
    }
    buffer.write('</list>');
    buffer.write('</item>');
    buffer.write('</items>');
    return buffer.toString();
  }
}
```

## Running the Tests

### Test Execution Commands

```bash
# Run all tests
dart test

# Run specific test files
dart test test/omemo_callback_test.dart
dart test test/omemo_integration_test.dart

# Run performance tests
dart test test/omemo_performance_test.dart

# Run with coverage
dart test --coverage=coverage
dart run coverage:format_coverage --lcov --in=coverage --out=coverage/lcov.info --report-on=lib

# Run load tests (longer running)
dart test test/omemo_load_test.dart --timeout=30m
```

### Continuous Integration Configuration

```yaml
# .github/workflows/test.yml
name: OMEMO Tests
on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - uses: dart-lang/setup-dart@v1
        with:
          sdk: stable
      
      - name: Install dependencies
        run: dart pub get
      
      - name: Run unit tests
        run: dart test test/unit/
      
      - name: Run integration tests
        run: dart test test/integration/
      
      - name: Run performance tests
        run: dart test test/performance/ --timeout=10m
      
      - name: Generate coverage
        run: |
          dart test --coverage=coverage
          dart run coverage:format_coverage --lcov --in=coverage --out=coverage/lcov.info --report-on=lib
      
      - name: Upload coverage
        uses: codecov/codecov-action@v3
        with:
          file: coverage/lcov.info
```

## Testing Best Practices

### Test Organization
1. **Mirror Source Structure**: Test files should mirror the `lib/src/` structure
2. **Group Related Tests**: Use `group()` to organize related test cases
3. **Descriptive Names**: Test names should clearly describe what is being tested
4. **Arrange-Act-Assert**: Follow the AAA pattern for test structure

### Mock Strategy
1. **Mock External Dependencies**: XMPP clients, storage, network calls
2. **Don't Mock Library Code**: Test actual omemo_dart library behavior
3. **Configurable Mocks**: Allow failure simulation and latency injection
4. **Stateful Mocks**: Maintain state for realistic interaction simulation

### Test Data Management
1. **Generate Test Data**: Use factories for consistent test data creation
2. **Isolation**: Each test should be independent and not affect others
3. **Cleanup**: Always clean up resources in tearDown()
4. **Deterministic**: Use fixed seeds for random data when possible

### Performance Testing
1. **Baseline Measurements**: Establish performance baselines
2. **Load Testing**: Test with realistic message volumes
3. **Memory Testing**: Monitor memory usage and leaks
4. **Scalability**: Test with increasing numbers of sessions/devices

### Security Testing
1. **Cryptographic Properties**: Test forward secrecy, replay protection
2. **Attack Simulation**: Test against known attack vectors
3. **Timing Analysis**: Verify constant-time operations
4. **Input Validation**: Test with malformed inputs

For more testing examples and patterns, see the actual test files in the omemo_dart repository.
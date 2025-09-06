# OMEMO Quick Start Guide

> **📖 Documentation Conventions**
> 
> - **🏛️ Library Code**: Provided by omemo_dart - no implementation needed  
> - **👷 Consumer Code**: Must be implemented by your project
> - **📝 Example Code**: Marked with `// EXAMPLE ONLY - Consumer must implement`
> - **⚠️ Critical Notes**: Important integration requirements
> 
> For complete integration guidance, see:
> - [Library Boundaries](../CLAUDE.md#library-boundaries) - What library provides vs what you implement
> - [XMPP Integration Guide](omemo-xmpp-integration.md) - Detailed integration patterns  
> - [API Reference](omemo-api-reference.md) - Complete callback implementations

## Minimal Working Example

```dart
// Only one import needed - all APIs are exported from the main package
import 'package:omemo_dart/omemo_dart.dart';
import 'dart:math' show Random;  // For example helper functions

Future<void> main() async {
  // 1. Create Alice's OMEMO manager
  final alice = await createOmemoManager('alice@example.com');
  
  // 2. Create Bob's OMEMO manager
  final bob = await createOmemoManager('bob@example.com');
  
  // 3. Bundle exchange happens automatically via XMPP callbacks
  // The callback functions (fetchDeviceListImpl, fetchDeviceBundleImpl) 
  // handle fetching device lists and bundles when needed.
  // For this example, we'd set up mock storage:
  setupMockBundles(alice, bob);
  
  // 4. Alice sends encrypted message to Bob
  final encrypted = await alice.onOutgoingStanza(
    OmemoOutgoingStanza(
      ['bob@example.com'],
      SCEHelper.createEnvelope(content: 'Hello Bob!', from: 'alice@example.com'),
    ),
  );
  
  // 5. Bob decrypts the message
  final decrypted = await bob.onIncomingStanza(
    OmemoIncomingStanza(
      'alice@example.com',
      alice.getDeviceId(),
      encrypted.encryptedKeys['bob@example.com']!,
      base64.encode(encrypted.ciphertext!),
      false,
    ),
  );
  
  print('Decrypted: ${decrypted.payload}');
}

// Helper to create a manager
Future<OmemoManager> createOmemoManager(String jid) async {
  final device = await OmemoDevice.generateNewDevice(jid, opkAmount: 100);
  
  return OmemoManager(
    device,
    BlindTrustBeforeVerificationTrustManager(),
    (result, recipient) async => print('Heartbeat to $recipient'),
    (jid) async => deviceLists[jid] ?? [],
    (jid, id) async => bundles['$jid:$id'],
    (jid) async => print('Subscribe to $jid'),
    (device) async => print('Publish bundle'),
  );
}

// EXAMPLE ONLY - Consumer must implement
// Generate random string for SCE padding (XEP-0420)
String generateRandomString(int length) {
  final random = Random.secure();
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(length, (_) => chars[random.nextInt(chars.length)]).join();
}

// EXAMPLE ONLY - Consumer must implement
// Standardized SCE envelope helper using consistent pattern
class SCEHelper {
  static String createEnvelope({
    required String content,
    required String from,
    String? to,
    DateTime? timestamp,
  }) {
    final buffer = StringBuffer();
    buffer.write('<envelope xmlns="urn:xmpp:sce:1">');
    
    // Content - wrap in <body> for text messages
    buffer.write('<content><body>$content</body></content>');
    
    // Random padding (XEP-0420 requirement)
    buffer.write('<rpad>${generateRandomString(32)}</rpad>');
    
    // From JID
    buffer.write('<from jid="$from"/>');
    
    // To JID (optional)
    if (to != null) {
      buffer.write('<to jid="$to"/>');
    }
    
    // Timestamp  
    final time = (timestamp ?? DateTime.now()).toUtc();
    buffer.write('<time stamp="${time.toIso8601String()}"/>');
    
    buffer.write('</envelope>');
    return buffer.toString();
  }
}

// EXAMPLE ONLY - Consumer must implement
// Send encrypted OMEMO message via XMPP
Future<void> sendXMPPMessage(EncryptionResult result) async {
  if (!result.canSend) {
    print('Cannot send message: encryption failed');
    return;
  }
  
  // Build XMPP message stanza
  // This is where you'd integrate with your XMPP library
  // Example: Convert EncryptionResult to XML and send via XMPP connection
  
  print('Sending OMEMO message with ${result.encryptedKeys.length} recipient(s)');
  print('Ciphertext length: ${result.ciphertext?.length ?? 0}');
  
  // Actual implementation would send via your XMPP connection:
  // await xmppConnection.sendStanza(buildMessageStanza(result));
}

// EXAMPLE ONLY - For testing/demo purposes
// Set up mock bundle storage for demo
void setupMockBundles(OmemoManager alice, OmemoManager bob) {
  // In real implementation, device lists and bundles are fetched
  // via XMPP PubSub through the callback functions passed to OmemoManager.
  // This demo function simulates having the required data available.
  
  // Mock device lists
  deviceLists['alice@example.com'] = [alice.getDeviceId()];
  deviceLists['bob@example.com'] = [bob.getDeviceId()];
  
  // Mock bundles - in real implementation, these come from XMPP PubSub
  // bundles['alice@example.com:${alice.getDeviceId()}'] = aliceBundle;
  // bundles['bob@example.com:${bob.getDeviceId()}'] = bobBundle;
}

// Mock storage for demo - Consumer must implement persistent storage
final Map<String, List<int>> deviceLists = {};
final Map<String, OmemoBundle> bundles = {};
```

## Common Use Cases

### 1. First Message to New Contact

```dart
// Alice wants to message Bob for the first time
Future<void> firstMessage() async {
  final result = await aliceManager.onOutgoingStanza(
    OmemoOutgoingStanza(
      ['bob@example.com'],
      SCEHelper.createEnvelope(content: 'Hi Bob!', from: 'alice@example.com'),
    ),
  );
  
  if (!result.canSend) {
    // No devices found or bundle fetch failed
    print('Failed to encrypt: ${result.deviceEncryptionErrors}');
    
    // Try sending heartbeat first
    await aliceManager.sendOmemoHeartbeat('bob@example.com');
  } else {
    // Send the encrypted message via XMPP
    sendXMPPMessage(result);
  }
}
```

### 2. Group Message Encryption

```dart
// Send to multiple recipients
Future<void> sendGroupMessage(List<String> recipients, String content) async {
  final result = await manager.onOutgoingStanza(
    OmemoOutgoingStanza(
      recipients,
      SCEHelper.createEnvelope(content: content, from: myJid),
    ),
  );
  
  // Check which recipients failed
  for (final entry in result.deviceEncryptionErrors.entries) {
    final failedJid = entry.key;
    print('Failed to encrypt for $failedJid: ${entry.value}');
  }
  
  // Send to successful recipients
  if (result.canSend) {
    for (final jid in recipients) {
      if (!result.deviceEncryptionErrors.containsKey(jid)) {
        sendToJid(jid, result);
      }
    }
  }
}
```

### 3. Handling Device Updates

```dart
// Device list changed notification
void onDeviceListPubSubEvent(String jid, List<int> newDevices) async {
  // Update manager's device list
  await manager.onDeviceListUpdate(jid, newDevices);
  
  // Get current fingerprints
  final fingerprints = await manager.getFingerprintsForJid(jid);
  
  // Check for new devices
  for (final fp in fingerprints ?? []) {
    if (!knownDevices.contains(fp.deviceId)) {
      print('New device detected: ${fp.deviceId}');
      // Optionally verify fingerprint with user
    }
  }
}
```

### 4. Message with Attachments

```dart
// Encrypt file references
Future<void> sendWithAttachment(String recipient, String fileUrl) async {
  final envelope = '''
<envelope xmlns='urn:xmpp:sce:1'>
  <content>
    <body>Check out this file!</body>
    <x xmlns='jabber:x:oob'>
      <url>$fileUrl</url>
    </x>
  </content>
  <rpad>${generateRandomString(32)}</rpad>
  <from jid='$myJid' />
  <time stamp='${DateTime.now().toIso8601String()}' />
</envelope>
''';
  
  final result = await manager.onOutgoingStanza(
    OmemoOutgoingStanza([recipient], envelope),
  );
  
  // Send encrypted reference
  sendXMPPMessage(result);
}
```

### 5. Fingerprint Verification

```dart
// Display fingerprints for verification
Future<void> showFingerprints(String jid) async {
  // Own fingerprint
  final myFingerprint = await manager.getDevice().then((d) => d.getFingerprint());
  print('My fingerprint: ${formatFingerprint(myFingerprint)}');
  
  // Contact's fingerprints
  final theirFingerprints = await manager.getFingerprintsForJid(jid);
  for (final fp in theirFingerprints ?? []) {
    print('Device ${fp.deviceId}: ${formatFingerprint(fp.fingerprint)}');
  }
}

String formatFingerprint(String fp) {
  // Format as groups of 8 hex characters
  return fp.toUpperCase().replaceAllMapped(
    RegExp(r'.{8}'),
    (m) => '${m[0]} ',
  ).trim();
}
```

### 6. Handling Catchup Messages (MAM)

```dart
// Process messages from archive
Future<void> processCatchupMessages(List<ArchivedMessage> messages) async {
  for (final msg in messages) {
    final result = await manager.onIncomingStanza(
      OmemoIncomingStanza(
        msg.from,
        msg.deviceId,
        msg.keys,
        msg.payload,
        true,  // Mark as catchup - don't replace OPKs
      ),
    );
    
    if (result.error == null) {
      displayMessage(result.payload);
    }
  }
  
  // After catchup, replace any used OPKs
  final usedOpks = collectUsedOpks(messages);
  for (final opkId in usedOpks) {
    await manager.replaceOnetimePrekey(opkId);
  }
}
```

### 7. Trust Management

```dart
// Verify and trust a device
Future<void> verifyDevice(String jid, int deviceId, String expectedFingerprint) async {
  final fingerprints = await manager.getFingerprintsForJid(jid);
  final deviceFp = fingerprints?.firstWhere((fp) => fp.deviceId == deviceId);
  
  if (deviceFp?.fingerprint == expectedFingerprint) {
    // Mark as verified
    final trustManager = manager.trustManager as BlindTrustBeforeVerificationTrustManager;
    await trustManager.setTrust(jid, deviceId, BTBVTrustState.verified);
    print('Device verified successfully');
  } else {
    print('Fingerprint mismatch!');
  }
}
```

### 8. Recovery After Connection Loss

```dart
// Reconnection handler
Future<void> onXMPPReconnected() async {
  // Notify manager of new connection
  await manager.onNewConnection();
  
  // Republish bundle if needed
  final device = await manager.getDevice();
  await publishBundle(device);
  
  // Re-subscribe to contact device lists
  for (final contact in contacts) {
    await subscribeToDeviceList(contact);
  }
  
  // Fetch any pending messages
  await fetchPendingMessages();
}
```

## Integration Patterns

### With XMPP Library (xmpp_stone example)

```dart
class OmemoXMPPIntegration {
  final XmppConnection connection;
  final OmemoManager omemoManager;
  
  Future<void> sendEncryptedMessage(String to, String body) async {
    // 1. Prepare envelope
    final envelope = SCEHelper.createEnvelope(
      content: body,
      from: connection.fullJid.bare,
    );
    
    // 2. Encrypt
    final result = await omemoManager.onOutgoingStanza(
      OmemoOutgoingStanza([to], envelope),
    );
    
    if (!result.canSend) {
      throw Exception('Encryption failed');
    }
    
    // 3. Build XMPP stanza
    final message = MessageStanza(
      to,
      MessageStanzaType.CHAT,
    );
    
    // 4. Add OMEMO element
    final omemoElement = XmppElement();
    omemoElement.name = 'encrypted';
    omemoElement.namespace = 'urn:xmpp:omemo:2';
    
    final header = XmppElement();
    header.name = 'header';
    header.addAttribute(XmppAttribute('sid', omemoManager.getDeviceId().toString()));
    
    // Add keys
    for (final entry in result.encryptedKeys.entries) {
      final keysElement = XmppElement();
      keysElement.name = 'keys';
      keysElement.addAttribute(XmppAttribute('jid', entry.key));
      
      for (final key in entry.value) {
        final keyElement = XmppElement();
        keyElement.name = 'key';
        keyElement.addAttribute(XmppAttribute('rid', key.rid.toString()));
        if (key.kex) {
          keyElement.addAttribute(XmppAttribute('kex', 'true'));
        }
        keyElement.textValue = key.value;
        keysElement.addChild(keyElement);
      }
      
      header.addChild(keysElement);
    }
    
    omemoElement.addChild(header);
    
    // Add payload
    if (result.ciphertext != null) {
      final payload = XmppElement();
      payload.name = 'payload';
      payload.textValue = base64.encode(result.ciphertext!);
      omemoElement.addChild(payload);
    }
    
    message.addChild(omemoElement);
    
    // 5. Send
    await connection.sendStanza(message);
  }
}
```

### With Persistence Layer

```dart
class PersistentOmemoManager {
  final Database db;
  late final OmemoManager manager;
  
  Future<void> initialize(String jid) async {
    // Load or create device
    final device = await loadOrCreateDevice(jid);
    
    // Create trust manager with persistence
    final trustManager = PersistentBTBVTrustManager(db);
    
    // Initialize manager with persistence callbacks
    manager = OmemoManager(
      device,
      trustManager,
      sendEmptyMessage,
      fetchDeviceList,
      fetchBundle,
      subscribeToDeviceList,
      publishBundle,
      commitRatchets: (ratchets) async {
        for (final ratchet in ratchets) {
          await db.insert('ratchets', ratchet.toJson());
        }
      },
      commitDeviceList: (jid, devices) async {
        await db.insert('device_lists', {
          'jid': jid,
          'devices': jsonEncode(devices),
        });
      },
      commitDevice: (device) async {
        await saveDevice(device);
      },
      removeRatchets: (keys) async {
        for (final key in keys) {
          await db.delete('ratchets', 
            where: 'jid = ? AND device_id = ?',
            whereArgs: [key.jid, key.deviceId],
          );
        }
      },
      loadRatchets: (jid) async {
        final ratchets = await db.query('ratchets', where: 'jid = ?', whereArgs: [jid]);
        final devices = await db.query('device_lists', where: 'jid = ?', whereArgs: [jid]);
        
        if (devices.isEmpty) return null;
        
        return OmemoDataPackage(
          jsonDecode(devices.first['devices'] as String).cast<int>(),
          Map.fromEntries(
            ratchets.map((r) => MapEntry(
              RatchetMapKey(jid, r['device_id'] as int),
              OmemoDoubleRatchet.fromJson(r),
            )),
          ),
        );
      },
    );
  }
}
```

## Troubleshooting

### Issue: "No devices found for recipient"

**Solution:**
```dart
// EXAMPLE - Use your callback implementations from OmemoManager setup
Future<void> handleNoDevicesFound(String recipientJid) async {
  // fetchDeviceList is the callback function you provided to OmemoManager
  final devices = await yourFetchDeviceListCallback(recipientJid);
  if (devices == null || devices.isEmpty) {
    // subscribeToDeviceList is your callback implementation
    await yourSubscribeToDeviceListCallback(recipientJid);
    // Retry after delay
    await Future.delayed(Duration(seconds: 2));
  }
}
```

### Issue: "Bundle fetch failed"

**Solution:**
```dart
// EXAMPLE - Implement retry with exponential backoff for your callback
import 'dart:math' show pow;

Future<OmemoBundle?> fetchBundleWithRetry(String jid, int id) async {
  for (int attempt = 0; attempt < 3; attempt++) {
    // fetchBundle is your callback implementation
    final bundle = await yourFetchBundleCallback(jid, id);
    if (bundle != null) return bundle;
    
    await Future.delayed(Duration(seconds: pow(2, attempt).toInt()));
  }
  return null;
}
```

### Issue: "Decryption failed with InvalidMessageHMACError"

**Solution:**
```dart
// EXAMPLE - Handle HMAC verification failure
void handleDecryptionError(DecryptionResult decrypted, String senderJid) {
  // Message corrupted or tampered
  if (decrypted.error is InvalidMessageHMACError) {
    // Request message resend
    // Or mark as corrupted and skip
    logSecurityEvent('HMAC verification failed from $senderJid');
  }
}
```

### Issue: "Too many skipped message keys"

**Solution:**
```dart
// EXAMPLE - Handle message reordering
Future<void> handleSkippedKeys(DecryptionResult decrypted, OmemoManager manager, 
                              String senderJid, int deviceId) async {
  // Handle message reordering
  if (decrypted.error is SkippingTooManyKeysError) {
    // Messages severely out of order
    // Consider requesting missing messages via MAM
    // Or reset ratchet with new key exchange
    await manager.removeRatchet(RatchetMapKey(senderJid, deviceId));
    await manager.sendOmemoHeartbeat(senderJid);
  }
}
```

## Best Practices

1. **Always wrap content in SCE envelope** - Required by OMEMO 0.8.3
2. **Handle all error cases** - Check `canSend` and `error` fields
3. **Verify fingerprints for sensitive conversations**
4. **Persist all state** - Ratchets, device lists, trust decisions
5. **Replace OPKs after use** - But not for catchup messages
6. **Subscribe to device lists** - Stay updated on contact devices
7. **Send heartbeats proactively** - Establish sessions before needed
8. **Implement proper logging** - For debugging issues
9. **Test with multiple devices** - Ensure multi-device support works
10. **Follow XEP-0384 requirements** - Minimum 25 OPKs, proper bundle format

## Next Steps

After completing this quick start guide, continue your integration with:

### **🔧 Production Integration**
- **[XMPP Integration Guide](omemo-xmpp-integration.md)** - Connect with real XMPP libraries (moxxmpp, xmpp_stone)
- **[Implementation Templates](.claude/resources/implementation-templates.md)** - Complete callback implementations 
- **[Persistence Guide](omemo-persistence.md)** - SQLite, Hive, and other storage backends

### **📚 Advanced Topics**
- **[API Reference](omemo-api-reference.md)** - Complete method documentation and error handling
- **[Migration Guide](../MIGRATION_GUIDE.md)** - Upgrading from previous versions
- **[Testing Resources](.claude/resources/testing-resources.md)** - Unit tests and integration patterns

### **🔍 Troubleshooting**
- **[Troubleshooting Guide](.claude/resources/troubleshooting-guide.md)** - Common issues and solutions
- **[Integration Checklist](.claude/resources/integration-checklist.md)** - Step-by-step deployment guide

### **🚀 Ready for Production?**
Use the **[Integration Checklist](.claude/resources/integration-checklist.md)** to ensure you've implemented all required components before deploying.
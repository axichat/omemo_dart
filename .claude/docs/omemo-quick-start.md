# OMEMO Quick Start Guide

## Minimal Working Example

```dart
import 'package:omemo_dart/omemo_dart.dart';

Future<void> main() async {
  // 1. Create Alice's OMEMO manager
  final alice = await createOmemoManager('alice@example.com');
  
  // 2. Create Bob's OMEMO manager
  final bob = await createOmemoManager('bob@example.com');
  
  // 3. Wire up bundle exchange (normally done via XMPP)
  await exchangeBundles(alice, bob);
  
  // 4. Alice sends encrypted message to Bob
  final encrypted = await alice.onOutgoingStanza(
    OmemoOutgoingStanza(
      ['bob@example.com'],
      wrapInSCE('Hello Bob!', 'alice@example.com'),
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

// Helper to wrap content in SCE envelope
String wrapInSCE(String content, String from) {
  return '''
<envelope xmlns='urn:xmpp:sce:1'>
  <content>
    <body>$content</body>
  </content>
  <rpad>${generateRandomString(32)}</rpad>
  <from jid='$from' />
  <time stamp='${DateTime.now().toIso8601String()}' />
</envelope>
''';
}
```

## Common Use Cases

### 1. First Message to New Contact

```dart
// Alice wants to message Bob for the first time
Future<void> firstMessage() async {
  final result = await aliceManager.onOutgoingStanza(
    OmemoOutgoingStanza(
      ['bob@example.com'],
      wrapInSCE('Hi Bob!', 'alice@example.com'),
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
      wrapInSCE(content, myJid),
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
    final envelope = wrapInSCE(body, connection.fullJid.bare);
    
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
// Ensure device list is fetched
final devices = await fetchDeviceList(recipientJid);
if (devices == null || devices.isEmpty) {
  // Subscribe to device list and wait
  await subscribeToDeviceList(recipientJid);
  // Retry after delay
}
```

### Issue: "Bundle fetch failed"

**Solution:**
```dart
// Implement retry with exponential backoff
Future<OmemoBundle?> fetchBundleWithRetry(String jid, int id) async {
  for (int attempt = 0; attempt < 3; attempt++) {
    final bundle = await fetchBundle(jid, id);
    if (bundle != null) return bundle;
    
    await Future.delayed(Duration(seconds: pow(2, attempt)));
  }
  return null;
}
```

### Issue: "Decryption failed with InvalidMessageHMACError"

**Solution:**
```dart
// Message corrupted or tampered
if (decrypted.error is InvalidMessageHMACError) {
  // Request message resend
  // Or mark as corrupted and skip
  logSecurityEvent('HMAC verification failed from $senderJid');
}
```

### Issue: "Too many skipped message keys"

**Solution:**
```dart
// Handle message reordering
if (decrypted.error is SkippingTooManyKeysError) {
  // Messages severely out of order
  // Consider requesting missing messages via MAM
  // Or reset ratchet with new key exchange
  await manager.removeRatchet(RatchetMapKey(senderJid, deviceId));
  await manager.sendOmemoHeartbeat(senderJid);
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
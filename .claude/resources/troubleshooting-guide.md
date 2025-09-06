# OMEMO Troubleshooting Guide

Comprehensive troubleshooting guide for common OMEMO integration issues, debugging steps, and solutions.

## Quick Diagnostic Checklist

Before diving into specific issues, run through this quick checklist:

### ✅ Basic Setup Verification
- [ ] Using only `import 'package:omemo_dart/omemo_dart.dart';` (no `/src/` imports)
- [ ] All required callback functions implemented
- [ ] XMPP client properly connected and authenticated
- [ ] Device bundle published to PubSub successfully
- [ ] Persistence callbacks configured (if using persistence)
- [ ] Trust manager properly initialized

### 🔍 Enable Detailed Logging
```dart
import 'package:logging/logging.dart';

void setupOMEMOLogging() {
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    print('[${record.level.name}] ${record.time}: ${record.loggerName}: ${record.message}');
    if (record.error != null) {
      print('  Error: ${record.error}');
    }
    if (record.stackTrace != null) {
      print('  Stack: ${record.stackTrace}');
    }
  });
}
```

## Common Issues and Solutions

### 1. Import and Dependency Issues

#### ❌ Problem: Import Errors
```
Error: The library 'package:omemo_dart/src/...' is internal and cannot be imported.
```

**Solution:**
```dart
// ✅ CORRECT - Use only main import
import 'package:omemo_dart/omemo_dart.dart';

// ❌ WRONG - Don't import from /src/
import 'package:omemo_dart/src/omemo/omemo.dart'; // This will fail
```

#### ❌ Problem: Undefined Functions
```
Error: Method 'generateRandomString' isn't defined for the class.
Error: Method 'sendXMPPMessage' isn't defined for the class.
```

**Root Cause:** These are example functions from documentation, not library functions.

**Solution:** Implement these functions in your project:
```dart
// CONSUMER IMPLEMENTATION - Not provided by library
String generateRandomString(int length) {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  final random = Random.secure();
  return List.generate(length, (index) => chars[random.nextInt(chars.length)]).join();
}

Future<void> sendXMPPMessage(EncryptionResult result) async {
  // Implement using your XMPP client
  final stanza = result.buildMessageStanza(
    fromJid: myJid,
    toJid: recipientJid,
    messageId: generateMessageId(),
  );
  await xmppClient.sendStanza(stanza);
}
```

### 2. Session Establishment Issues

#### ❌ Problem: No Key Material Available
```
OmemoError: NoKeyMaterialAvailableError - Cannot encrypt, no session established
```

**Diagnosis Steps:**
1. Check if device bundle is published
2. Verify bundle fetching works
3. Check trust manager settings
4. Verify device list exchange

**Solution:**
```dart
// 1. Verify bundle publishing
try {
  await publishDeviceBundleImpl(device);
  print('Bundle published successfully');
} catch (e) {
  print('Bundle publishing failed: $e');
  // Check PubSub permissions and XMPP connection
}

// 2. Test bundle fetching
try {
  final bundle = await fetchDeviceBundleImpl('recipient@example.com', 12345);
  if (bundle == null) {
    print('Bundle not found - recipient may not have OMEMO enabled');
  } else {
    print('Bundle fetched: ${bundle.prekeys.length} prekeys available');
  }
} catch (e) {
  print('Bundle fetching failed: $e');
}

// 3. Establish session with heartbeat
await manager.sendOmemoHeartbeat('recipient@example.com');

// 4. Check trust settings
final fingerprints = await manager.getFingerprintsForJid('recipient@example.com');
if (fingerprints == null || fingerprints.isEmpty) {
  print('No fingerprints found - session not established');
} else {
  for (final fp in fingerprints) {
    print('Device ${fp.deviceId}: ${fp.fingerprint} (trusted: ${fp.trusted})');
  }
}
```

#### ❌ Problem: Bundle Fetching Failures
```
Failed to fetch device bundle: Query timeout
Failed to fetch device bundle: Node not found
```

**Diagnosis Steps:**
```dart
Future<void> diagnoseBundleFetching(String jid, int deviceId) async {
  print('=== Bundle Fetching Diagnosis for $jid:$deviceId ===');
  
  // 1. Test basic PubSub connectivity
  try {
    final testNode = 'http://jabber.org/protocol/tune'; // Standard test node
    final result = await xmppClient.queryPubSubNode(jid, testNode);
    print('✅ Basic PubSub query works');
  } catch (e) {
    print('❌ Basic PubSub query failed: $e');
    print('  → Check XMPP connection and PubSub support');
    return;
  }
  
  // 2. Test device list fetching
  try {
    final devices = await fetchDeviceListImpl(jid);
    if (devices == null || devices.isEmpty) {
      print('❌ No devices found for $jid');
      print('  → User may not have OMEMO enabled');
      print('  → Check if device list is published');
    } else {
      print('✅ Found devices: $devices');
      if (!devices.contains(deviceId)) {
        print('⚠️  Device $deviceId not in device list');
        print('  → Device may be offline or bundle not published');
      }
    }
  } catch (e) {
    print('❌ Device list fetching failed: $e');
  }
  
  // 3. Test bundle node existence
  try {
    final bundleXml = await xmppClient.queryPubSubNode(
      jid, 
      'urn:xmpp:omemo:2:bundles:$deviceId'
    );
    if (bundleXml == null) {
      print('❌ Bundle node exists but is empty');
    } else {
      print('✅ Bundle XML retrieved (${bundleXml.length} chars)');
      
      // 4. Test bundle parsing
      try {
        final bundle = _parseBundleFromXML(bundleXml, deviceId);
        if (bundle == null) {
          print('❌ Bundle parsing failed');
        } else {
          print('✅ Bundle parsed successfully');
          print('  → SPK ID: ${bundle.spkId}');
          print('  → Prekeys: ${bundle.prekeys.length}');
        }
      } catch (e) {
        print('❌ Bundle parsing error: $e');
      }
    }
  } catch (e) {
    print('❌ Bundle node query failed: $e');
    print('  → Check PubSub permissions');
    print('  → Verify node name format');
  }
}
```

### 3. Encryption/Decryption Errors

#### ❌ Problem: Invalid Message HMAC
```
OmemoError: InvalidMessageHMACError - Message authentication failed
```

**Root Causes & Solutions:**
1. **Message Corruption**: Network or storage corruption
2. **Wrong Session**: Mismatched ratchet states
3. **Replay Attack**: Old message replayed

**Diagnosis:**
```dart
Future<void> diagnoseHMACError(OmemoIncomingStanza stanza) async {
  print('=== HMAC Error Diagnosis ===');
  
  // 1. Check sender device exists in our records
  final fingerprints = await manager.getFingerprintsForJid(stanza.bareSenderJid);
  final senderExists = fingerprints?.any((fp) => fp.deviceId == stanza.senderDeviceId) ?? false;
  
  if (!senderExists) {
    print('❌ Unknown sender device: ${stanza.bareSenderJid}:${stanza.senderDeviceId}');
    print('  → Establish new session with sender');
    return;
  }
  
  // 2. Check if we have a ratchet for this sender
  try {
    final hasRatchet = await _hasRatchetForSender(stanza.bareSenderJid, stanza.senderDeviceId);
    if (!hasRatchet) {
      print('❌ No ratchet found for sender');
      print('  → Request new key exchange');
      return;
    }
  } catch (e) {
    print('❌ Error checking ratchet: $e');
  }
  
  // 3. Check if message is duplicated
  if (await _isMessageDuplicate(stanza)) {
    print('❌ Duplicate message detected (replay attempt)');
    print('  → This is normal security behavior - ignore message');
    return;
  }
  
  // 4. Check message format
  if (stanza.payload == null) {
    print('❌ Missing payload in encrypted message');
    return;
  }
  
  try {
    final payloadBytes = base64.decode(stanza.payload!);
    if (payloadBytes.length < 32) { // Minimum size for HMAC
      print('❌ Payload too short for valid OMEMO message');
      return;
    }
  } catch (e) {
    print('❌ Invalid base64 payload: $e');
    return;
  }
  
  print('⚠️  HMAC verification failed for valid-looking message');
  print('  → This may indicate message tampering or corruption');
  print('  → Consider requesting new session establishment');
}

Future<bool> _hasRatchetForSender(String jid, int deviceId) async {
  // Check if ratchet exists for this sender
  final dataPackage = await loadRatchetsImpl(jid);
  return dataPackage?.ratchets.containsKey(RatchetMapKey(jid, deviceId)) ?? false;
}

Future<bool> _isMessageDuplicate(OmemoIncomingStanza stanza) async {
  // Implement message ID tracking for duplicate detection
  // This would require maintaining a cache of recent message IDs
  return false; // Placeholder
}
```

#### ❌ Problem: Encryption Fails for Some Devices
```
Warning: Failed to encrypt for device 67890: NoSessionWithDeviceError
```

**Diagnosis and Solution:**
```dart
void handleEncryptionErrors(EncryptionResult result) {
  if (result.canSend) {
    print('✅ Message encrypted successfully');
    return;
  }
  
  print('❌ Encryption failed for some recipients:');
  
  for (final entry in result.deviceEncryptionErrors.entries) {
    final jid = entry.key;
    final errors = entry.value;
    
    print('  Recipient: $jid');
    for (final error in errors) {
      print('    Device ${error.deviceId}: ${error.error.runtimeType}');
      
      if (error.error is NoSessionWithDeviceError) {
        print('      → Solution: Send heartbeat to establish session');
        _scheduleHeartbeat(jid);
        
      } else if (error.error is NoKeyMaterialAvailableError) {
        print('      → Solution: Fetch bundle and retry');
        _scheduleBundleFetch(jid, error.deviceId);
        
      } else if (error.error is UnknownSignedPrekeyError) {
        print('      → Solution: Fetch updated bundle');
        _scheduleBundleFetch(jid, error.deviceId);
        
      } else {
        print('      → Unexpected error: ${error.error}');
      }
    }
  }
}

Future<void> _scheduleHeartbeat(String jid) async {
  try {
    await manager.sendOmemoHeartbeat(jid);
    print('    ✅ Heartbeat sent to $jid');
  } catch (e) {
    print('    ❌ Heartbeat failed: $e');
  }
}

Future<void> _scheduleBundleFetch(String jid, int deviceId) async {
  try {
    final bundle = await fetchDeviceBundleImpl(jid, deviceId);
    if (bundle != null) {
      print('    ✅ Bundle updated for $jid:$deviceId');
    } else {
      print('    ❌ Bundle not available for $jid:$deviceId');
    }
  } catch (e) {
    print('    ❌ Bundle fetch failed: $e');
  }
}
```

### 4. Trust Management Issues

#### ❌ Problem: Devices Not Trusted
```
Device fingerprint: abc123... (NOT TRUSTED)
Message not sent - untrusted devices
```

**Solution:**
```dart
Future<void> handleTrustIssues(String jid) async {
  final fingerprints = await manager.getFingerprintsForJid(jid);
  
  if (fingerprints == null) {
    print('No devices found for $jid');
    return;
  }
  
  print('Devices for $jid:');
  for (final fp in fingerprints) {
    print('  Device ${fp.deviceId}: ${fp.fingerprint}');
    print('    Trusted: ${fp.trusted}');
    
    if (!fp.trusted) {
      // For BTBV trust manager, devices should be trusted by default
      if (trustManager is BlindTrustBeforeVerificationTrustManager) {
        final btbvTrustManager = trustManager as BlindTrustBeforeVerificationTrustManager;
        
        // Check actual trust state
        final trustState = await btbvTrustManager.getTrustState(jid, fp.deviceId);
        print('    Trust state: $trustState');
        
        if (trustState == BTBVTrustState.notTrusted) {
          print('    → Device explicitly distrusted');
          print('    → Manual trust decision required');
        } else {
          print('    → Should be trusted, checking if enabled...');
          final isEnabled = await btbvTrustManager.isEnabled(jid, fp.deviceId);
          if (!isEnabled) {
            print('    → Device disabled, enabling...');
            await btbvTrustManager.setEnabled(jid, fp.deviceId, true);
          }
        }
      }
    }
  }
}

// Trust a device manually
Future<void> trustDevice(String jid, int deviceId) async {
  if (trustManager is BlindTrustBeforeVerificationTrustManager) {
    final btbvTrustManager = trustManager as BlindTrustBeforeVerificationTrustManager;
    await btbvTrustManager.setTrust(jid, deviceId, BTBVTrustState.blindTrust);
    await btbvTrustManager.setEnabled(jid, deviceId, true);
    print('✅ Device $jid:$deviceId now trusted');
  }
}
```

### 5. PubSub and XMPP Issues

#### ❌ Problem: PubSub Permission Denied
```
Error: PubSub query failed - forbidden (403)
Error: Bundle publishing failed - not-allowed (405)
```

**Diagnosis Steps:**
```dart
Future<void> diagnosePubSubIssues() async {
  print('=== PubSub Diagnosis ===');
  
  // 1. Test basic PubSub discovery
  try {
    final features = await xmppClient.discoverServerFeatures();
    if (features.contains('http://jabber.org/protocol/pubsub')) {
      print('✅ Server supports PubSub');
    } else {
      print('❌ Server does not support PubSub');
      print('  → OMEMO requires PubSub support');
      return;
    }
  } catch (e) {
    print('❌ Feature discovery failed: $e');
  }
  
  // 2. Test personal PubSub node access
  try {
    final ownJid = xmppClient.fullJid.toBare();
    await xmppClient.queryPubSubNode(ownJid, 'urn:xmpp:omemo:2:devices');
    print('✅ Can access own PubSub nodes');
  } catch (e) {
    print('❌ Cannot access own PubSub nodes: $e');
    print('  → Check XMPP server configuration');
    print('  → Verify account permissions');
  }
  
  // 3. Test node creation
  try {
    await xmppClient.createPubSubNode('test-node-omemo-diagnosis');
    print('✅ Can create PubSub nodes');
    
    // Clean up test node
    await xmppClient.deletePubSubNode('test-node-omemo-diagnosis');
  } catch (e) {
    print('❌ Cannot create PubSub nodes: $e');
    if (e.toString().contains('conflict')) {
      print('  → Node already exists (normal)');
    } else {
      print('  → Check PubSub permissions');
    }
  }
  
  // 4. Test bundle publishing with proper configuration
  try {
    final testBundle = '<bundle xmlns="urn:xmpp:omemo:2"><test/></bundle>';
    await xmppClient.publishToPubSubNode(
      'urn:xmpp:omemo:2:bundles:99999', // Test device ID
      testBundle,
      itemId: 'current',
      accessModel: 'open', // OMEMO bundles should be publicly readable
    );
    print('✅ Bundle publishing works');
    
    // Clean up
    await xmppClient.deletePubSubItem(
      'urn:xmpp:omemo:2:bundles:99999',
      'current',
    );
  } catch (e) {
    print('❌ Bundle publishing failed: $e');
    print('  → Check PubSub node configuration');
    print('  → Verify OMEMO bundle node permissions');
  }
}
```

**Common PubSub Configuration Issues:**
```xml
<!-- Correct OMEMO node configuration -->
<configure>
  <x xmlns="jabber:x:data" type="submit">
    <field var="FORM_TYPE">
      <value>http://jabber.org/protocol/pubsub#node_config</value>
    </field>
    <field var="pubsub#access_model">
      <value>open</value> <!-- Bundles must be publicly readable -->
    </field>
    <field var="pubsub#publish_model">
      <value>publishers</value> <!-- Only owner can publish -->
    </field>
    <field var="pubsub#persist_items">
      <value>1</value> <!-- Persist items -->
    </field>
    <field var="pubsub#max_items">
      <value>1</value> <!-- Only one bundle per device -->
    </field>
  </x>
</configure>
```

### 6. Persistence and Storage Issues

#### ❌ Problem: Sessions Lost After Restart
```
Warning: No ratchets found for alice@example.com after restart
Error: NoSessionWithDeviceError after app restart
```

**Diagnosis:**
```dart
Future<void> diagnosePersistenceIssues() async {
  print('=== Persistence Diagnosis ===');
  
  // 1. Test device persistence
  final originalDevice = await manager.getDevice();
  print('Current device ID: ${originalDevice.id}');
  
  try {
    await commitDeviceImpl(originalDevice);
    print('✅ Device saved successfully');
    
    final loadedDevice = await loadDeviceImpl(originalDevice.jid);
    if (loadedDevice != null && loadedDevice.id == originalDevice.id) {
      print('✅ Device loaded successfully');
    } else {
      print('❌ Device load mismatch');
      print('  Original: ${originalDevice.id}');
      print('  Loaded: ${loadedDevice?.id ?? 'null'}');
    }
  } catch (e) {
    print('❌ Device persistence failed: $e');
  }
  
  // 2. Test ratchet persistence
  final testJid = 'test@example.com';
  final testRatchets = await loadRatchetsImpl(testJid);
  
  if (testRatchets != null && testRatchets.ratchets.isNotEmpty) {
    print('✅ Ratchets exist for $testJid: ${testRatchets.ratchets.length}');
    
    // Test save/load cycle
    try {
      final ratchetData = testRatchets.ratchets.entries.map((entry) =>
        OmemoRatchetData(entry.key.jid, entry.key.deviceId, entry.value)
      ).toList();
      
      await commitRatchetsImpl(ratchetData);
      print('✅ Ratchets saved successfully');
      
      final reloadedRatchets = await loadRatchetsImpl(testJid);
      if (reloadedRatchets != null) {
        print('✅ Ratchets reloaded: ${reloadedRatchets.ratchets.length}');
      } else {
        print('❌ Ratchets not found after reload');
      }
    } catch (e) {
      print('❌ Ratchet persistence failed: $e');
    }
  } else {
    print('ℹ️  No existing ratchets to test with');
  }
  
  // 3. Test device list persistence
  try {
    final testDevices = [12345, 67890, 99999];
    await commitDeviceListImpl(testJid, testDevices);
    
    final loadedDevices = await loadDeviceListImpl(testJid);
    if (loadedDevices != null && listEquals(loadedDevices, testDevices)) {
      print('✅ Device list persistence works');
    } else {
      print('❌ Device list persistence failed');
      print('  Expected: $testDevices');
      print('  Got: $loadedDevices');
    }
  } catch (e) {
    print('❌ Device list persistence failed: $e');
  }
}
```

**Solution for SQLite Issues:**
```dart
// Common SQLite migration issues
Future<void> migrateDatabaseSchema() async {
  final db = await database;
  final version = await db.getVersion();
  
  print('Current database version: $version');
  
  if (version < EXPECTED_VERSION) {
    print('Migrating database from v$version to v$EXPECTED_VERSION');
    
    await db.transaction((txn) async {
      // Add missing columns if needed
      if (version < 2) {
        await txn.execute(
          'ALTER TABLE device ADD COLUMN old_spk_public BLOB',
        );
        await txn.execute(
          'ALTER TABLE device ADD COLUMN old_spk_private BLOB',
        );
        await txn.execute(
          'ALTER TABLE device ADD COLUMN old_spk_id INTEGER',
        );
      }
      
      // Update version
      await txn.execute('PRAGMA user_version = $EXPECTED_VERSION');
    });
    
    print('✅ Database migrated successfully');
  }
}
```

### 7. Performance Issues

#### ❌ Problem: Slow Encryption/Decryption
```
Warning: Encryption taking >1000ms
Warning: High memory usage during message processing
```

**Diagnosis and Optimization:**
```dart
class PerformanceDiagnostics {
  final Stopwatch _stopwatch = Stopwatch();
  final List<Duration> _encryptionTimes = [];
  final List<Duration> _decryptionTimes = [];
  
  Future<EncryptionResult> timedEncryption(OmemoOutgoingStanza stanza) async {
    _stopwatch.reset();
    _stopwatch.start();
    
    final result = await manager.onOutgoingStanza(stanza);
    
    _stopwatch.stop();
    _encryptionTimes.add(_stopwatch.elapsed);
    
    if (_stopwatch.elapsed > Duration(milliseconds: 1000)) {
      print('⚠️  Slow encryption: ${_stopwatch.elapsed.inMilliseconds}ms');
      await _diagnoseSlowEncryption(stanza);
    }
    
    return result;
  }
  
  Future<void> _diagnoseSlowEncryption(OmemoOutgoingStanza stanza) async {
    print('=== Slow Encryption Diagnosis ===');
    print('Recipients: ${stanza.recipientJids.length}');
    print('Payload size: ${stanza.payload?.length ?? 0} chars');
    
    // Check bundle cache efficiency
    for (final jid in stanza.recipientJids) {
      final devices = await fetchDeviceListImpl(jid);
      if (devices != null) {
        print('$jid has ${devices.length} devices');
        
        for (final deviceId in devices) {
          final start = DateTime.now();
          final bundle = await fetchDeviceBundleImpl(jid, deviceId);
          final fetchTime = DateTime.now().difference(start);
          
          if (fetchTime > Duration(milliseconds: 100)) {
            print('  → Slow bundle fetch for $jid:$deviceId: ${fetchTime.inMilliseconds}ms');
            print('    Consider caching bundles');
          }
        }
      }
    }
    
    // Check session counts
    final sessionCount = await _countActiveSessions();
    if (sessionCount > 100) {
      print('⚠️  High session count: $sessionCount');
      print('  → Consider cleaning up inactive sessions');
    }
  }
  
  Future<int> _countActiveSessions() async {
    // Count active ratchets across all JIDs
    int count = 0;
    // Implementation would count ratchets from storage
    return count;
  }
  
  void printPerformanceSummary() {
    if (_encryptionTimes.isNotEmpty) {
      final avgEncryption = _encryptionTimes.fold<Duration>(
        Duration.zero,
        (prev, curr) => prev + curr,
      ) ~/ _encryptionTimes.length;
      
      print('=== Performance Summary ===');
      print('Encryptions: ${_encryptionTimes.length}');
      print('Average encryption time: ${avgEncryption.inMilliseconds}ms');
      print('Max encryption time: ${_encryptionTimes.reduce((a, b) => a > b ? a : b).inMilliseconds}ms');
      
      final slowOperations = _encryptionTimes.where((d) => d > Duration(milliseconds: 500)).length;
      if (slowOperations > 0) {
        print('⚠️  Slow operations: $slowOperations/${_encryptionTimes.length}');
      }
    }
  }
}
```

**Optimization Strategies:**
```dart
// 1. Bundle Caching
class OptimizedBundleCache {
  final Map<String, CachedBundle> _cache = {};
  final Duration _ttl = Duration(hours: 1);
  
  Future<OmemoBundle?> fetchBundle(String jid, int deviceId) async {
    final key = '$jid:$deviceId';
    final cached = _cache[key];
    
    if (cached != null && !cached.isExpired(_ttl)) {
      return cached.bundle; // Cache hit
    }
    
    // Fetch fresh bundle
    final bundle = await _actualFetch(jid, deviceId);
    if (bundle != null) {
      _cache[key] = CachedBundle(bundle, DateTime.now());
    }
    
    return bundle;
  }
  
  void clearExpired() {
    final now = DateTime.now();
    _cache.removeWhere((key, cached) => cached.isExpired(_ttl, now));
  }
}

// 2. Session Cleanup
Future<void> cleanupOldSessions() async {
  final cutoffDate = DateTime.now().subtract(Duration(days: 30));
  
  // Remove sessions older than cutoff
  final oldSessions = await _findSessionsOlderThan(cutoffDate);
  if (oldSessions.isNotEmpty) {
    print('Cleaning up ${oldSessions.length} old sessions');
    await removeRatchetsImpl(oldSessions);
  }
}

// 3. Batch Operations
Future<void> batchProcessMessages(List<OmemoOutgoingStanza> stanzas) async {
  // Process messages in batches to reduce overhead
  const batchSize = 10;
  
  for (int i = 0; i < stanzas.length; i += batchSize) {
    final batch = stanzas.skip(i).take(batchSize);
    
    await Future.wait(
      batch.map((stanza) => manager.onOutgoingStanza(stanza)),
    );
    
    // Brief pause to prevent overwhelming the system
    if (i + batchSize < stanzas.length) {
      await Future.delayed(Duration(milliseconds: 10));
    }
  }
}
```

## Debugging Tools and Utilities

### OMEMO Message Inspector

```dart
class OMEMOMessageInspector {
  static void inspectEncryptionResult(EncryptionResult result) {
    print('=== Encryption Result Inspection ===');
    print('Can send: ${result.canSend}');
    print('Is empty message: ${result.isEmptyMessage}');
    print('Ciphertext length: ${result.ciphertext?.length ?? 0} bytes');
    
    // Inspect encrypted keys
    for (final entry in result.encryptedKeys.entries) {
      final jid = entry.key;
      final keys = entry.value;
      print('Recipient $jid:');
      
      for (final key in keys) {
        print('  Device ${key.rid}: ${key.value.length} chars, kex=${key.kex}');
      }
    }
    
    // Inspect errors
    if (result.deviceEncryptionErrors.isNotEmpty) {
      print('Encryption errors:');
      for (final entry in result.deviceEncryptionErrors.entries) {
        final jid = entry.key;
        final errors = entry.value;
        print('  $jid:');
        for (final error in errors) {
          print('    Device ${error.deviceId}: ${error.error}');
        }
      }
    }
    
    // Inspect session changes
    if (result.newRatchets.isNotEmpty) {
      print('New sessions established:');
      for (final entry in result.newRatchets.entries) {
        print('  ${entry.key}: ${entry.value}');
      }
    }
    
    if (result.replacedRatchets.isNotEmpty) {
      print('Sessions replaced:');
      for (final entry in result.replacedRatchets.entries) {
        print('  ${entry.key}: ${entry.value}');
      }
    }
  }
  
  static void inspectDecryptionResult(DecryptionResult result) {
    print('=== Decryption Result Inspection ===');
    print('Success: ${result.error == null}');
    print('Payload length: ${result.payload?.length ?? 0} chars');
    
    if (result.error != null) {
      print('Error: ${result.error.runtimeType}');
      print('Error details: ${result.error}');
    }
    
    if (result.usedOpkId != null) {
      print('Used OPK ID: ${result.usedOpkId} (should be replaced)');
    }
    
    if (result.newRatchets.isNotEmpty) {
      print('New sessions from this message:');
      for (final entry in result.newRatchets.entries) {
        print('  ${entry.key}: ${entry.value}');
      }
    }
  }
  
  static void inspectXMLMessage(String xmlMessage) {
    print('=== XML Message Inspection ===');
    
    try {
      final doc = XmlDocument.parse(xmlMessage);
      final encryptedElement = doc.findAllElements('encrypted').first;
      
      print('OMEMO namespace: ${encryptedElement.getAttribute('xmlns')}');
      
      final headerElement = encryptedElement.findAllElements('header').first;
      final senderDeviceId = headerElement.getAttribute('sid');
      print('Sender device ID: $senderDeviceId');
      
      // Inspect keys
      final keyElements = headerElement.findAllElements('keys');
      for (final keysElement in keyElements) {
        final jid = keysElement.getAttribute('jid');
        print('Keys for $jid:');
        
        for (final keyElement in keysElement.findAllElements('key')) {
          final rid = keyElement.getAttribute('rid');
          final kex = keyElement.getAttribute('kex') == 'true';
          final keyLength = keyElement.text.length;
          print('  Device $rid: $keyLength chars, kex=$kex');
        }
      }
      
      // Inspect payload
      final payloadElement = encryptedElement.findAllElements('payload').firstOrNull;
      if (payloadElement != null) {
        print('Payload: ${payloadElement.text.length} chars');
      } else {
        print('Payload: none (empty message)');
      }
    } catch (e) {
      print('❌ XML parsing failed: $e');
    }
  }
}
```

### Automated Health Check

```dart
class OMEMOHealthCheck {
  final OmemoManager manager;
  final Map<String, Function> callbacks;
  
  OMEMOHealthCheck(this.manager, this.callbacks);
  
  Future<HealthReport> runFullHealthCheck() async {
    final report = HealthReport();
    
    // 1. Basic functionality
    await _checkDeviceStatus(report);
    await _checkCallbacks(report);
    
    // 2. Connectivity
    await _checkPubSubConnectivity(report);
    await _checkBundleFetching(report);
    
    // 3. Session health
    await _checkSessionHealth(report);
    
    // 4. Trust management
    await _checkTrustManager(report);
    
    // 5. Performance
    await _checkPerformance(report);
    
    return report;
  }
  
  Future<void> _checkDeviceStatus(HealthReport report) async {
    try {
      final device = await manager.getDevice();
      report.addCheck('Device Identity', true, 
        'Device ID: ${device.id}, OPKs: ${device.opks.length}');
      
      if (device.opks.length < 25) {
        report.addWarning('Low OPK count: ${device.opks.length}');
      }
    } catch (e) {
      report.addCheck('Device Identity', false, 'Failed: $e');
    }
  }
  
  Future<void> _checkCallbacks(HealthReport report) async {
    final requiredCallbacks = [
      'sendEmptyOmemoMessageImpl',
      'fetchDeviceListImpl',
      'fetchDeviceBundleImpl',
      'subscribeToDeviceListNodeImpl',
      'publishDeviceBundleImpl',
    ];
    
    for (final callbackName in requiredCallbacks) {
      final exists = callbacks.containsKey(callbackName);
      report.addCheck('Callback: $callbackName', exists, 
        exists ? 'Configured' : 'Missing');
    }
  }
  
  Future<void> _checkSessionHealth(HealthReport report) async {
    // Check active session count
    final activeSessions = await _countActiveSessions();
    report.addInfo('Active sessions: $activeSessions');
    
    if (activeSessions > 1000) {
      report.addWarning('High session count may impact performance');
    }
    
    // Check for failed sessions
    final failedSessions = await _countFailedSessions();
    if (failedSessions > 0) {
      report.addWarning('$failedSessions sessions have errors');
    }
  }
  
  Future<void> _checkPerformance(HealthReport report) async {
    // Quick encryption test
    final stopwatch = Stopwatch()..start();
    
    try {
      final testResult = await manager.onOutgoingStanza(
        OmemoOutgoingStanza(['test@example.com'], 'health check'),
      );
      stopwatch.stop();
      
      final encryptionTime = stopwatch.elapsedMilliseconds;
      report.addCheck('Encryption Performance', encryptionTime < 1000,
        '${encryptionTime}ms');
      
      if (encryptionTime > 500) {
        report.addWarning('Slow encryption performance');
      }
    } catch (e) {
      stopwatch.stop();
      report.addCheck('Encryption Performance', false, 'Failed: $e');
    }
  }
}

class HealthReport {
  final List<HealthCheck> checks = [];
  final List<String> warnings = [];
  final List<String> info = [];
  
  void addCheck(String name, bool passed, String details) {
    checks.add(HealthCheck(name, passed, details));
  }
  
  void addWarning(String warning) {
    warnings.add(warning);
  }
  
  void addInfo(String information) {
    info.add(information);
  }
  
  bool get allPassed => checks.every((check) => check.passed);
  
  @override
  String toString() {
    final buffer = StringBuffer();
    buffer.writeln('=== OMEMO Health Report ===');
    buffer.writeln('Overall status: ${allPassed ? "✅ HEALTHY" : "❌ ISSUES FOUND"}');
    buffer.writeln();
    
    // Checks
    for (final check in checks) {
      final status = check.passed ? '✅' : '❌';
      buffer.writeln('$status ${check.name}: ${check.details}');
    }
    
    // Warnings
    if (warnings.isNotEmpty) {
      buffer.writeln();
      buffer.writeln('Warnings:');
      for (final warning in warnings) {
        buffer.writeln('⚠️  $warning');
      }
    }
    
    // Info
    if (info.isNotEmpty) {
      buffer.writeln();
      buffer.writeln('Information:');
      for (final information in info) {
        buffer.writeln('ℹ️  $information');
      }
    }
    
    return buffer.toString();
  }
}

class HealthCheck {
  final String name;
  final bool passed;
  final String details;
  
  HealthCheck(this.name, this.passed, this.details);
}
```

## Escalation Procedures

When you've tried the solutions above and still have issues:

### 1. Gather Comprehensive Logs
```dart
// Enable maximum logging detail
Logger.root.level = Level.ALL;

// Log OMEMO operations with context
final contextualLogger = Logger('OMEMODiagnosis');

Future<void> logEncryptionAttempt(OmemoOutgoingStanza stanza) async {
  contextualLogger.info('=== Encryption Attempt ===');
  contextualLogger.info('Recipients: ${stanza.recipientJids}');
  contextualLogger.info('Payload size: ${stanza.payload?.length ?? 0}');
  
  final result = await manager.onOutgoingStanza(stanza);
  
  contextualLogger.info('Result: canSend=${result.canSend}');
  contextualLogger.info('Errors: ${result.deviceEncryptionErrors}');
  contextualLogger.info('New sessions: ${result.newRatchets}');
}
```

### 2. Create Minimal Reproduction Case
```dart
// Minimal test that reproduces your issue
Future<void> minimalReproduction() async {
  print('=== Minimal OMEMO Reproduction ===');
  
  // 1. Create minimal setup
  final device = await OmemoDevice.generateNewDevice(
    'test@example.com',
    opkAmount: 25,
  );
  
  final manager = OmemoManager(
    device,
    BlindTrustBeforeVerificationTrustManager(),
    (result, jid) async => print('Heartbeat to $jid'),
    (jid) async => null, // No devices found
    (jid, deviceId) async => null, // No bundles found
    (jid) async => {}, // No subscription
    (device) async => {}, // No publishing
  );
  
  // 2. Attempt basic operation that fails
  try {
    final result = await manager.onOutgoingStanza(
      OmemoOutgoingStanza(['recipient@example.com'], 'test message'),
    );
    print('Result: $result');
  } catch (e) {
    print('Error: $e');
    print('Stack trace: ${StackTrace.current}');
  }
}
```

### 3. Report Issue with Context
When reporting issues, include:

- **Library version**: `dart pub deps | grep omemo_dart`
- **Dart/Flutter version**: `dart --version` or `flutter --version`
- **Platform**: iOS, Android, Web, Desktop
- **XMPP server**: Prosody, ejabberd, Openfire, etc.
- **XMPP library**: moxxmpp, xmpp_stone, custom
- **Complete error logs** with stack traces
- **Minimal reproduction case**
- **Expected vs actual behavior**

### Support Resources

- **GitHub Issues**: [omemo_dart repository](https://github.com/PapaTutuWawa/omemo_dart/issues)
- **XMPP Standards**: [XEP-0384](https://xmpp.org/extensions/xep-0384.html), [XEP-0420](https://xmpp.org/extensions/xep-0420.html)
- **Community Support**: XMPP development mailing lists
- **Documentation**: This library's documentation and examples

## Prevention Best Practices

### Code Review Checklist
- [ ] Only importing from main package (not `/src/`)
- [ ] All callbacks implemented and tested
- [ ] Error handling for all network operations
- [ ] Persistence properly configured
- [ ] Trust manager initialized correctly
- [ ] Bundle publishing verified
- [ ] Session establishment tested
- [ ] Performance characteristics acceptable

### Testing Checklist
- [ ] Unit tests for all custom callbacks
- [ ] Integration tests for full message flow
- [ ] Error condition testing
- [ ] Performance testing under load
- [ ] Cross-platform testing (if applicable)
- [ ] Restart/persistence testing

### Monitoring and Alerting
- [ ] Monitor encryption/decryption success rates
- [ ] Track session establishment failures
- [ ] Alert on unusual error patterns
- [ ] Monitor performance degradation
- [ ] Track trust management events

Remember: Most OMEMO integration issues stem from incorrect callback implementations or PubSub configuration problems. Start with the diagnostic tools provided above to identify the root cause systematically.
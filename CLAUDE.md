# OMEMO Dart Library - Comprehensive Documentation

## Overview

`omemo_dart` is a Dart implementation of OMEMO (OMEMO Multi-End Message and Object Encryption) version 0.8.3, providing end-to-end encryption for XMPP messaging. This library implements the Signal Protocol's X3DH key exchange and Double Ratchet algorithm with OMEMO-specific modifications.

### Key Features
- **XEP-0384 Compliant**: Implements OMEMO 0.8.3 specification with enhanced validation
- **X3DH Key Exchange**: Secure session establishment using the Extended Triple Diffie-Hellman protocol
- **Double Ratchet**: Forward secrecy and post-compromise security through continuous key rotation
- **XEP-0420 Support**: Stanza Content Encryption (SCE) for authenticated encryption
- **Trust Management**: Built-in Blind Trust Before Verification (BTBV) trust manager with enhanced error handling
- **XMPP Library Agnostic**: Works with any XMPP library through abstract interfaces
- **Input Validation**: Comprehensive stanza validation with detailed error reporting
- **Empty Message Handling**: XEP-0384 compliant heartbeat mechanism with 32-zero-byte format validation
- **Type-Safe XML Building**: Automatic XML generation with built-in convenience methods
- **Security Hardened**: Timing attack protection and constant-time cryptographic operations

## Architecture

### Core Components

```
┌─────────────────────────────────────────────────────────┐
│                     OmemoManager                         │
│  - Main entry point for encryption/decryption            │
│  - Manages ratchets, devices, and trust                  │
└─────────────────────────────────────────────────────────┘
                            │
        ┌───────────────────┼───────────────────┐
        │                   │                   │
┌───────▼────────┐ ┌───────▼────────┐ ┌────────▼───────┐
│ RatchetManager │ │DeviceListManager│ │ TrustManager   │
│- Session state │ │- Device tracking│ │- Trust decisions│
└────────────────┘ └─────────────────┘ └────────────────┘
        │                   │                   │
┌───────▼────────────────────────────────────────────────┐
│              Cryptographic Components                   │
│  - X3DH (Key Exchange)                                 │
│  - Double Ratchet (Message Encryption)                 │
│  - HKDF (Key Derivation)                              │
└─────────────────────────────────────────────────────────┘
```

## Enhanced Features (2025 Update)

This library includes several enhancements beyond the core OMEMO specification:

### 🛡️ Input Validation Layer
Comprehensive validation of incoming and outgoing stanzas with detailed error reporting:

```dart
import 'package:omemo_dart/src/protocol/validators/stanza_validator.dart';

// Automatic validation in OmemoManager
final result = await manager.onOutgoingStanza(stanza);
// ValidationError automatically returned if stanza is invalid

// Manual validation if needed
final validation = StanzaValidator.validateOutgoing(stanza);
if (!validation.isValid) {
  print('Stanza errors: ${validation.errors}');
}
```

### 💓 Enhanced Empty Message Handling
XEP-0384 compliant heartbeat messages with automatic format validation:

```dart
// EncryptionResult now includes empty message detection
final result = await manager.onOutgoingStanza(
  OmemoOutgoingStanza(['bob@example.com'], null), // null payload = heartbeat
);

if (result.isEmptyMessage) {
  // Automatically uses 32-zero-byte format as per XEP-0384
  print('Sent heartbeat message');
}
```

### 🏗️ Type-Safe XML Building
Convenient XML generation methods built into EncryptionResult:

```dart
final result = await manager.onOutgoingStanza(stanza);

if (result.canSend) {
  // New convenient method - automatically handles empty vs regular messages
  final xmlStanza = result.buildMessageStanza(
    fromJid: 'alice@example.com',
    toJid: 'bob@example.com',
    messageId: 'msg-123',
  );
  
  // Or build just the encrypted element
  final encryptedXml = result.buildXmlElement(myDeviceId);
  
  // Both methods automatically handle empty messages and base64 encoding
}
```

### 🔒 Security Enhancements
Protection against timing attacks and enhanced error handling:

```dart
// Constant-time comparison functions available
import 'package:omemo_dart/src/utils/list_utils.dart';

// For cryptographic operations - prevents timing attacks
final isEqual = constantTimeListsEqual(hmac1, hmac2);

// Enhanced BTBV trust manager with better error handling
final trustManager = BlindTrustBeforeVerificationTrustManager();
// Now includes proper logging for unknown trust states
```

### ✅ Enhanced Error Types
New error types for better error handling:

```dart
// New validation error type
class ValidationError extends OmemoError {
  final String message;
  ValidationError(this.message);
}

// All errors now have enhanced context and debugging information
```

## Quick Start

### 1. Device Initialization

Every OMEMO client needs a device identity:

```dart
import 'package:omemo_dart/omemo_dart.dart';

// Generate a new device with 100 One-time Prekeys (OPKs)
final device = await OmemoDevice.generateNewDevice(
  'alice@example.com',
  opkAmount: 100,  // Must be >= 25 per XEP-0384
);
```

### 2. OmemoManager Setup

The `OmemoManager` is your main interface:

```dart
final manager = OmemoManager(
  device,
  BlindTrustBeforeVerificationTrustManager(),  // Or custom trust manager
  sendEmptyOmemoMessageImpl,    // Callback for heartbeats
  fetchDeviceListImpl,           // Fetch device lists
  fetchDeviceBundleImpl,         // Fetch device bundles
  subscribeToDeviceListNodeImpl, // PubSub subscription
  publishDeviceBundle,           // Publish own bundle
  
  // Optional persistence callbacks
  commitRatchets: (ratchets) async { /* persist ratchets */ },
  commitDeviceList: (jid, devices) async { /* persist device lists */ },
  commitDevice: (device) async { /* persist device updates */ },
  removeRatchets: (keys) async { /* remove ratchets */ },
  loadRatchets: (jid) async { /* load ratchets for JID */ },
);
```

### 3. Sending Encrypted Messages

```dart
// Prepare the payload with SCE envelope (XEP-0420)
const envelope = '''
<envelope xmlns='urn:xmpp:sce:1'>
  <content>
    <body>Hello!</body>
  </content>
  <rpad>random-padding-here</rpad>
  <from jid='alice@example.com' />
  <time stamp='2024-01-01T12:00:00Z' />
</envelope>
''';

// Encrypt
final result = await manager.onOutgoingStanza(
  OmemoOutgoingStanza(
    ['bob@example.com', 'charlie@example.com'],  // Recipients
    envelope,  // Payload
  ),
);

// Check if encryption succeeded
if (result.canSend) {
  // Build XMPP stanza with result.encryptedKeys and result.ciphertext
} else {
  // Handle encryption errors in result.deviceEncryptionErrors
}
```

### 4. Receiving Encrypted Messages

```dart
final decrypted = await manager.onIncomingStanza(
  OmemoIncomingStanza(
    'bob@example.com',     // Sender JID
    42,                    // Sender device ID
    encryptedKeys,         // List<EncryptedKey> for our device
    payload,               // Base64 encoded ciphertext
    false,                 // Not from message catchup (MAM)
  ),
);

if (decrypted.error == null) {
  // Process decrypted.payload
} else {
  // Handle decryption error
}
```

## Core Classes Reference

### OmemoDevice

Represents an OMEMO device identity:

```dart
class OmemoDevice {
  final String jid;                          // Bare JID
  final int id;                              // Device ID (random 32-bit)
  final OmemoKeyPair ik;                     // Identity key (Ed25519)
  final OmemoKeyPair spk;                    // Signed prekey (X25519)
  final int spkId;                           // SPK identifier
  final List<int> spkSignature;              // SPK signature
  final Map<int, OmemoKeyPair> opks;         // One-time prekeys
  
  // Generate new device
  static Future<OmemoDevice> generateNewDevice(String jid, {int opkAmount = 100});
  
  // Convert to bundle for publishing
  Future<OmemoBundle> toBundle();
  
  // Get fingerprint for verification
  Future<String> getFingerprint();
  
  // Key rotation
  Future<OmemoDevice> replaceOnetimePrekey(int id);
  Future<OmemoDevice> replaceSignedPrekey();
}
```

### OmemoManager

Main encryption/decryption interface:

```dart
class OmemoManager {
  // Message processing
  Future<EncryptionResult> onOutgoingStanza(OmemoOutgoingStanza stanza);
  Future<DecryptionResult> onIncomingStanza(OmemoIncomingStanza stanza);
  
  // Heartbeat messages (empty OMEMO messages for session establishment)
  Future<void> sendOmemoHeartbeat(String jid);
  
  // Device management
  Future<void> onDeviceListUpdate(String jid, List<int> devices);
  Future<void> onNewConnection();  // Call after XMPP reconnection
  
  // Trust and fingerprints
  Future<List<DeviceFingerprint>?> getFingerprintsForJid(String jid);
  
  // Ratchet management
  Future<void> ratchetAcknowledged(String jid, int device);
  Future<void> removeRatchet(RatchetMapKey key);
  Future<void> removeAllRatchets(String jid);
  
  // Key management
  Future<void> replaceOnetimePrekey(int opkId);  // After catchup
  
  // Device access
  Future<OmemoDevice> getDevice();
  int getDeviceId();
}
```

### Encryption/Decryption Results

```dart
class EncryptionResult {
  final List<int>? ciphertext;                              // Encrypted payload
  final Map<String, List<EncryptedKey>> encryptedKeys;      // Keys per JID
  final Map<String, List<EncryptToJidError>> deviceEncryptionErrors;
  final Map<String, List<int>> newRatchets;                 // New sessions
  final Map<String, List<int>> replacedRatchets;            // Replaced sessions
  final bool canSend;                                       // Success indicator
  final bool isEmptyMessage;                                // NEW: Empty message flag
  
  // NEW: Convenience XML building methods
  String buildXmlElement(int senderDeviceId);               // Build encrypted element
  String buildMessageStanza({                               // Build complete stanza
    required String fromJid,
    required String toJid,
    String? messageId,
    String messageType = 'chat',
  });
}

class DecryptionResult {
  final String? payload;                    // Decrypted content
  final int? usedOpkId;                    // OPK to replace (if key exchange)
  final Map<String, List<int>> newRatchets;
  final Map<String, List<int>> replacedRatchets;
  final OmemoError? error;                 // Decryption error if any
}
```

### Stanza Types

```dart
class OmemoOutgoingStanza {
  final List<String> recipientJids;  // Target JIDs
  final String? payload;              // Content to encrypt
}

class OmemoIncomingStanza {
  final String bareSenderJid;
  final int senderDeviceId;
  final List<EncryptedKey> keys;     // Keys for our device
  final String? payload;              // Ciphertext (base64)
  final bool isCatchup;               // From MAM/history
}

class EncryptedKey {
  final int rid;          // Recipient device ID
  final String value;     // Base64 encoded key
  final bool kex;         // Contains key exchange data
}
```

## Callback Functions

### Required Callbacks

```dart
// Send empty OMEMO message (heartbeat)
typedef SendEmptyOmemoMessageFunction = Future<void> Function(
  EncryptionResult result,
  String recipientJid,
);

// Fetch device list for JID
typedef FetchDeviceListFunction = Future<List<int>?> Function(String jid);

// Fetch device bundle
typedef FetchDeviceBundleFunction = Future<OmemoBundle?> Function(
  String jid,
  int id,
);

// Subscribe to device list updates
typedef DeviceListSubscribeFunction = Future<void> Function(String jid);

// Publish own device bundle
typedef PublishDeviceBundleFunction = Future<void> Function(OmemoDevice device);
```

### Persistence Callbacks

```dart
// Commit ratchets to storage
typedef CommitRatchetsCallback = Future<void> Function(
  List<OmemoRatchetData> ratchets,
);

// Commit device list
typedef CommitDeviceListCallback = Future<void> Function(
  String jid,
  List<int> devices,
);

// Commit device updates
typedef CommitDeviceCallback = Future<void> Function(OmemoDevice device);

// Remove ratchets
typedef RemoveRatchetsFunction = Future<void> Function(
  List<RatchetMapKey> ratchets,
);

// Load ratchets for JID
typedef LoadRatchetsCallback = Future<OmemoDataPackage?> Function(String jid);
```

## Trust Management

### Blind Trust Before Verification (BTBV)

The default trust manager implements BTBV:

```dart
class BlindTrustBeforeVerificationTrustManager extends TrustManager {
  // Trust states
  enum BTBVTrustState {
    notTrusted(1),   // Explicitly distrusted
    blindTrust(2),   // Trusted without verification (default)
    verified(3),     // Verified via fingerprint
  }
  
  // Get trust state
  Future<BTBVTrustState> getTrustState(String jid, int device);
  
  // Set trust state
  Future<void> setTrust(String jid, int device, BTBVTrustState state);
  
  // Enable/disable device
  Future<void> setEnabled(String jid, int device, bool enabled);
}
```

### Custom Trust Manager

Implement `TrustManager` for custom trust logic:

```dart
class MyTrustManager extends TrustManager {
  @override
  Future<bool> isTrusted(String jid, int deviceId) async {
    // Your trust logic
    return true;
  }
  
  @override
  Future<bool> isEnabled(String jid, int deviceId) async {
    // Check if device should be used
    return true;
  }
  
  @override
  Future<void> onNewSession(String jid, int deviceId) async {
    // Initialize trust for new session
  }
}
```

## Error Handling

### Error Types

```dart
// Base error class
abstract class OmemoError {}

// Common errors
class InvalidKeyExchangeSignatureError extends OmemoError {}  // Bad SPK signature
class InvalidMessageHMACError extends OmemoError {}           // HMAC verification failed
class SkippingTooManyKeysError extends OmemoError {}         // Exceeded MAXSKIP
class NotEncryptedForDeviceError extends OmemoError {}       // No key for our device
class NoKeyMaterialAvailableError extends OmemoError {}      // Can't establish session
class NoSessionWithDeviceError extends OmemoError {}         // No ratchet exists
class MalformedCiphertextError extends OmemoError {}        // Decryption failed
class UnknownSignedPrekeyError extends OmemoError {}        // Unknown SPK ID
class ValidationError extends OmemoError {}                 // NEW: Input validation failed
```

### Error Recovery Strategies

```dart
// Handle encryption errors
final result = await manager.onOutgoingStanza(stanza);
if (!result.canSend) {
  for (final entry in result.deviceEncryptionErrors.entries) {
    final jid = entry.key;
    for (final error in entry.value) {
      if (error.error is NoKeyMaterialAvailableError) {
        // Retry fetching bundle
        // Or send heartbeat to establish session
        await manager.sendOmemoHeartbeat(jid);
      }
    }
  }
}

// Handle decryption errors
final decrypted = await manager.onIncomingStanza(stanza);
if (decrypted.error != null) {
  if (decrypted.error is NoSessionWithDeviceError) {
    // Request new key exchange
  } else if (decrypted.error is InvalidMessageHMACError) {
    // Message tampered or corrupted
  } else if (decrypted.error is ValidationError) {
    // NEW: Handle validation errors
    final validationError = decrypted.error as ValidationError;
    print('Invalid stanza: ${validationError.message}');
    // Reject malformed stanza
  }
}
```

## Persistence Implementation

### Required Storage

1. **Device Storage**: Current device identity
2. **Ratchet Storage**: Active Double Ratchet sessions
3. **Device List Storage**: Known devices per JID
4. **Trust Storage**: Trust decisions per device

### Example SQLite Schema

```sql
-- Device identity
CREATE TABLE device (
  jid TEXT PRIMARY KEY,
  device_id INTEGER,
  ik_public BLOB,
  ik_private BLOB,
  spk_public BLOB,
  spk_private BLOB,
  spk_id INTEGER,
  spk_signature BLOB,
  old_spk_public BLOB,
  old_spk_private BLOB,
  old_spk_id INTEGER
);

-- One-time prekeys
CREATE TABLE opks (
  id INTEGER PRIMARY KEY,
  public_key BLOB,
  private_key BLOB
);

-- Ratchets
CREATE TABLE ratchets (
  jid TEXT,
  device_id INTEGER,
  ratchet_data BLOB,  -- Serialized OmemoDoubleRatchet
  PRIMARY KEY (jid, device_id)
);

-- Device lists
CREATE TABLE device_lists (
  jid TEXT PRIMARY KEY,
  devices TEXT  -- JSON array of device IDs
);

-- Trust (BTBV)
CREATE TABLE trust (
  jid TEXT,
  device_id INTEGER,
  trust_state INTEGER,
  enabled BOOLEAN,
  PRIMARY KEY (jid, device_id)
);
```

## XMPP Integration

### Publishing Device Bundle

```xml
<iq type='set' id='1'>
  <pubsub xmlns='http://jabber.org/protocol/pubsub'>
    <publish node='urn:xmpp:omemo:2:bundles:31415'>
      <item id='current'>
        <bundle xmlns='urn:xmpp:omemo:2'>
          <spk id='1'>base64-encoded-spk</spk>
          <spks>base64-signature</spks>
          <ik>base64-encoded-ik</ik>
          <prekeys>
            <pk id='1'>base64-encoded-opk1</pk>
            <pk id='2'>base64-encoded-opk2</pk>
            <!-- More OPKs -->
          </prekeys>
        </bundle>
      </item>
    </publish>
  </pubsub>
</iq>
```

### Fetching Device Lists

```xml
<iq type='get' to='bob@example.com' id='2'>
  <pubsub xmlns='http://jabber.org/protocol/pubsub'>
    <items node='urn:xmpp:omemo:2:devices'/>
  </pubsub>
</iq>
```

### OMEMO Message Format

```xml
<message from='alice@example.com' to='bob@example.com'>
  <encrypted xmlns='urn:xmpp:omemo:2'>
    <header sid='31415'>
      <keys jid='bob@example.com'>
        <key rid='27183' kex='true'>base64-key-material</key>
      </keys>
    </header>
    <payload>base64-encrypted-payload</payload>
  </encrypted>
</message>
```

## Security Considerations

### Key Rotation
- **SPK Rotation**: Rotate signed prekey periodically (e.g., weekly)
- **OPK Replenishment**: Maintain 25+ OPKs, replenish to 100 when low
- **Ratchet Limits**: Consider removing old inactive ratchets

### Forward Secrecy
- Each message uses unique encryption keys
- Compromised keys don't affect past messages
- OPKs are single-use for initial key exchanges

### Trust Decisions
- Never automatically trust new devices in sensitive contexts
- Implement fingerprint verification UI
- Consider trust-on-first-use (TOFU) policies

### Message Validation
- Always verify HMAC before decryption using constant-time comparison
- Validate SCE timestamps and format
- Check sender JID matches envelope
- NEW: Automatic input validation prevents malformed stanza processing

### Timing Attack Protection (NEW)
- Cryptographic operations use constant-time comparisons
- HMAC verification resistant to timing analysis
- Enhanced security for sensitive operations:
  ```dart
  // Use constant-time comparison for cryptographic values
  import 'package:omemo_dart/src/utils/list_utils.dart';
  final isValid = constantTimeListsEqual(computedHmac, receivedHmac);
  ```

## Performance Optimization

### Bundle Fetching
- Cache bundles temporarily
- Batch fetch for multiple devices
- Implement exponential backoff for failures

### Ratchet Management
- Lazy-load ratchets from storage
- Implement LRU cache for active ratchets
- Clean up stale sessions periodically

### Prekey Management
- Pre-generate OPKs in background
- Batch OPK generation operations
- Monitor OPK consumption rate

## Testing

### Unit Testing

```dart
test('encrypt and decrypt message', () async {
  final aliceManager = await createTestManager('alice@test.com');
  final bobManager = await createTestManager('bob@test.com');
  
  // Setup mock bundle exchange
  setupBundleExchange(aliceManager, bobManager);
  
  // Encrypt from Alice
  final encrypted = await aliceManager.onOutgoingStanza(
    OmemoOutgoingStanza(['bob@test.com'], 'Hello Bob!'),
  );
  
  // Decrypt at Bob
  final decrypted = await bobManager.onIncomingStanza(
    createIncomingStanza(encrypted, 'alice@test.com'),
  );
  
  expect(decrypted.payload, equals('Hello Bob!'));
});
```

### Integration Testing

```dart
test('full message flow with persistence', () async {
  final storage = TestPersistentStorage();
  
  final alice = await createManagerWithStorage('alice@test.com', storage);
  final bob = await createManagerWithStorage('bob@test.com', storage);
  
  // Test message exchange
  // Test persistence
  // Test recovery after restart
});
```

## Common Patterns

### Session Establishment

```dart
// Proactive session establishment
Future<void> establishSession(String jid) async {
  // Send heartbeat to create ratchets
  await manager.sendOmemoHeartbeat(jid);
}

// Reactive establishment on first message
Future<void> sendMessage(String jid, String content) async {
  final result = await manager.onOutgoingStanza(
    OmemoOutgoingStanza([jid], content),
  );
  
  if (!result.canSend && hasNoKeyMaterialError(result)) {
    // Fetch bundles and retry
    await establishSession(jid);
    // Retry encryption
  }
}
```

### Device List Synchronization

```dart
// Handle device list updates
void onDeviceListNotification(String jid, List<int> devices) async {
  await manager.onDeviceListUpdate(jid, devices);
  
  // Check for new devices
  final fingerprints = await manager.getFingerprintsForJid(jid);
  for (final fp in fingerprints ?? []) {
    if (!isKnownDevice(fp)) {
      // New device detected
      notifyUserOfNewDevice(jid, fp);
    }
  }
}
```

### Message Catchup (MAM)

```dart
// Process historical messages
Future<void> processMAMMessages(List<XMPPMessage> messages) async {
  for (final msg in messages) {
    final stanza = OmemoIncomingStanza(
      msg.from,
      msg.deviceId,
      msg.keys,
      msg.payload,
      true,  // Mark as catchup
    );
    
    final result = await manager.onIncomingStanza(stanza);
    
    // Don't replace OPKs for catchup messages
    if (result.usedOpkId != null && !msg.isCatchup) {
      await manager.replaceOnetimePrekey(result.usedOpkId);
    }
  }
}
```

## Debugging

### Enable Logging

```dart
import 'package:logging/logging.dart';

void setupLogging() {
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    print('${record.level.name}: ${record.time}: '
          '${record.loggerName}: ${record.message}');
  });
}
```

### Common Issues

1. **No devices found**: Check device list fetching and PubSub subscriptions
2. **Bundle fetch failures**: Verify PubSub permissions and node configuration  
3. **Decryption failures**: Check trust settings and ratchet state
4. **Missing OPKs**: Ensure proper replenishment after key exchanges

## Migration Guide

See [MIGRATION.md](MIGRATION.md) for upgrading from older versions.

## Support

- GitHub Issues: https://github.com/PapaTutuWawa/omemo_dart
- XMPP XEPs: XEP-0384 (OMEMO), XEP-0420 (SCE)
- Signal Protocol Docs: https://signal.org/docs/
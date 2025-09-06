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
// All classes available from main import
import 'package:omemo_dart/omemo_dart.dart';

// Automatic validation in OmemoManager (happens internally)
final result = await manager.onOutgoingStanza(stanza);
// ValidationError automatically returned if stanza is invalid

// Manual validation if needed (StanzaValidator is exported)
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
final isEqual = listsEqual(hmac1, hmac2);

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

### Import Statement

**Important:** All public APIs are exported from the main package. You only need:

```dart
import 'package:omemo_dart/omemo_dart.dart';
```

This single import provides access to all classes, functions, and types. **Never import from `/src/` paths.**

### 1. Device Initialization

Every OMEMO client needs a device identity:

```dart
// No other imports needed - everything is in omemo_dart.dart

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

## Library Boundaries

### Understanding What the Library Provides vs. What You Must Implement

This section clarifies the critical distinction between **omemo_dart library APIs** and **consumer implementation requirements**. Understanding these boundaries is essential for successful integration.

> **⚠️ Important**: This library provides OMEMO encryption/decryption functionality, but **does not** include XMPP communication, persistence, or UI components. These must be implemented by your consuming project.

### 🏛️ Library Provides

The `omemo_dart` library includes all core OMEMO functionality:

#### Core Encryption Components
```dart
// All provided by omemo_dart - no implementation needed
import 'package:omemo_dart/omemo_dart.dart';

// Main manager for all OMEMO operations
final manager = OmemoManager(/* your callbacks */);

// Device identity management
final device = await OmemoDevice.generateNewDevice('alice@example.com');

// Encryption/decryption
final encrypted = await manager.onOutgoingStanza(stanza);
final decrypted = await manager.onIncomingStanza(stanza);

// Trust management (with built-in BTBV manager)
final trustManager = BlindTrustBeforeVerificationTrustManager();

// Validation and error handling
final validation = StanzaValidator.validateOutgoing(stanza);

// Convenience XML building
final xmlStanza = result.buildMessageStanza(fromJid: 'alice@example.com', toJid: 'bob@example.com');
```

#### Complete Library API Surface
- **OmemoManager**: All encryption/decryption operations
- **OmemoDevice**: Device identity generation and management
- **BlindTrustBeforeVerificationTrustManager**: Default trust implementation
- **All Result Types**: `EncryptionResult`, `DecryptionResult`, error types
- **All Stanza Types**: `OmemoOutgoingStanza`, `OmemoIncomingStanza`, `EncryptedKey`
- **Validation**: `StanzaValidator` for input validation
- **Bundle Types**: `OmemoBundle`, `OmemoKeyPair` for device key management
- **Error Types**: All `OmemoError` subclasses with detailed error information
- **Utility Functions**: Cryptographic helpers and XML building methods

### 👷 Consumer Must Implement

Your consuming project **must** provide these integration components:

#### 1. XMPP Communication Layer

**Required callback functions** that connect omemo_dart to your XMPP library:

```dart
// CONSUMER IMPLEMENTATION - connect to your XMPP library
Future<void> sendEmptyOmemoMessageImpl(EncryptionResult result, String recipientJid) async {
  // Build XMPP stanza from EncryptionResult and send via your XMPP client
  final xmlStanza = result.buildMessageStanza(
    fromJid: myJid,
    toJid: recipientJid,
    messageId: generateMessageId(),
  );
  await xmppClient.sendStanza(xmlStanza);
}

Future<List<int>?> fetchDeviceListImpl(String jid) async {
  // Query PubSub node 'urn:xmpp:omemo:2:devices' via your XMPP client
  final iq = await xmppClient.queryPubSub(jid, 'urn:xmpp:omemo:2:devices');
  return parseDeviceListFromXML(iq);
}

Future<OmemoBundle?> fetchDeviceBundleImpl(String jid, int deviceId) async {
  // Query PubSub node 'urn:xmpp:omemo:2:bundles:$deviceId' via your XMPP client  
  final iq = await xmppClient.queryPubSub(jid, 'urn:xmpp:omemo:2:bundles:$deviceId');
  return OmemoBundle.fromXML(iq);
}

Future<void> subscribeToDeviceListNodeImpl(String jid) async {
  // Subscribe to device list updates via PubSub
  await xmppClient.subscribeToPubSub(jid, 'urn:xmpp:omemo:2:devices');
}

Future<void> publishDeviceBundleImpl(OmemoDevice device) async {
  // Publish device bundle to your own PubSub node
  final bundle = await device.toBundle();
  await xmppClient.publishToPubSub('urn:xmpp:omemo:2:bundles:${device.id}', bundle.toXML());
}
```

#### 2. Persistence Layer (Optional but Recommended)

**Optional callback functions** for persistent storage:

```dart
// CONSUMER IMPLEMENTATION - integrate with your storage solution
Future<void> commitRatchetsImpl(List<OmemoRatchetData> ratchets) async {
  // Save ratchet sessions to SQLite/Hive/File storage
  for (final ratchet in ratchets) {
    await database.saveRatchet(ratchet.jid, ratchet.deviceId, ratchet.serialize());
  }
}

Future<void> commitDeviceListImpl(String jid, List<int> devices) async {
  // Save known device list for JID
  await database.saveDeviceList(jid, devices);
}

Future<OmemoDataPackage?> loadRatchetsImpl(String jid) async {
  // Load all ratchet sessions for a JID from storage
  final ratchetData = await database.loadRatchetsForJid(jid);
  return OmemoDataPackage.fromSerialized(ratchetData);
}
```

#### 3. SCE Envelope Construction

**Consumer responsibility** to build XEP-0420 Stanza Content Encryption envelopes:

```dart
// CONSUMER IMPLEMENTATION - build SCE envelopes for your message content
// Standardized SCE Helper (consistent across all documentation)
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
    buffer.write('<rpad>${generateRandomPadding()}</rpad>');
    
    // From JID
    buffer.write('<from jid="$from"/>');
    
    // To JID (optional)
    if (to != null) {
      buffer.write('<to jid="$to"/>');
    }
    
    // Timestamp
    final time = timestamp ?? DateTime.now().toUtc();
    buffer.write('<time stamp="${time.toIso8601String()}"/>');
    
    buffer.write('</envelope>');
    return buffer.toString();
  }
}

// Helper function you must implement
String generateRandomPadding() {
  final random = Random.secure();
  final length = 16 + random.nextInt(185); // 16-200 characters (XEP-0420 recommendation)
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(length, (index) => chars[random.nextInt(chars.length)]).join();
}
```

#### 4. Message Integration Flow

**Consumer responsibility** to integrate OMEMO into your message handling:

```dart
// CONSUMER IMPLEMENTATION - integrate with your message sending
Future<void> sendEncryptedMessage(String toJid, String messageBody) async {
  // 1. Build SCE envelope (your responsibility)
  final envelope = SCEHelper.createEnvelope(
    content: messageBody,
    from: myJid,
    to: toJid, // Optional recipient JID
  );
  
  // 2. Encrypt using library (library provides this)
  final result = await omemoManager.onOutgoingStanza(
    OmemoOutgoingStanza([toJid], envelope),
  );
  
  // 3. Handle result and send via XMPP (your responsibility)
  if (result.canSend) {
    final xmlStanza = result.buildMessageStanza(
      fromJid: myJid,
      toJid: toJid,
      messageId: generateMessageId(),
    );
    await xmppClient.sendStanza(xmlStanza);
  } else {
    // Handle encryption errors
    for (final error in result.deviceEncryptionErrors.values.expand((e) => e)) {
      print('Encryption failed: ${error.error}');
    }
  }
}

// CONSUMER IMPLEMENTATION - integrate with your message receiving
Future<void> handleIncomingMessage(XMPPMessage message) async {
  if (message.hasOMEMOEncryption) {
    // Extract OMEMO data from XMPP stanza (your responsibility)
    final encryptedKeys = extractEncryptedKeys(message.xml);
    final payload = extractPayload(message.xml);
    final senderDeviceId = extractSenderDeviceId(message.xml);
    
    // Decrypt using library (library provides this)
    final result = await omemoManager.onIncomingStanza(
      OmemoIncomingStanza(message.from, senderDeviceId, encryptedKeys, payload, false),
    );
    
    // Process decrypted content (your responsibility)
    if (result.error == null && result.payload != null) {
      final plaintext = extractContentFromSCE(result.payload!);
      await displayMessage(message.from, plaintext);
    } else {
      print('Decryption failed: ${result.error}');
    }
  }
}
```

### 📝 Example Helpers

The library documentation includes **example implementations** that are **NOT part of the library**:

> **🚨 Critical**: These are examples only. You must implement these functions in your consuming project.

```dart
// EXAMPLE ONLY - Consumer must implement
String generateRandomString(int length) {
  const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final random = Random.secure();
  return List.generate(length, (index) => chars[random.nextInt(chars.length)]).join();
}

// EXAMPLE ONLY - Consumer must implement  
Future<void> sendXMPPMessage(EncryptionResult result) async {
  // This is just an example - integrate with your actual XMPP client
  final stanza = result.buildMessageStanza(
    fromJid: 'alice@example.com',
    toJid: 'bob@example.com',
    messageId: 'msg-123',
  );
  // Send stanza via your XMPP library
}

// EXAMPLE ONLY - Consumer must implement
Future<void> setupMockBundles(OmemoManager alice, OmemoManager bob) async {
  // Example of how to exchange bundles for testing
  final aliceDevice = await alice.getDevice();
  final bobDevice = await bob.getDevice();
  final aliceBundle = await aliceDevice.toBundle();
  final bobBundle = await bobDevice.toBundle();
  // Exchange bundles through your bundle fetching mechanism
}
```

### Integration Flow Summary

```
┌─────────────────────────────────────────────────────────┐
│                   Your Application                       │
│                                                         │
│  ┌─────────────────┐    ┌─────────────────────────────┐  │
│  │   XMPP Client   │    │     omemo_dart Library      │  │
│  │  (You provide)  │◄──►│    (Library provides)       │  │
│  └─────────────────┘    └─────────────────────────────┘  │
│           │                        │                     │
│  ┌─────────────────┐    ┌─────────────────────────────┐  │
│  │   Persistence   │    │      Trust Manager          │  │
│  │  (You provide)  │◄──►│    (Library provides)       │  │
│  └─────────────────┘    └─────────────────────────────┘  │
│                                                         │
│  Consumer Responsibilities:     Library Responsibilities: │
│  • XMPP communication         • OMEMO encryption        │
│  • SCE envelope building       • Key management         │  
│  • Persistence (optional)      • Trust decisions        │
│  • UI integration              • XML building helpers   │
│  • Bundle fetching/publishing  • Validation & errors    │
└─────────────────────────────────────────────────────────┘
```

### Quick Integration Checklist

**Before you begin:**
- [ ] Choose your XMPP library (moxxmpp, xmpp_stone, etc.)
- [ ] Choose your persistence solution (SQLite, Hive, etc.)
- [ ] Understand SCE envelope requirements (XEP-0420)

**Required implementations:**
- [ ] `sendEmptyOmemoMessageImpl` - Send heartbeats via XMPP
- [ ] `fetchDeviceListImpl` - Query device lists via PubSub  
- [ ] `fetchDeviceBundleImpl` - Query device bundles via PubSub
- [ ] `subscribeToDeviceListNodeImpl` - Subscribe to device list updates
- [ ] `publishDeviceBundleImpl` - Publish your device bundle
- [ ] SCE envelope construction for your message content
- [ ] Message integration (encrypt outgoing, decrypt incoming)

**Optional but recommended:**
- [ ] Persistence callbacks for session/device storage
- [ ] Custom trust manager (if not using BTBV)
- [ ] Error handling and retry logic

### Common Integration Mistakes

1. **🚫 Importing from /src/ paths** 
   - Use only `import 'package:omemo_dart/omemo_dart.dart';`

2. **🚫 Expecting library to handle XMPP communication**
   - Library only provides encryption - you handle XMPP transport

3. **🚫 Not implementing required callbacks**
   - All callback functions must be implemented for proper operation

4. **🚫 Missing SCE envelope construction**
   - Library doesn't build message content - you must create XEP-0420 envelopes

5. **🚫 Ignoring validation errors**
   - Always handle `ValidationError` types returned by the library

For detailed integration examples, see:
- [Quick Start Guide](.claude/docs/omemo-quick-start.md)
- [XMPP Integration Guide](.claude/docs/omemo-xmpp-integration.md)
- [Persistence Guide](.claude/docs/omemo-persistence.md)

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
// See implementation example: sendEmptyOmemoMessageImpl (line 289)
typedef SendEmptyOmemoMessageFunction = Future<void> Function(
  EncryptionResult result,
  String recipientJid,
);

// Fetch device list for JID  
// See implementation example: fetchDeviceListImpl (line 299)
typedef FetchDeviceListFunction = Future<List<int>?> Function(String jid);

// Fetch device bundle
// See implementation example: fetchDeviceBundleImpl (line 305)
typedef FetchDeviceBundleFunction = Future<OmemoBundle?> Function(
  String jid,
  int id,
);

// Subscribe to device list updates
// See implementation example: subscribeToDeviceListNodeImpl (line 311)
typedef DeviceListSubscribeFunction = Future<void> Function(String jid);

// Publish own device bundle
// See implementation example: publishDeviceBundleImpl (line 316)
typedef PublishDeviceBundleFunction = Future<void> Function(OmemoDevice device);
```

### Persistence Callbacks

```dart
// Commit ratchets to storage
// See implementation example: commitRatchetsImpl (line 329)
typedef CommitRatchetsCallback = Future<void> Function(
  List<OmemoRatchetData> ratchets,
);

// Commit device list
// See implementation example: commitDeviceListImpl (line 336)
typedef CommitDeviceListCallback = Future<void> Function(
  String jid,
  List<int> devices,
);

// Commit device updates
// See implementation template: .claude/resources/implementation-templates.md
typedef CommitDeviceCallback = Future<void> Function(OmemoDevice device);

// Remove ratchets
// See implementation template: .claude/resources/implementation-templates.md
typedef RemoveRatchetsFunction = Future<void> Function(
  List<RatchetMapKey> ratchets,
);

// Load ratchets for JID
// See implementation example: loadRatchetsImpl (line 341)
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

> **📚 For comprehensive troubleshooting guidance, see:** [Troubleshooting Guide](.claude/resources/troubleshooting-guide.md)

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
  final isValid = listsEqual(computedHmac, receivedHmac);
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
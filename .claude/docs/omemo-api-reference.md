# OMEMO Dart API Reference

## Core Classes

### OmemoManager

The main interface for OMEMO encryption and decryption operations.

```dart
class OmemoManager {
  OmemoManager(
    OmemoDevice device,
    TrustManager trustManager,
    SendEmptyOmemoMessageFunction sendEmptyOmemoMessageImpl,
    FetchDeviceListFunction fetchDeviceListImpl,
    FetchDeviceBundleFunction fetchDeviceBundleImpl,
    DeviceListSubscribeFunction subscribeToDeviceListNodeImpl,
    PublishDeviceBundleFunction publishDeviceBundle, {
    CommitRatchetsCallback commitRatchets = commitRatchetsStub,
    CommitDeviceListCallback commitDeviceList = commitDeviceListStub,
    CommitDeviceCallback commitDevice = commitDeviceStub,
    RemoveRatchetsFunction removeRatchets = removeRatchetsStub,
    LoadRatchetsCallback loadRatchets = loadRatchetsStub,
  });
}
```

#### Methods

##### `onOutgoingStanza`
```dart
Future<EncryptionResult> onOutgoingStanza(OmemoOutgoingStanza stanza)
```
Encrypts a message for multiple recipients.

**Parameters:**
- `stanza`: The outgoing stanza containing recipients and payload

**Returns:** `EncryptionResult` containing:
- `ciphertext`: Encrypted payload bytes
- `encryptedKeys`: Map of JID to list of encrypted keys
- `deviceEncryptionErrors`: Map of JID to encryption errors
- `canSend`: Whether message can be sent

**Example:**
```dart
final result = await manager.onOutgoingStanza(
  OmemoOutgoingStanza(['bob@example.com'], 'Hello!'),
);
```

##### `onIncomingStanza`
```dart
Future<DecryptionResult> onIncomingStanza(OmemoIncomingStanza stanza)
```
Decrypts an incoming OMEMO message.

**Parameters:**
- `stanza`: The incoming stanza with encrypted content

**Returns:** `DecryptionResult` containing:
- `payload`: Decrypted message string
- `error`: Any decryption error
- `usedOpkId`: ID of used one-time prekey (if key exchange)

**Example:**
```dart
final result = await manager.onIncomingStanza(
  OmemoIncomingStanza(senderJid, deviceId, keys, payload, false),
);
```

##### `sendOmemoHeartbeat`
```dart
Future<void> sendOmemoHeartbeat(String jid)
```
Sends an empty OMEMO message to establish sessions.

**Parameters:**
- `jid`: Target JID for heartbeat

**Example:**
```dart
await manager.sendOmemoHeartbeat('bob@example.com');
```

##### `onDeviceListUpdate`
```dart
Future<void> onDeviceListUpdate(String jid, List<int> devices)
```
Updates the device list for a JID.

**Parameters:**
- `jid`: The JID whose device list changed
- `devices`: New list of device IDs

**Example:**
```dart
await manager.onDeviceListUpdate('bob@example.com', [12345, 67890]);
```

##### `getFingerprintsForJid`
```dart
Future<List<DeviceFingerprint>?> getFingerprintsForJid(String jid)
```
Gets fingerprints for all devices of a JID.

**Parameters:**
- `jid`: The JID to get fingerprints for

**Returns:** List of `DeviceFingerprint` objects or null

**Example:**
```dart
final fingerprints = await manager.getFingerprintsForJid('bob@example.com');
```

##### `removeRatchet`
```dart
Future<void> removeRatchet(RatchetMapKey key)
```
Removes a specific ratchet session.

**Parameters:**
- `key`: The ratchet key identifying the session

**Example:**
```dart
await manager.removeRatchet(RatchetMapKey('bob@example.com', 12345));
```

##### `removeAllRatchets`
```dart
Future<void> removeAllRatchets(String jid)
```
Removes all ratchet sessions for a JID.

**Parameters:**
- `jid`: The JID whose ratchets to remove

**Example:**
```dart
await manager.removeAllRatchets('bob@example.com');
```

##### `ratchetAcknowledged`
```dart
Future<void> ratchetAcknowledged(String jid, int device)
```
Acknowledges a ratchet session after successful message exchange.

**Parameters:**
- `jid`: The JID of the ratchet
- `device`: The device ID

**Example:**
```dart
await manager.ratchetAcknowledged('bob@example.com', 12345);
```

##### `getDevice`
```dart
Future<OmemoDevice> getDevice()
```
Gets the current device identity.

**Returns:** The `OmemoDevice` instance

**Example:**
```dart
final device = await manager.getDevice();
```

##### `getDeviceId`
```dart
int getDeviceId()
```
Gets the current device ID.

**Returns:** The device ID as integer

**Example:**
```dart
final id = manager.getDeviceId();
```

##### `replaceOnetimePrekey`
```dart
Future<void> replaceOnetimePrekey(int opkId)
```
Replaces a used one-time prekey.

**Parameters:**
- `opkId`: The ID of the OPK to replace

**Example:**
```dart
await manager.replaceOnetimePrekey(42);
```

##### `onNewConnection`
```dart
Future<void> onNewConnection()
```
Called after XMPP reconnection to reset state.

**Example:**
```dart
await manager.onNewConnection();
```

### OmemoDevice

Represents an OMEMO device identity with cryptographic keys.

```dart
class OmemoDevice {
  const OmemoDevice(
    String jid,
    int id,
    OmemoKeyPair ik,
    OmemoKeyPair spk,
    int spkId,
    List<int> spkSignature,
    OmemoKeyPair? oldSpk,
    int? oldSpkId,
    Map<int, OmemoKeyPair> opks,
    String? label,
  );
}
```

#### Static Methods

##### `generateNewDevice`
```dart
static Future<OmemoDevice> generateNewDevice(
  String jid, {
  int opkAmount = 100,
})
```
Generates a new device identity.

**Parameters:**
- `jid`: The bare JID for this device
- `opkAmount`: Number of one-time prekeys (min 25)

**Returns:** New `OmemoDevice` instance

**Example:**
```dart
final device = await OmemoDevice.generateNewDevice(
  'alice@example.com',
  opkAmount: 100,
);
```

#### Instance Methods

##### `toBundle`
```dart
Future<OmemoBundle> toBundle()
```
Converts device to bundle for publishing.

**Returns:** `OmemoBundle` for PubSub publishing

**Example:**
```dart
final bundle = await device.toBundle();
```

##### `getFingerprint`
```dart
Future<String> getFingerprint()
```
Gets the device fingerprint for verification.

**Returns:** Hex-encoded fingerprint string

**Example:**
```dart
final fingerprint = await device.getFingerprint();
print('Fingerprint: $fingerprint');
```

##### `replaceOnetimePrekey`
```dart
Future<OmemoDevice> replaceOnetimePrekey(int id)
```
Replaces a specific one-time prekey.

**Parameters:**
- `id`: The OPK ID to replace

**Returns:** New device with replaced OPK

**Example:**
```dart
final updatedDevice = await device.replaceOnetimePrekey(42);
```

##### `replaceSignedPrekey`
```dart
Future<OmemoDevice> replaceSignedPrekey()
```
Rotates the signed prekey.

**Returns:** New device with new SPK

**Example:**
```dart
final updatedDevice = await device.replaceSignedPrekey();
```

##### `withNewId`
```dart
OmemoDevice withNewId()
```
Creates device with new random ID.

**Returns:** Device with new ID

**Example:**
```dart
final newDevice = device.withNewId();
```

### Trust Management

#### TrustManager (Abstract)

Base class for trust management implementations.

```dart
abstract class TrustManager {
  Future<bool> isTrusted(String jid, int deviceId);
  Future<void> onNewSession(String jid, int deviceId);
  Future<bool> isEnabled(String jid, int deviceId);
  Future<void> setEnabled(String jid, int deviceId, bool enabled);
  Future<void> removeTrustDecisionsForJid(String jid);
  Future<void> loadTrustData(String jid);
}
```

#### BlindTrustBeforeVerificationTrustManager

BTBV trust manager implementation.

```dart
class BlindTrustBeforeVerificationTrustManager extends TrustManager {
  BlindTrustBeforeVerificationTrustManager({
    BTBVLoadDataCallback loadData = btbvLoadDataStub,
    BTBVTrustCommitCallback commit = btbvCommitStub,
    BTBVRemoveTrustForJidCallback removeTrust = btbvRemoveTrustStub,
  });
}
```

##### Methods

###### `isTrusted`
```dart
Future<bool> isTrusted(String jid, int deviceId)
```
Checks if a device is trusted.

**Parameters:**
- `jid`: The JID of the device owner
- `deviceId`: The device ID

**Returns:** `true` if trusted, `false` otherwise

**Example:**
```dart
final trusted = await trustManager.isTrusted('bob@example.com', 12345);
```

###### `setTrust`
```dart
Future<void> setTrust(String jid, int deviceId, BTBVTrustState state)
```
Sets the trust state for a device.

**Parameters:**
- `jid`: The JID
- `deviceId`: The device ID
- `state`: The trust state

**Example:**
```dart
await trustManager.setTrust(
  'bob@example.com',
  12345,
  BTBVTrustState.verified,
);
```

###### `isEnabled`
```dart
Future<bool> isEnabled(String jid, int deviceId)
```
Checks if a device is enabled for encryption.

**Parameters:**
- `jid`: The JID
- `deviceId`: The device ID

**Returns:** `true` if enabled

**Example:**
```dart
final enabled = await trustManager.isEnabled('bob@example.com', 12345);
```

###### `setEnabled`
```dart
Future<void> setEnabled(String jid, int deviceId, bool enabled)
```
Enables or disables a device.

**Parameters:**
- `jid`: The JID
- `deviceId`: The device ID
- `enabled`: Whether to enable

**Example:**
```dart
await trustManager.setEnabled('bob@example.com', 12345, false);
```

#### BTBVTrustState Enum

```dart
enum BTBVTrustState {
  notTrusted(1),   // Explicitly distrusted
  blindTrust(2),   // Default trust without verification
  verified(3),     // Verified through fingerprint
}
```

### Message Types

#### OmemoOutgoingStanza

```dart
class OmemoOutgoingStanza {
  const OmemoOutgoingStanza(
    List<String> recipientJids,
    String? payload,
  );
  
  final List<String> recipientJids;  // Target JIDs
  final String? payload;              // Content to encrypt
}
```

**Example:**
```dart
final stanza = OmemoOutgoingStanza(
  ['bob@example.com', 'charlie@example.com'],
  '<envelope>...</envelope>',
);
```

#### OmemoIncomingStanza

```dart
class OmemoIncomingStanza {
  const OmemoIncomingStanza(
    String bareSenderJid,
    int senderDeviceId,
    List<EncryptedKey> keys,
    String? payload,
    bool isCatchup,
  );
  
  final String bareSenderJid;        // Sender's bare JID
  final int senderDeviceId;          // Sender's device ID
  final List<EncryptedKey> keys;     // Encrypted keys
  final String? payload;              // Base64 ciphertext
  final bool isCatchup;              // From MAM/history
}
```

**Example:**
```dart
final stanza = OmemoIncomingStanza(
  'bob@example.com',
  12345,
  [EncryptedKey(67890, 'base64key', true)],
  'base64payload',
  false,
);
```

#### EncryptedKey

```dart
class EncryptedKey {
  const EncryptedKey(
    int rid,
    String value,
    bool kex,
  );
  
  final int rid;        // Recipient device ID
  final String value;   // Base64 encoded key material
  final bool kex;       // Contains key exchange data
}
```

**Example:**
```dart
final key = EncryptedKey(
  12345,                      // Device ID
  'base64encodedkey...',      // Key material
  true,                       // Has key exchange
);
```

### Results

#### EncryptionResult

```dart
class EncryptionResult {
  const EncryptionResult(
    List<int>? ciphertext,
    Map<String, List<EncryptedKey>> encryptedKeys,
    Map<String, List<EncryptToJidError>> deviceEncryptionErrors,
    Map<String, List<int>> newRatchets,
    Map<String, List<int>> replacedRatchets,
    bool canSend,
  );
  
  final List<int>? ciphertext;                                    // Encrypted bytes
  final Map<String, List<EncryptedKey>> encryptedKeys;           // Keys per JID
  final Map<String, List<EncryptToJidError>> deviceEncryptionErrors;
  final Map<String, List<int>> newRatchets;                      // New sessions
  final Map<String, List<int>> replacedRatchets;                 // Replaced sessions
  final bool canSend;                                            // Success flag
}
```

**Example:**
```dart
if (result.canSend) {
  sendMessage(result.ciphertext, result.encryptedKeys);
} else {
  handleErrors(result.deviceEncryptionErrors);
}
```

#### DecryptionResult

```dart
class DecryptionResult {
  const DecryptionResult(
    String? payload,
    int? usedOpkId,
    Map<String, List<int>> newRatchets,
    Map<String, List<int>> replacedRatchets,
    OmemoError? error,
  );
  
  final String? payload;                      // Decrypted text
  final int? usedOpkId;                      // OPK to replace
  final Map<String, List<int>> newRatchets;
  final Map<String, List<int>> replacedRatchets;
  final OmemoError? error;                   // Error if any
}
```

**Example:**
```dart
if (result.error == null) {
  displayMessage(result.payload);
  if (result.usedOpkId != null) {
    await manager.replaceOnetimePrekey(result.usedOpkId);
  }
} else {
  handleDecryptionError(result.error);
}
```

### Error Types

#### OmemoError (Abstract Base)

```dart
abstract class OmemoError {}
```

All OMEMO errors extend this base class.

#### Specific Errors

##### InvalidKeyExchangeSignatureError
```dart
class InvalidKeyExchangeSignatureError extends OmemoError {}
```
SPK signature verification failed during X3DH.

##### InvalidMessageHMACError
```dart
class InvalidMessageHMACError extends OmemoError {}
```
Message authentication failed.

##### SkippingTooManyKeysError
```dart
class SkippingTooManyKeysError extends OmemoError {}
```
Too many messages skipped in ratchet.

##### NotEncryptedForDeviceError
```dart
class NotEncryptedForDeviceError extends OmemoError {}
```
No encrypted key for our device.

##### UnknownSignedPrekeyError
```dart
class UnknownSignedPrekeyError extends OmemoError {}
```
Unknown SPK ID in key exchange.

##### NoKeyMaterialAvailableError
```dart
class NoKeyMaterialAvailableError extends OmemoError {}
```
Cannot establish session (no bundle).

##### NoSessionWithDeviceError
```dart
class NoSessionWithDeviceError extends OmemoError {}
```
No ratchet exists for sender.

##### MalformedCiphertextError
```dart
class MalformedCiphertextError extends OmemoError {
  final Object ex;  // Original exception
}
```
Decryption failed.

##### MalformedEncryptedKeyError
```dart
class MalformedEncryptedKeyError extends OmemoError {}
```
Empty or invalid key element.

##### EncryptToJidError
```dart
class EncryptToJidError extends OmemoError {
  final int? device;
  final OmemoError error;
}
```
Wraps device-specific encryption errors.

### Bundle and Keys

#### OmemoBundle

```dart
class OmemoBundle {
  const OmemoBundle(
    String jid,
    int id,
    String spk,
    int spkId,
    String spkSignature,
    String ik,
    Map<int, String> opks,
    String? label,
  );
  
  final String jid;                  // Device owner JID
  final int id;                      // Device ID
  final String spk;                  // Base64 SPK
  final int spkId;                   // SPK ID
  final String spkSignature;         // Base64 signature
  final String ik;                   // Base64 identity key
  final Map<int, String> opks;       // Base64 OPKs
  final String? label;               // Optional device label
}
```

#### OmemoKeyPair

```dart
class OmemoKeyPair {
  final OmemoPublicKey pk;   // Public key
  final OmemoPrivateKey sk;  // Private key
  
  static Future<OmemoKeyPair> generateNewPair(KeyPairType type);
}
```

#### RatchetMapKey

```dart
class RatchetMapKey {
  const RatchetMapKey(String jid, int deviceId);
  
  final String jid;
  final int deviceId;
}
```

Identifies a specific ratchet session.

#### DeviceFingerprint

```dart
class DeviceFingerprint {
  const DeviceFingerprint(
    int deviceId,
    String fingerprint,
  );
  
  final int deviceId;
  final String fingerprint;
}
```

### Callback Types

#### Required Callbacks

```dart
// Send empty OMEMO message
typedef SendEmptyOmemoMessageFunction = Future<void> Function(
  EncryptionResult result,
  String recipientJid,
);

// Fetch device list
typedef FetchDeviceListFunction = Future<List<int>?> Function(
  String jid,
);

// Fetch device bundle
typedef FetchDeviceBundleFunction = Future<OmemoBundle?> Function(
  String jid,
  int id,
);

// Subscribe to device list
typedef DeviceListSubscribeFunction = Future<void> Function(
  String jid,
);

// Publish device bundle
typedef PublishDeviceBundleFunction = Future<void> Function(
  OmemoDevice device,
);
```

#### Persistence Callbacks

```dart
// Commit ratchets
typedef CommitRatchetsCallback = Future<void> Function(
  List<OmemoRatchetData> ratchets,
);

// Commit device list
typedef CommitDeviceListCallback = Future<void> Function(
  String jid,
  List<int> devices,
);

// Commit device
typedef CommitDeviceCallback = Future<void> Function(
  OmemoDevice device,
);

// Remove ratchets
typedef RemoveRatchetsFunction = Future<void> Function(
  List<RatchetMapKey> ratchets,
);

// Load ratchets
typedef LoadRatchetsCallback = Future<OmemoDataPackage?> Function(
  String jid,
);
```

#### Trust Manager Callbacks (BTBV)

```dart
// Load trust data
typedef BTBVLoadDataCallback = Future<List<BTBVTrustData>> Function(
  String jid,
);

// Commit trust decision
typedef BTBVTrustCommitCallback = Future<void> Function(
  BTBVTrustData data,
);

// Remove trust for JID
typedef BTBVRemoveTrustForJidCallback = Future<void> Function(
  String jid,
);
```

### Data Classes

#### OmemoDataPackage

```dart
class OmemoDataPackage {
  const OmemoDataPackage(
    List<int> devices,
    Map<RatchetMapKey, OmemoDoubleRatchet> ratchets,
  );
  
  final List<int> devices;                                 // Device IDs
  final Map<RatchetMapKey, OmemoDoubleRatchet> ratchets;  // Ratchet sessions
}
```

Used for loading ratchet data from persistence.

#### BTBVTrustData

```dart
class BTBVTrustData {
  const BTBVTrustData(
    String jid,
    int device,
    BTBVTrustState state,
    bool enabled,
    bool trusted,
  );
  
  final String jid;
  final int device;
  final BTBVTrustState state;
  final bool enabled;
  final bool trusted;
}
```

Trust state for persistence.

#### OmemoRatchetData

```dart
class OmemoRatchetData {
  // Serializable ratchet data
  // Implementation details vary
}
```

Ratchet state for persistence.

## Utility Functions

### X3DH Functions

```dart
// Perform X3DH key agreement
Future<List<int>> x3dhFromBundle(
  OmemoBundle bundle,
  OmemoKeyPair ik,
) async
```

### Helper Functions

```dart
// Generate random 32-bit number for IDs
int generateRandom32BitNumber()

// Generate cryptographic randomness
List<int> generateRandomBytes(int length)

// Format fingerprint for display
String formatFingerprint(String fingerprint)
```

## Constants

```dart
// OMEMO namespace
const omemoNamespace = 'urn:xmpp:omemo:2';

// SCE namespace
const sceNamespace = 'urn:xmpp:sce:1';

// Maximum skipped message keys
const maxSkip = 1000;

// Recommended OPK count
const recommendedOpkCount = 100;

// Minimum OPK count (XEP-0384)
const minimumOpkCount = 25;
```

## Extension Methods

The library may provide extension methods for easier integration:

```dart
extension OmemoStanzaExtensions on XmppStanza {
  // Extract OMEMO data from XMPP stanza
  OmemoIncomingStanza? toOmemoStanza() { }
  
  // Add OMEMO element to stanza
  void addOmemoElement(EncryptionResult result) { }
}
```

## Testing Utilities

```dart
// Create test manager
Future<OmemoManager> createTestManager(String jid)

// Create test device
Future<OmemoDevice> createTestDevice(String jid)

// Setup mock bundle exchange
void setupMockBundleExchange(
  OmemoManager alice,
  OmemoManager bob,
)
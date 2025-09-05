# Migration Guide: v0.6.0 to v0.7.0

## Overview

Version 0.7.0 represents a **complete architectural overhaul** of the omemo_dart library. While the core functionality and public API remain largely compatible, the internal structure has been completely reorganized for better maintainability, enhanced XEP-0384 compliance, and improved code organization.

### Key Highlights
- 🏗️ **Complete project restructure** - Modular architecture with clear separation of concerns
- 🔒 **Enhanced security** - Constant-time operations and improved validation
- 📦 **Better organization** - Logical grouping of models, services, and protocol components
- ✨ **New features** - Input validation, enhanced empty message handling, type-safe XML building
- 🎯 **XEP-0384 compliance** - Improved protocol implementation

## Major Breaking Changes

### 1. Complete Project Restructure

The library has been reorganized from a flat structure to a modular architecture:

#### Old Structure (v0.6.0):
```
lib/src/
├── crypto.dart
├── double_ratchet/
│   └── double_ratchet.dart
├── errors.dart
├── helpers.dart
├── keys.dart
├── omemo/
│   ├── bundle.dart
│   ├── device.dart
│   ├── encrypted_key.dart
│   ├── omemo.dart
│   └── stanza.dart
├── protobuf/
├── trust/
│   ├── base.dart
│   └── btbv.dart
└── x3dh/
    └── x3dh.dart
```

#### New Structure (v0.7.0):
```
lib/src/
├── core/                      # Core functionality
│   └── manager.dart          # OmemoManager (formerly in omemo/omemo.dart)
├── crypto/                    # Cryptographic operations
│   ├── crypto.dart           # Crypto utilities (enhanced)
│   ├── double_ratchet/       # KDF operations
│   └── x3dh/                 # X3DH implementation (moved)
├── managers/                  # New management layer
│   ├── device_list_manager.dart
│   └── ratchet_manager.dart
├── models/                    # All data models (reorganized)
│   ├── errors.dart
│   ├── keys.dart
│   └── omemo/
│       ├── device.dart
│       ├── encryption_result.dart
│       └── ratchet_data.dart
├── protocol/                  # Protocol implementation (new)
│   ├── stanza/
│   │   ├── bundle.dart       # (moved from omemo/)
│   │   ├── encrypted_key.dart # (moved from omemo/)
│   │   └── stanza.dart       # Split into Incoming/Outgoing
│   └── validators/           # New validation layer
├── ratchet/                   # Ratchet logic (reorganized)
│   └── double_ratchet/
│       └── double_ratchet.dart # (moved from src/double_ratchet/)
├── services/                  # New service layer
│   ├── decryption_service.dart
│   ├── encryption_service.dart
│   └── key_exchange_service.dart
├── trust/                     # Trust management
│   ├── base.dart
│   └── implementations/      # New subdirectory
│       └── btbv.dart         # (moved from trust/)
└── utils/                     # Utility functions
```

### 2. Import Path Changes

All import paths have changed. Here's a complete mapping:

| Old Import (v0.6.0) | New Import (v0.7.0) |
|---------------------|---------------------|
| `package:omemo_dart/src/omemo/omemo.dart` | `package:omemo_dart/src/core/manager.dart` |
| `package:omemo_dart/src/omemo/stanza.dart` | `package:omemo_dart/src/protocol/stanza/stanza.dart` |
| `package:omemo_dart/src/omemo/bundle.dart` | `package:omemo_dart/src/protocol/stanza/bundle.dart` |
| `package:omemo_dart/src/omemo/encrypted_key.dart` | `package:omemo_dart/src/protocol/stanza/encrypted_key.dart` |
| `package:omemo_dart/src/omemo/device.dart` | `package:omemo_dart/src/models/omemo/device.dart` |
| `package:omemo_dart/src/omemo/encryption_result.dart` | `package:omemo_dart/src/models/omemo/encryption_result.dart` |
| `package:omemo_dart/src/omemo/errors.dart` | `package:omemo_dart/src/models/omemo/errors.dart` |
| `package:omemo_dart/src/omemo/fingerprint.dart` | `package:omemo_dart/src/models/omemo/fingerprint.dart` |
| `package:omemo_dart/src/omemo/ratchet_data.dart` | `package:omemo_dart/src/models/omemo/ratchet_data.dart` |
| `package:omemo_dart/src/omemo/ratchet_map_key.dart` | `package:omemo_dart/src/models/omemo/ratchet_map_key.dart` |
| `package:omemo_dart/src/errors.dart` | `package:omemo_dart/src/models/errors.dart` |
| `package:omemo_dart/src/keys.dart` | `package:omemo_dart/src/models/keys.dart` |
| `package:omemo_dart/src/double_ratchet/double_ratchet.dart` | `package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart` |
| `package:omemo_dart/src/trust/btbv.dart` | `package:omemo_dart/src/trust/implementations/btbv.dart` |
| `package:omemo_dart/src/x3dh/x3dh.dart` | `package:omemo_dart/src/crypto/x3dh/x3dh.dart` |

### 3. API Changes

#### OmemoStanza Split

The `OmemoStanza` class has been split into two distinct classes:

```dart
// OLD (v0.6.0)
import 'package:omemo_dart/src/omemo/stanza.dart';
final stanza = OmemoStanza(...);

// NEW (v0.7.0)
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';

// For outgoing messages
final outgoing = OmemoOutgoingStanza(
  recipientJids,
  payload,
);

// For incoming messages
final incoming = OmemoIncomingStanza(
  bareSenderJid,
  senderDeviceId,
  keys,
  payload,
  isCatchup,
);
```

#### Trust Manager Location

Trust manager implementations have moved to a subdirectory:

```dart
// OLD (v0.6.0)
import 'package:omemo_dart/src/trust/btbv.dart';
import 'package:omemo_dart/src/trust/always.dart';
import 'package:omemo_dart/src/trust/never.dart';

// NEW (v0.7.0)
import 'package:omemo_dart/src/trust/implementations/btbv.dart';
import 'package:omemo_dart/src/trust/implementations/always.dart';
import 'package:omemo_dart/src/trust/implementations/never.dart';
```

### 4. New Architectural Components

v0.7.0 introduces several new architectural layers that improve code organization:

#### Service Layer
- `DecryptionService` - Handles decryption operations
- `EncryptionService` - Handles encryption operations
- `KeyExchangeService` - Manages key exchanges

These are used internally by `OmemoManager` and don't require direct interaction.

#### Manager Layer
- `RatchetManager` - Manages ratchet sessions
- `DeviceListManager` - Manages device lists

#### Validator Layer
- `StanzaValidator` - Validates incoming and outgoing stanzas

#### Builder Pattern
- `OmemoIncomingStanzaBuilder` - Builds incoming stanzas
- `OmemoOutgoingStanzaBuilder` - Builds outgoing stanzas

## Step-by-Step Migration

### Step 1: Update pubspec.yaml

```yaml
dependencies:
  omemo_dart:
    version: ^0.7.0
```

### Step 2: Update All Import Statements

Use these commands to find and update imports:

```bash
# Find all OMEMO imports in your codebase
grep -r "import 'package:omemo_dart/src/" --include="*.dart" .

# Update imports using sed (backup your files first!)
# Example for macOS:
find . -name "*.dart" -type f -exec sed -i '' \
  -e "s|'package:omemo_dart/src/omemo/omemo.dart'|'package:omemo_dart/src/core/manager.dart'|g" \
  -e "s|'package:omemo_dart/src/omemo/stanza.dart'|'package:omemo_dart/src/protocol/stanza/stanza.dart'|g" \
  -e "s|'package:omemo_dart/src/omemo/bundle.dart'|'package:omemo_dart/src/protocol/stanza/bundle.dart'|g" \
  -e "s|'package:omemo_dart/src/omemo/encrypted_key.dart'|'package:omemo_dart/src/protocol/stanza/encrypted_key.dart'|g" \
  -e "s|'package:omemo_dart/src/omemo/device.dart'|'package:omemo_dart/src/models/omemo/device.dart'|g" \
  -e "s|'package:omemo_dart/src/errors.dart'|'package:omemo_dart/src/models/errors.dart'|g" \
  -e "s|'package:omemo_dart/src/keys.dart'|'package:omemo_dart/src/models/keys.dart'|g" \
  -e "s|'package:omemo_dart/src/double_ratchet/double_ratchet.dart'|'package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart'|g" \
  -e "s|'package:omemo_dart/src/trust/btbv.dart'|'package:omemo_dart/src/trust/implementations/btbv.dart'|g" \
  -e "s|'package:omemo_dart/src/x3dh/x3dh.dart'|'package:omemo_dart/src/crypto/x3dh/x3dh.dart'|g" \
  {} +
```

### Step 3: Update OmemoStanza Usage

Replace `OmemoStanza` with the appropriate type:

```dart
// OLD (v0.6.0)
final stanza = OmemoStanza(
  recipientJids: ['bob@example.com'],
  payload: 'Hello!',
);
await manager.onOutgoingStanza(stanza);

// NEW (v0.7.0)
final stanza = OmemoOutgoingStanza(
  ['bob@example.com'],  // recipientJids
  'Hello!',             // payload
);
await manager.onOutgoingStanza(stanza);
```

```dart
// OLD (v0.6.0) - Incoming
final stanza = OmemoStanza(
  senderJid: 'alice@example.com',
  senderDeviceId: 12345,
  keys: encryptedKeys,
  payload: encryptedPayload,
);
await manager.onIncomingStanza(stanza);

// NEW (v0.7.0) - Incoming
final stanza = OmemoIncomingStanza(
  'alice@example.com',  // bareSenderJid
  12345,                // senderDeviceId
  encryptedKeys,        // keys
  encryptedPayload,     // payload
  false,                // isCatchup
);
await manager.onIncomingStanza(stanza);
```

### Step 4: Update Trust Manager Imports

```dart
// OLD
import 'package:omemo_dart/src/trust/btbv.dart';

// NEW
import 'package:omemo_dart/src/trust/implementations/btbv.dart';
```

### Step 5: Test and Verify

Run these commands to verify your migration:

```bash
# Check for compilation errors
dart analyze

# Run your test suite
dart test

# Format your code
dart format .

# Apply automatic fixes
dart fix --apply
```

## New Features in v0.7.0

After migration, you can take advantage of these new features:

### 1. Input Validation Layer

Automatic validation of stanzas with detailed error reporting:

```dart
// Validation happens automatically
final result = await manager.onOutgoingStanza(stanza);
if (result is ValidationError) {
  print('Validation failed: ${result.message}');
}
```

### 2. Enhanced Empty Message Handling

XEP-0384 compliant heartbeat messages:

```dart
final result = await manager.onOutgoingStanza(
  OmemoOutgoingStanza(['bob@example.com'], null), // null payload = heartbeat
);

if (result.isEmptyMessage) {
  print('Sent heartbeat message');
}
```

### 3. Type-Safe XML Building

New convenience methods for XML generation:

```dart
final result = await manager.onOutgoingStanza(stanza);

// Build complete XMPP message stanza
final xmlStanza = result.buildMessageStanza(
  fromJid: 'alice@example.com',
  toJid: 'bob@example.com',
  messageId: 'msg-123',
);

// Or just the encrypted element
final encryptedXml = result.buildXmlElement(myDeviceId);
```

### 4. Security Enhancements

Protection against timing attacks:

```dart
import 'package:omemo_dart/src/utils/list_utils.dart';

// Constant-time comparison for cryptographic operations
final isEqual = constantTimeListsEqual(hmac1, hmac2);
```

### 5. Better Error Types

New `ValidationError` type for input validation failures:

```dart
if (decrypted.error is ValidationError) {
  final validationError = decrypted.error as ValidationError;
  print('Invalid stanza: ${validationError.message}');
}
```

## Common Migration Issues and Solutions

### Issue 1: Import Not Found

**Error**: `Error: Can't find 'package:omemo_dart/src/omemo/omemo.dart'`

**Solution**: Update to the new import path:
```dart
import 'package:omemo_dart/src/core/manager.dart';
```

### Issue 2: OmemoStanza Constructor Issues

**Error**: `The constructor 'OmemoStanza' isn't defined`

**Solution**: Use `OmemoOutgoingStanza` or `OmemoIncomingStanza`:
```dart
// For sending
final stanza = OmemoOutgoingStanza(recipients, payload);

// For receiving
final stanza = OmemoIncomingStanza(sender, deviceId, keys, payload, isCatchup);
```

### Issue 3: Trust Manager Import Fails

**Error**: `Error: Can't find 'package:omemo_dart/src/trust/btbv.dart'`

**Solution**: Update to include `/implementations/`:
```dart
import 'package:omemo_dart/src/trust/implementations/btbv.dart';
```

### Issue 4: Double Ratchet Import Error

**Error**: `Target of URI doesn't exist: 'package:omemo_dart/src/double_ratchet/double_ratchet.dart'`

**Solution**: Update the import path:
```dart
import 'package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart';
```

## Code Examples

### Before (v0.6.0)

```dart
import 'package:omemo_dart/omemo_dart.dart';
import 'package:omemo_dart/src/omemo/omemo.dart';
import 'package:omemo_dart/src/omemo/stanza.dart';
import 'package:omemo_dart/src/trust/btbv.dart';

Future<void> sendMessage() async {
  final manager = OmemoManager(
    device,
    BlindTrustBeforeVerificationTrustManager(),
    // ... callbacks
  );
  
  final stanza = OmemoStanza(
    recipientJids: ['bob@example.com'],
    payload: 'Hello!',
  );
  
  final result = await manager.onOutgoingStanza(stanza);
}
```

### After (v0.7.0)

```dart
import 'package:omemo_dart/omemo_dart.dart';
import 'package:omemo_dart/src/core/manager.dart';
import 'package:omemo_dart/src/protocol/stanza/stanza.dart';
import 'package:omemo_dart/src/trust/implementations/btbv.dart';

Future<void> sendMessage() async {
  final manager = OmemoManager(
    device,
    BlindTrustBeforeVerificationTrustManager(),
    // ... callbacks (unchanged)
  );
  
  final stanza = OmemoOutgoingStanza(
    ['bob@example.com'],  // recipientJids
    'Hello!',             // payload
  );
  
  final result = await manager.onOutgoingStanza(stanza);
  
  // NEW: Can use convenience methods
  if (result.canSend) {
    final xml = result.buildMessageStanza(
      fromJid: 'alice@example.com',
      toJid: 'bob@example.com',
    );
  }
}
```

## Verification Checklist

After completing the migration, verify:

- [ ] All imports have been updated to new paths
- [ ] `OmemoStanza` replaced with `OmemoIncomingStanza`/`OmemoOutgoingStanza`
- [ ] Trust manager imports include `/implementations/`
- [ ] Code compiles without errors (`dart analyze`)
- [ ] All tests pass (`dart test`)
- [ ] Message encryption/decryption works correctly
- [ ] Heartbeat messages function properly
- [ ] Device management operations work

## Rollback Procedure

If you need to rollback to v0.6.0:

1. Revert your code changes:
   ```bash
   git revert HEAD  # or checkout previous commit
   ```

2. Update pubspec.yaml:
   ```yaml
   dependencies:
     omemo_dart:
       version: ^0.6.0
   ```

3. Restore dependencies:
   ```bash
   dart pub get
   ```

## Benefits of Upgrading

The v0.7.0 architecture provides:

- **Better maintainability** - Clear separation of concerns
- **Enhanced security** - Timing attack protection and validation
- **Improved compliance** - Better XEP-0384 adherence
- **Cleaner code** - Logical organization of components
- **Future-proof** - Easier to extend and modify

## Support

If you encounter issues not covered in this guide:

1. Check the example code in `example/omemo_dart_example.dart`
2. Review test files for usage patterns
3. Consult the comprehensive documentation in `.claude/docs/`
4. Open an issue on the repository with migration details

---

## Historical: v0.5.0 to v0.6.0 Migration

### Overview
Version 0.6.0 primarily updated dependencies to work with newer versions of Dart. The changes were minimal:

### Changes
1. **Dependency Updates** - Updated all dependencies to latest versions
2. **Dart SDK Compatibility** - Fixed compatibility with Dart 3.0+

### Migration Steps
1. Update pubspec.yaml to v0.6.0
2. Run `dart pub get`
3. Verify your code still compiles

This was a minor release with no breaking API changes.
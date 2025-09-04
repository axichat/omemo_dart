# OMEMO Dart XEP-0384 Compliance Migration Guide

This guide helps migrate from previous versions of omemo_dart to the XEP-0384 compliant version.

## Breaking Changes

### 1. Type Renames

Several types have been renamed for better alignment with XEP-0384:

| Old Type | New Type |
|----------|----------|
| `OmemoOutgoingEncryptionResult` | `EncryptionResult` |

**Migration:**
```dart
// Before
import 'package:omemo_dart/src/models/omemo/omemo_outgoing_encryption_result.dart';
OmemoOutgoingEncryptionResult result = await encrypt(...);

// After
import 'package:omemo_dart/src/models/omemo/encryption_result.dart';
EncryptionResult result = await encrypt(...);
```

### 2. Immutable Pattern Changes

The `OmemoDevice` class now follows immutable patterns. Methods that previously modified the device in-place now return a new instance:

**Migration:**
```dart
// Before
await device.replaceSignedPrekey();
await device.replaceOnetimePrekey();

// After
device = await device.replaceSignedPrekey();
device = await device.replaceOnetimePrekey();
```

### 3. File Structure Changes

The double ratchet implementation has been moved:

| Old Location | New Location |
|--------------|-------------|
| `lib/src/crypto/double_ratchet/double_ratchet.dart` | `lib/src/ratchet/double_ratchet/double_ratchet.dart` |

**Migration:**
```dart
// Before
import 'package:omemo_dart/src/crypto/double_ratchet/double_ratchet.dart';

// After
import 'package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart';
```

### 4. New API Methods

Several new methods have been added for XEP-0384 compliance:

- `removeRatchet(RatchetMapKey key)` - Remove a specific ratchet session
- Enhanced SCE (Simple Communications Encryption) support
- Empty OMEMO message handling

## Protocol Changes

### 1. KDF_CK Implementation

The chain key derivation function now uses HMAC-SHA-256 instead of HKDF-SHA-256 for XEP-0384 compliance:

```dart
// The implementation automatically uses the correct algorithm
// No code changes needed in your application
```

### 2. PreKey Management

PreKey management now automatically replenishes when count falls below 25:

```dart
// The system automatically maintains 100 PreKeys
// when count falls below 25 during replaceOnetimePrekey()
device = await device.replaceOnetimePrekey();
```

### 3. SCE Profile Support

New SCE (Simple Communications Encryption) envelope support has been added:

```dart
import 'package:omemo_dart/src/protocol/sce/envelope.dart';

// Create SCE envelope with required padding
final envelope = SceEnvelope(
  from: 'sender@example.com',
  to: ['recipient@example.com'],
  rpad: secureRandomBytes(32), // Required for traffic analysis protection
  time: DateTime.now(), // Optional timestamp
);
```

## Step-by-Step Migration

### Step 1: Update Imports

Update all imports to use the new type names and file locations:

```bash
# Find and replace in your codebase
grep -r "OmemoOutgoingEncryptionResult" . --include="*.dart"
grep -r "crypto/double_ratchet/double_ratchet" . --include="*.dart"
```

### Step 2: Update Device Modifications

Find all device modification calls and update them to use the immutable pattern:

```bash
# Find potential issues
grep -r "\.replaceSignedPrekey()" . --include="*.dart"
grep -r "\.replaceOnetimePrekey()" . --include="*.dart"
```

### Step 3: Test Your Changes

```bash
dart test
dart analyze
dart format .
```

## Common Migration Issues

### Issue 1: Test Failures Due to Type Names

**Error:** `The name 'OmemoOutgoingEncryptionResult' isn't defined`

**Solution:**
```dart
// Add the correct import
import 'package:omemo_dart/src/models/omemo/encryption_result.dart';

// Update the type reference
EncryptionResult result = ...;
```

### Issue 2: Device Not Updated After Key Replacement

**Error:** Device still has old keys after calling `replaceSignedPrekey()`

**Solution:**
```dart
// Assign the returned device instance
device = await device.replaceSignedPrekey();
```

### Issue 3: Import Errors for Double Ratchet

**Error:** `Target of URI doesn't exist: 'package:omemo_dart/src/crypto/double_ratchet/double_ratchet.dart'`

**Solution:**
```dart
// Update the import path
import 'package:omemo_dart/src/ratchet/double_ratchet/double_ratchet.dart';
```

## Testing Your Migration

After completing the migration, verify everything works:

1. **Run tests:** `dart test`
2. **Check analysis:** `dart analyze`
3. **Format code:** `dart format .`
4. **Apply fixes:** `dart fix --apply`

## Rollback Procedures

If you need to rollback the migration:

1. Revert your code changes
2. Switch to the previous version of omemo_dart
3. Run `dart pub get` to restore dependencies

## New Features Available

After migration, you can take advantage of new XEP-0384 features:

- **Enhanced security** with compliant KDF implementations
- **Better interoperability** with other OMEMO clients
- **SCE profile support** for advanced use cases
- **Automatic PreKey management** for better key hygiene
- **Empty OMEMO message support** for heartbeats and acknowledgments

## Support

If you encounter issues during migration:

1. Check this guide for common solutions
2. Run the test suite to identify specific problems
3. Review the XEP-0384 specification for protocol details
4. Check the project's issue tracker for known problems
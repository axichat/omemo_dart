# OMEMO Integration Checklist

A comprehensive step-by-step checklist for integrating omemo_dart into your XMPP application.

## Pre-Integration Requirements

### 1. Environment Setup
- [ ] **Dart/Flutter SDK**: Ensure compatible version (see pubspec.yaml)
- [ ] **XMPP Library Selection**: Choose from supported libraries
  - [ ] `moxxmpp` - Modern XMPP library with built-in PubSub support
  - [ ] `xmpp_stone` - Lightweight XMPP implementation
  - [ ] Custom XMPP implementation with PubSub capability
- [ ] **Storage Solution**: Select persistence layer
  - [ ] SQLite (flutter: `sqflite`, dart: `sqlite3`)
  - [ ] Hive (NoSQL document storage)
  - [ ] Custom storage implementation
  - [ ] In-memory (testing only)

### 2. Dependency Setup
- [ ] Add `omemo_dart` to `pubspec.yaml`
- [ ] Add chosen XMPP library dependency
- [ ] Add chosen storage library dependency
- [ ] Run `dart pub get` or `flutter pub get`

### 3. Project Structure
- [ ] Create `lib/src/omemo/` directory for OMEMO integration code
- [ ] Create `lib/src/omemo/callbacks/` for callback implementations
- [ ] Create `lib/src/omemo/storage/` for persistence implementations
- [ ] Create `lib/src/omemo/helpers/` for utility functions

## Core Implementation Checklist

### 4. Device Identity Setup
- [ ] **Generate Device Identity**
  ```dart
  final device = await OmemoDevice.generateNewDevice(
    userJid, 
    opkAmount: 100,
  );
  ```
- [ ] **Implement Device Persistence**
  - [ ] Save device to storage on creation
  - [ ] Load device from storage on app restart
  - [ ] Handle device updates (SPK rotation, OPK consumption)

### 5. Required Callback Implementation
- [ ] **`sendEmptyOmemoMessageImpl`** - Send heartbeat messages
  - [ ] Convert `EncryptionResult` to XMPP stanza
  - [ ] Send via XMPP client
  - [ ] Handle sending errors gracefully
  
- [ ] **`fetchDeviceListImpl`** - Query device lists
  - [ ] Query PubSub node `urn:xmpp:omemo:2:devices`
  - [ ] Parse device list XML
  - [ ] Return list of device IDs
  - [ ] Handle query failures (return null)
  
- [ ] **`fetchDeviceBundleImpl`** - Fetch device bundles
  - [ ] Query PubSub node `urn:xmpp:omemo:2:bundles:{deviceId}`
  - [ ] Parse bundle XML to `OmemoBundle`
  - [ ] Handle missing bundles (return null)
  - [ ] Implement caching for frequently accessed bundles
  
- [ ] **`subscribeToDeviceListNodeImpl`** - Subscribe to device updates
  - [ ] Subscribe to PubSub node `urn:xmpp:omemo:2:devices`
  - [ ] Handle subscription errors gracefully
  - [ ] Process device list update notifications
  
- [ ] **`publishDeviceBundleImpl`** - Publish own bundle
  - [ ] Convert `OmemoDevice` to bundle XML
  - [ ] Publish to `urn:xmpp:omemo:2:bundles:{deviceId}`
  - [ ] Handle publishing errors
  - [ ] Verify bundle was published successfully

### 6. Optional Persistence Callbacks
- [ ] **`commitRatchets`** - Save ratchet sessions
  - [ ] Serialize ratchet data
  - [ ] Store by JID and device ID
  - [ ] Handle storage failures gracefully
  
- [ ] **`commitDeviceList`** - Save known device lists
  - [ ] Store device list per JID
  - [ ] Update on device list changes
  
- [ ] **`commitDevice`** - Save device updates
  - [ ] Update stored device after key rotation
  - [ ] Maintain device history if needed
  
- [ ] **`removeRatchets`** - Clean up old sessions
  - [ ] Remove ratchets by key
  - [ ] Clean up associated storage
  
- [ ] **`loadRatchets`** - Restore sessions
  - [ ] Load all ratchets for a JID
  - [ ] Return as `OmemoDataPackage`

### 7. Trust Manager Setup
- [ ] **Choose Trust Strategy**
  - [ ] Use default `BlindTrustBeforeVerificationTrustManager`
  - [ ] Implement custom trust manager
  - [ ] Configure trust storage persistence
- [ ] **Implement Trust UI** (if using custom trust manager)
  - [ ] Device fingerprint display
  - [ ] Trust/untrust device actions
  - [ ] New device notifications

### 8. OmemoManager Initialization
- [ ] **Create Manager Instance**
  ```dart
  final manager = OmemoManager(
    device,
    trustManager,
    sendEmptyOmemoMessageImpl,
    fetchDeviceListImpl,
    fetchDeviceBundleImpl,
    subscribeToDeviceListNodeImpl,
    publishDeviceBundleImpl,
    // Optional persistence callbacks
  );
  ```
- [ ] **Initialize on App Start**
  - [ ] Load device from storage
  - [ ] Initialize trust manager
  - [ ] Set up XMPP connection callbacks

## Message Integration Checklist

### 9. Outgoing Message Encryption
- [ ] **SCE Envelope Construction**
  - [ ] Implement `SCEHelper.createEnvelope()`
  - [ ] Add proper padding generation
  - [ ] Include required metadata (timestamp, from/to JIDs)
  
- [ ] **Encryption Flow**
  - [ ] Create `OmemoOutgoingStanza` with recipients and payload
  - [ ] Call `manager.onOutgoingStanza()`
  - [ ] Handle `EncryptionResult`
  - [ ] Build XMPP stanza using `result.buildMessageStanza()`
  - [ ] Send via XMPP client
  
- [ ] **Error Handling**
  - [ ] Check `result.canSend` before sending
  - [ ] Handle device encryption errors
  - [ ] Implement retry logic for failed encryptions
  - [ ] Send heartbeats for missing sessions

### 10. Incoming Message Decryption
- [ ] **Message Detection**
  - [ ] Identify OMEMO encrypted messages
  - [ ] Extract encrypted keys for own device
  - [ ] Extract payload and sender information
  
- [ ] **Decryption Flow**
  - [ ] Create `OmemoIncomingStanza`
  - [ ] Call `manager.onIncomingStanza()`
  - [ ] Handle `DecryptionResult`
  - [ ] Extract content from SCE envelope
  - [ ] Display decrypted message
  
- [ ] **Error Handling**
  - [ ] Handle decryption errors gracefully
  - [ ] Log failed decryptions for debugging
  - [ ] Request new key exchange if needed

### 11. Session Management
- [ ] **Session Establishment**
  - [ ] Send heartbeats to establish sessions
  - [ ] Handle first-time key exchanges
  - [ ] Monitor session health
  
- [ ] **Device List Management**
  - [ ] Process device list updates
  - [ ] Handle new device notifications
  - [ ] Clean up obsolete device sessions
  
- [ ] **Key Rotation**
  - [ ] Monitor OPK consumption
  - [ ] Replace consumed OPKs after key exchanges
  - [ ] Rotate signed prekey periodically

## Testing Implementation Checklist

### 12. Unit Testing
- [ ] **Callback Function Tests**
  - [ ] Test each callback with valid inputs
  - [ ] Test error handling in callbacks
  - [ ] Mock external dependencies (XMPP, storage)
  
- [ ] **Integration Flow Tests**
  - [ ] Test complete encryption/decryption flow
  - [ ] Test session establishment
  - [ ] Test key rotation scenarios
  
- [ ] **Error Handling Tests**
  - [ ] Test network failures
  - [ ] Test storage failures
  - [ ] Test malformed input handling

### 13. Integration Testing
- [ ] **Multi-Device Testing**
  - [ ] Test between multiple devices
  - [ ] Test device addition/removal
  - [ ] Test trust state changes
  
- [ ] **Persistence Testing**
  - [ ] Test app restart scenarios
  - [ ] Test data migration
  - [ ] Test storage corruption recovery
  
- [ ] **Performance Testing**
  - [ ] Test with large message volumes
  - [ ] Test bundle fetching performance
  - [ ] Test storage performance

### 14. End-to-End Testing
- [ ] **Real XMPP Server Testing**
  - [ ] Test with actual XMPP server
  - [ ] Test PubSub functionality
  - [ ] Test with different XMPP libraries
  
- [ ] **Cross-Platform Testing** (Flutter)
  - [ ] Test on iOS
  - [ ] Test on Android
  - [ ] Test on desktop platforms

## Deployment Checklist

### 15. Production Readiness
- [ ] **Security Review**
  - [ ] Verify no secrets in code
  - [ ] Review trust manager implementation
  - [ ] Validate input sanitization
  - [ ] Check for timing attack vulnerabilities
  
- [ ] **Performance Optimization**
  - [ ] Implement bundle caching
  - [ ] Optimize ratchet storage access
  - [ ] Add connection pooling if needed
  
- [ ] **Error Monitoring**
  - [ ] Add logging for OMEMO operations
  - [ ] Monitor encryption/decryption success rates
  - [ ] Track bundle fetch failures
  - [ ] Monitor session establishment rates

### 16. User Experience
- [ ] **UI Integration**
  - [ ] Show encryption status in messages
  - [ ] Display device fingerprints
  - [ ] Handle new device notifications
  - [ ] Provide trust management interface
  
- [ ] **Onboarding**
  - [ ] Guide users through initial setup
  - [ ] Explain OMEMO security model
  - [ ] Provide troubleshooting help

### 17. Documentation
- [ ] **User Documentation**
  - [ ] Document OMEMO features for end users
  - [ ] Create troubleshooting guide
  - [ ] Document trust management process
  
- [ ] **Developer Documentation**
  - [ ] Document integration implementation
  - [ ] Create debugging guide
  - [ ] Document custom trust manager creation

## Validation and Maintenance

### 18. Post-Deployment Monitoring
- [ ] **Monitor Key Metrics**
  - [ ] Message encryption success rate
  - [ ] Bundle fetch success rate
  - [ ] Session establishment success rate
  - [ ] User trust actions
  
- [ ] **Regular Maintenance**
  - [ ] Monitor OPK consumption rate
  - [ ] Schedule SPK rotation
  - [ ] Clean up old sessions
  - [ ] Update dependencies

### 19. Compliance Verification
- [ ] **XEP-0384 Compliance**
  - [ ] Verify message format compliance
  - [ ] Test with other OMEMO implementations
  - [ ] Validate security properties
  
- [ ] **XEP-0420 Compliance**
  - [ ] Verify SCE envelope format
  - [ ] Test timestamp validation
  - [ ] Validate padding requirements

## Common Gotchas Checklist

### 20. Avoid These Mistakes
- [ ] **❌ Don't import from `/src/` paths**
  - Use only `import 'package:omemo_dart/omemo_dart.dart';`
  
- [ ] **❌ Don't expect library to handle XMPP**
  - Library only provides encryption - implement XMPP transport
  
- [ ] **❌ Don't forget SCE envelope construction**
  - Library doesn't build message content - implement XEP-0420 envelopes
  
- [ ] **❌ Don't ignore callback errors**
  - All callbacks must handle errors gracefully
  
- [ ] **❌ Don't skip persistence**
  - Without persistence, sessions are lost on restart
  
- [ ] **❌ Don't trust undefined functions**
  - All example code must be implemented by consumer

## Success Criteria

Your integration is complete when:
- [ ] All messages encrypt/decrypt successfully
- [ ] Sessions persist across app restarts
- [ ] New devices are handled correctly
- [ ] Trust management works as expected
- [ ] Error handling is robust and user-friendly
- [ ] Performance meets requirements
- [ ] Security review passes
- [ ] End-to-end testing succeeds

---

**Next Steps After Completion:**
1. Review implementation with security expert
2. Conduct performance testing under load
3. Test interoperability with other OMEMO clients
4. Deploy to staging environment
5. Monitor metrics and optimize as needed

For detailed implementation examples, see:
- [Implementation Templates](implementation-templates.md)
- [Testing Resources](testing-resources.md)
- [Troubleshooting Guide](troubleshooting-guide.md)
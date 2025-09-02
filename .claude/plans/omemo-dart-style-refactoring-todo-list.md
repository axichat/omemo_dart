# OMEMO Dart Refactoring Todo List for Claude Sonnet

## Phase 1: Helper Functions & Extensions ✅ COMPLETED
- [x] Move list extensions from helpers.dart to lib/src/extensions/list_extensions.dart
- [x] Move map extensions from helpers.dart to lib/src/extensions/map_extensions.dart  
- [x] Move string extensions from helpers.dart to lib/src/extensions/string_extensions.dart
- [x] Move list utility functions to lib/src/utils/list_utils.dart
- [x] Move random generation functions to lib/src/utils/random_utils.dart
- [x] Update helpers.dart to re-export all utilities
- [x] Refactor crypto.dart to use named parameters
- [x] Update all crypto function callers

## Phase 2: Trust Management Refactoring
- [ ] Create abstract BaseTrustManager class in lib/src/trust/base_trust_manager.dart
- [ ] Extract common trust logic from existing trust managers
- [ ] Create TrustDecision value object in lib/src/trust/models/trust_decision.dart
- [ ] Refactor AlwaysTrustManager to extend BaseTrustManager
- [ ] Refactor NeverTrustManager to extend BaseTrustManager
- [ ] Refactor BlindTrustBeforeVerificationTrustManager (btbv.dart):
  - [ ] Add guard clauses to reduce nesting
  - [ ] Extract trust verification logic to separate methods
  - [ ] Break down methods >15 lines
- [ ] Create TrustManagerFactory in lib/src/trust/trust_manager_factory.dart
- [ ] Run dart format and dart analyze after trust refactoring

## Phase 3a: Extract Managers from OmemoManager
- [ ] Create lib/src/managers/ directory
- [ ] Create RatchetManager class in lib/src/managers/ratchet_manager.dart:
  - [ ] Move _ratchetMap field
  - [ ] Move _ratchetQueue field  
  - [ ] Move ratchet-related methods from OmemoManager
  - [ ] Add getRatchet, addRatchet, removeRatchet methods
  - [ ] Add commitRatchets integration
- [ ] Create DeviceListManager in lib/src/managers/device_list_manager.dart:
  - [ ] Move _deviceList field
  - [ ] Move _deviceListRequested field
  - [ ] Move device list methods from OmemoManager
  - [ ] Add device list update handling
- [ ] Create KeyExchangeService in lib/src/services/key_exchange_service.dart:
  - [ ] Move X3DH-related methods
  - [ ] Move bundle handling
  - [ ] Move KEX message creation
- [ ] Update OmemoManager to use new managers via dependency injection
- [ ] Run dart format and dart analyze after manager extraction

## Phase 3b: Break Down Large OmemoManager Methods
- [ ] Refactor _onIncomingStanzaImpl (288 lines) into smaller methods:
  - [ ] Create _validateIncomingKey method (check key exists and is valid)
  - [ ] Create _determineProcessingMode method (KEX vs normal)
  - [ ] Create _processKexMessage method
  - [ ] Create _buildNewRatchetFromKex method
  - [ ] Create _processAuthenticatedMessage method
  - [ ] Create _verifyMessageHmac method
  - [ ] Create _decryptMessagePayload method
  - [ ] Create _updateRatchetAfterDecryption method
  - [ ] Create _handleEmptyOmemoMessage method
  - [ ] Create _replaceOnetimePrekey method
  - [ ] Create _sendHeartbeatIfRequired method
  - [ ] Create _commitRatchetChanges method
  - [ ] Create _notifyTrustManager method
- [ ] Refactor _onOutgoingStanzaImpl (216 lines) into smaller methods:
  - [ ] Create _prepareEncryptionKeys method
  - [ ] Create _generatePayloadKey method
  - [ ] Create _encryptPayloadData method  
  - [ ] Create _fetchMissingBundles method
  - [ ] Create _createNewRatchetsForDevices method
  - [ ] Create _buildKexForNewRatchet method
  - [ ] Create _encryptKeyForDevice method
  - [ ] Create _packageEncryptedKey method
  - [ ] Create _checkTrustForEncryption method
  - [ ] Create _updateSubscriptions method
  - [ ] Create _buildEncryptionResult method
- [ ] Refactor _fetchNewOmemoBundles into smaller methods
- [ ] Refactor _maybeSendEmptyMessage into smaller methods
- [ ] Run dart format and dart analyze after method refactoring

## Phase 3c: Create Service Classes
- [ ] Create lib/src/services/ directory
- [ ] Create EncryptionService in lib/src/services/encryption_service.dart:
  - [ ] Move encryption-related logic from OmemoManager
  - [ ] Add encryptPayload method
  - [ ] Add encryptKeys method
  - [ ] Add proper error handling
- [ ] Create DecryptionService in lib/src/services/decryption_service.dart:
  - [ ] Move decryption-related logic from OmemoManager
  - [ ] Add decryptPayload method
  - [ ] Add verifyHmac method
  - [ ] Add proper error handling
- [ ] Update OmemoManager to use service classes
- [ ] Run dart format and dart analyze after service creation

## Phase 4: Double Ratchet Refactoring
- [ ] Create lib/src/ratchet/ directory
- [ ] Create SkipKeyManager in lib/src/ratchet/skip_key_manager.dart:
  - [ ] Move mkSkipped field
  - [ ] Move skip key logic from OmemoDoubleRatchet
  - [ ] Add methods: addSkippedKey, getSkippedKey, removeSkippedKey
- [ ] Create RatchetState in lib/src/ratchet/ratchet_state.dart:
  - [ ] Create immutable state class with all ratchet parameters
  - [ ] Add copyWith method for state updates
- [ ] Refactor OmemoDoubleRatchet:
  - [ ] Use RatchetState instead of mutable fields
  - [ ] Extract _performDHRatchet method
  - [ ] Extract _deriveMessageKeys method  
  - [ ] Break down ratchetEncrypt into smaller methods
  - [ ] Break down ratchetDecrypt into smaller methods
  - [ ] Add factory methods for common initialization
- [ ] Simplify error handling to use nullable returns
- [ ] Run dart format and dart analyze after ratchet refactoring

## Phase 5: Protocol & Stanza Improvements
- [ ] Create lib/src/protocol/builders/ directory
- [ ] Create OmemoOutgoingStanzaBuilder:
  - [ ] Add fluent interface for building stanzas
  - [ ] Add validation in build() method
- [ ] Create OmemoIncomingStanzaBuilder:
  - [ ] Add fluent interface for building stanzas
  - [ ] Add validation in build() method
- [ ] Create StanzaValidator in lib/src/protocol/validators/:
  - [ ] Extract validation logic from stanza processing
  - [ ] Add validateIncoming method
  - [ ] Add validateOutgoing method
- [ ] Make stanza classes immutable with copyWith methods
- [ ] Run dart format and dart analyze after protocol improvements

## Phase 6: Module Reorganization
- [ ] Create new directory structure under lib/src/
- [ ] Move files to new locations:
  - [ ] Move OmemoManager to core/manager.dart
  - [ ] Move crypto functions to crypto/ subdirectories
  - [ ] Move trust implementations to trust/implementations/
  - [ ] Move protocol files to protocol/ subdirectories
  - [ ] Move models to models/ directory
- [ ] Update all import statements
- [ ] Create barrel exports for each module
- [ ] Run dart format and dart analyze after reorganization

## Phase 7: Test Structure Update
- [ ] Reorganize test/ to mirror lib/src/ structure
- [ ] Move test files to match source locations
- [ ] Create test/fixtures/ for test data
- [ ] Create test/helpers/ for test utilities
- [ ] Create builders for complex test objects
- [ ] Update all test imports
- [ ] Run all tests to ensure nothing broke

## Final Verification
- [ ] Run dart format .
- [ ] Run dart analyze - ensure no errors
- [ ] Run dart test - ensure all tests pass
- [ ] Review that no public APIs changed
- [ ] Verify no behavioral changes
- [ ] Create summary of improvements

## Guidelines for Each Task:
1. Keep methods under 15 lines of logic
2. Use named parameters for 3+ parameters
3. Add guard clauses for early returns
4. Keep nesting under 2 levels
5. Use T? instead of Result<Error, T> where possible
6. Run dart format after each file change
7. Ensure tests still pass after each change

## Progress Tracking
- Phase 1: ✅ 100% Complete
- Phase 2: ⬜ 0% (0/8 tasks)
- Phase 3a: ⬜ 0% (0/5 tasks)
- Phase 3b: ⬜ 0% (0/26 tasks)
- Phase 3c: ⬜ 0% (0/5 tasks)
- Phase 4: ⬜ 0% (0/7 tasks)
- Phase 5: ⬜ 0% (0/7 tasks)
- Phase 6: ⬜ 0% (0/8 tasks)
- Phase 7: ⬜ 0% (0/7 tasks)
- Final: ⬜ 0% (0/6 tasks)

**Total Progress: 8/87 tasks (9.2%)**
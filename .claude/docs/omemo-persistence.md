# OMEMO Persistence Implementation Guide

## Overview

OMEMO requires persistent storage for:
1. **Device Identity** - Your cryptographic identity
2. **Ratchet Sessions** - Active Double Ratchet states
3. **Device Lists** - Known devices per contact
4. **Trust Decisions** - Trust states and enablement
5. **Prekeys** - One-time prekeys and their usage

## Storage Requirements

### Critical Data (MUST persist)
- Device identity keys (ik, spk)
- Active ratchet sessions
- Trust decisions

### Important Data (SHOULD persist)
- Device lists
- One-time prekeys
- Old signed prekeys

### Optional Data (MAY persist)
- Message history
- Fingerprint verification timestamps
- Session metadata

## Implementation Strategies

### 1. SQLite Implementation

#### Schema Design

```sql
-- Device identity table
CREATE TABLE IF NOT EXISTS device (
  id INTEGER PRIMARY KEY,
  jid TEXT NOT NULL,
  device_id INTEGER NOT NULL,
  ik_public BLOB NOT NULL,
  ik_private BLOB NOT NULL,
  spk_public BLOB NOT NULL,
  spk_private BLOB NOT NULL,
  spk_id INTEGER NOT NULL,
  spk_signature BLOB NOT NULL,
  old_spk_public BLOB,
  old_spk_private BLOB,
  old_spk_id INTEGER,
  label TEXT,
  created_at INTEGER DEFAULT (strftime('%s', 'now')),
  updated_at INTEGER DEFAULT (strftime('%s', 'now'))
);

-- One-time prekeys table
CREATE TABLE IF NOT EXISTS one_time_prekeys (
  id INTEGER PRIMARY KEY,
  key_id INTEGER NOT NULL UNIQUE,
  public_key BLOB NOT NULL,
  private_key BLOB NOT NULL,
  created_at INTEGER DEFAULT (strftime('%s', 'now'))
);

-- Ratchet sessions table
CREATE TABLE IF NOT EXISTS ratchets (
  id INTEGER PRIMARY KEY,
  jid TEXT NOT NULL,
  device_id INTEGER NOT NULL,
  dhs_public BLOB,
  dhs_private BLOB,
  dhr_public BLOB,
  rk BLOB NOT NULL,
  cks BLOB,
  ckr BLOB,
  ns INTEGER DEFAULT 0,
  nr INTEGER DEFAULT 0,
  pn INTEGER DEFAULT 0,
  ik_remote BLOB NOT NULL,
  ad BLOB NOT NULL,
  acknowledged BOOLEAN DEFAULT FALSE,
  created_at INTEGER DEFAULT (strftime('%s', 'now')),
  updated_at INTEGER DEFAULT (strftime('%s', 'now')),
  UNIQUE(jid, device_id)
);

-- Skipped message keys table
CREATE TABLE IF NOT EXISTS skipped_keys (
  id INTEGER PRIMARY KEY,
  ratchet_id INTEGER NOT NULL,
  nr INTEGER NOT NULL,
  mk BLOB NOT NULL,
  created_at INTEGER DEFAULT (strftime('%s', 'now')),
  FOREIGN KEY (ratchet_id) REFERENCES ratchets(id) ON DELETE CASCADE,
  UNIQUE(ratchet_id, nr)
);

-- Device lists table
CREATE TABLE IF NOT EXISTS device_lists (
  id INTEGER PRIMARY KEY,
  jid TEXT NOT NULL UNIQUE,
  devices TEXT NOT NULL, -- JSON array of device IDs
  updated_at INTEGER DEFAULT (strftime('%s', 'now'))
);

-- Trust management table
CREATE TABLE IF NOT EXISTS trust (
  id INTEGER PRIMARY KEY,
  jid TEXT NOT NULL,
  device_id INTEGER NOT NULL,
  trust_state INTEGER DEFAULT 2, -- 1=not trusted, 2=blind trust, 3=verified
  enabled BOOLEAN DEFAULT TRUE,
  fingerprint TEXT,
  verified_at INTEGER,
  created_at INTEGER DEFAULT (strftime('%s', 'now')),
  updated_at INTEGER DEFAULT (strftime('%s', 'now')),
  UNIQUE(jid, device_id)
);

-- Indices for performance
CREATE INDEX idx_ratchets_jid ON ratchets(jid);
CREATE INDEX idx_trust_jid ON trust(jid);
CREATE INDEX idx_skipped_keys_ratchet ON skipped_keys(ratchet_id);
```

#### Implementation Class

```dart
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:omemo_dart/omemo_dart.dart';

class OmemoPersistenceManager {
  late Database _db;
  
  Future<void> initialize() async {
    _db = await openDatabase(
      'omemo.db',
      version: 1,
      onCreate: (db, version) async {
        // Create tables using schema above
        await _createTables(db);
      },
    );
  }
  
  // Device persistence
  Future<void> saveDevice(OmemoDevice device) async {
    await _db.transaction((txn) async {
      // Save device identity
      await txn.insert(
        'device',
        {
          'jid': device.jid,
          'device_id': device.id,
          'ik_public': await device.ik.pk.getBytes(),
          'ik_private': await device.ik.sk.getBytes(),
          'spk_public': await device.spk.pk.getBytes(),
          'spk_private': await device.spk.sk.getBytes(),
          'spk_id': device.spkId,
          'spk_signature': device.spkSignature,
          'old_spk_public': device.oldSpk != null 
            ? await device.oldSpk!.pk.getBytes() : null,
          'old_spk_private': device.oldSpk != null
            ? await device.oldSpk!.sk.getBytes() : null,
          'old_spk_id': device.oldSpkId,
          'label': device.label,
          'updated_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      
      // Save OPKs
      await txn.delete('one_time_prekeys');
      for (final entry in device.opks.entries) {
        await txn.insert(
          'one_time_prekeys',
          {
            'key_id': entry.key,
            'public_key': await entry.value.pk.getBytes(),
            'private_key': await entry.value.sk.getBytes(),
          },
        );
      }
    });
  }
  
  Future<OmemoDevice?> loadDevice(String jid) async {
    final results = await _db.query(
      'device',
      where: 'jid = ?',
      whereArgs: [jid],
      limit: 1,
    );
    
    if (results.isEmpty) return null;
    
    final row = results.first;
    
    // Load OPKs
    final opkResults = await _db.query('one_time_prekeys');
    final opks = <int, OmemoKeyPair>{};
    
    for (final opkRow in opkResults) {
      opks[opkRow['key_id'] as int] = await OmemoKeyPair.fromBytes(
        opkRow['public_key'] as Uint8List,
        opkRow['private_key'] as Uint8List,
      );
    }
    
    // Reconstruct device
    return OmemoDevice(
      row['jid'] as String,
      row['device_id'] as int,
      await OmemoKeyPair.fromBytes(
        row['ik_public'] as Uint8List,
        row['ik_private'] as Uint8List,
      ),
      await OmemoKeyPair.fromBytes(
        row['spk_public'] as Uint8List,
        row['spk_private'] as Uint8List,
      ),
      row['spk_id'] as int,
      row['spk_signature'] as Uint8List,
      row['old_spk_public'] != null
        ? await OmemoKeyPair.fromBytes(
            row['old_spk_public'] as Uint8List,
            row['old_spk_private'] as Uint8List,
          )
        : null,
      row['old_spk_id'] as int?,
      opks,
      row['label'] as String?,
    );
  }
  
  // Ratchet persistence
  Future<void> commitRatchets(List<OmemoRatchetData> ratchets) async {
    await _db.transaction((txn) async {
      for (final ratchet in ratchets) {
        await txn.insert(
          'ratchets',
          _ratchetToMap(ratchet),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        
        // Save skipped keys
        final ratchetId = await _getRatchetId(
          txn,
          ratchet.jid,
          ratchet.deviceId,
        );
        
        // Clear old skipped keys
        await txn.delete(
          'skipped_keys',
          where: 'ratchet_id = ?',
          whereArgs: [ratchetId],
        );
        
        // Insert new skipped keys
        for (final entry in ratchet.mkSkipped.entries) {
          await txn.insert(
            'skipped_keys',
            {
              'ratchet_id': ratchetId,
              'nr': entry.key,
              'mk': entry.value,
            },
          );
        }
      }
    });
  }
  
  Future<OmemoDataPackage?> loadRatchets(String jid) async {
    // Load device list
    final deviceListResult = await _db.query(
      'device_lists',
      where: 'jid = ?',
      whereArgs: [jid],
      limit: 1,
    );
    
    if (deviceListResult.isEmpty) return null;
    
    final devices = List<int>.from(
      jsonDecode(deviceListResult.first['devices'] as String),
    );
    
    // Load ratchets
    final ratchetResults = await _db.query(
      'ratchets',
      where: 'jid = ?',
      whereArgs: [jid],
    );
    
    final ratchets = <RatchetMapKey, OmemoDoubleRatchet>{};
    
    for (final row in ratchetResults) {
      final deviceId = row['device_id'] as int;
      final key = RatchetMapKey(jid, deviceId);
      
      // Load skipped keys for this ratchet
      final skippedResults = await _db.query(
        'skipped_keys',
        where: 'ratchet_id = ?',
        whereArgs: [row['id']],
      );
      
      final mkSkipped = <int, List<int>>{};
      for (final skipped in skippedResults) {
        mkSkipped[skipped['nr'] as int] = skipped['mk'] as List<int>;
      }
      
      ratchets[key] = _mapToRatchet(row, mkSkipped);
    }
    
    return OmemoDataPackage(devices, ratchets);
  }
  
  Future<void> removeRatchets(List<RatchetMapKey> keys) async {
    await _db.transaction((txn) async {
      for (final key in keys) {
        await txn.delete(
          'ratchets',
          where: 'jid = ? AND device_id = ?',
          whereArgs: [key.jid, key.deviceId],
        );
      }
    });
  }
  
  // Device list persistence
  Future<void> commitDeviceList(String jid, List<int> devices) async {
    await _db.insert(
      'device_lists',
      {
        'jid': jid,
        'devices': jsonEncode(devices),
        'updated_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
  
  Future<List<int>?> loadDeviceList(String jid) async {
    final results = await _db.query(
      'device_lists',
      where: 'jid = ?',
      whereArgs: [jid],
      limit: 1,
    );
    
    if (results.isEmpty) return null;
    
    return List<int>.from(
      jsonDecode(results.first['devices'] as String),
    );
  }
  
  // Trust persistence
  Future<void> setTrust(BTBVTrustData data) async {
    await _db.insert(
      'trust',
      {
        'jid': data.jid,
        'device_id': data.device,
        'trust_state': data.state.value,
        'enabled': data.enabled ? 1 : 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
  
  Future<List<BTBVTrustData>> loadTrustData(String jid) async {
    final results = await _db.query(
      'trust',
      where: 'jid = ?',
      whereArgs: [jid],
    );
    
    return results.map((row) => BTBVTrustData(
      row['jid'] as String,
      row['device_id'] as int,
      BTBVTrustState.fromInt(row['trust_state'] as int),
      (row['enabled'] as int) == 1,
      false, // Calculated separately
    )).toList();
  }
  
  Future<void> removeTrustForJid(String jid) async {
    await _db.delete(
      'trust',
      where: 'jid = ?',
      whereArgs: [jid],
    );
  }
}
```

### 2. Hive/ObjectBox Implementation

#### Using Hive for Flutter

```dart
import 'package:hive/hive.dart';
import 'package:hive_flutter/hive_flutter.dart';

// Type adapters
@HiveType(typeId: 0)
class HiveOmemoDevice extends HiveObject {
  @HiveField(0)
  String jid;
  
  @HiveField(1)
  int deviceId;
  
  @HiveField(2)
  List<int> ikPublic;
  
  @HiveField(3)
  List<int> ikPrivate;
  
  @HiveField(4)
  List<int> spkPublic;
  
  @HiveField(5)
  List<int> spkPrivate;
  
  @HiveField(6)
  int spkId;
  
  @HiveField(7)
  List<int> spkSignature;
  
  @HiveField(8)
  Map<int, HiveKeyPair> opks;
  
  // Convert to/from OmemoDevice
  Future<OmemoDevice> toOmemoDevice() async { }
  
  static Future<HiveOmemoDevice> fromOmemoDevice(OmemoDevice device) async { }
}

@HiveType(typeId: 1)
class HiveRatchet extends HiveObject {
  @HiveField(0)
  String jid;
  
  @HiveField(1)
  int deviceId;
  
  @HiveField(2)
  Map<String, dynamic> ratchetData;
  
  // Conversion methods
}

class HivePersistenceManager {
  late Box<HiveOmemoDevice> _deviceBox;
  late Box<HiveRatchet> _ratchetBox;
  late Box<List<int>> _deviceListBox;
  late Box<Map<String, dynamic>> _trustBox;
  
  Future<void> initialize() async {
    await Hive.initFlutter();
    
    // Register adapters
    Hive.registerAdapter(HiveOmemoDeviceAdapter());
    Hive.registerAdapter(HiveRatchetAdapter());
    
    // Open boxes
    _deviceBox = await Hive.openBox<HiveOmemoDevice>('device');
    _ratchetBox = await Hive.openBox<HiveRatchet>('ratchets');
    _deviceListBox = await Hive.openBox<List<int>>('deviceLists');
    _trustBox = await Hive.openBox<Map<String, dynamic>>('trust');
  }
  
  // Device operations
  Future<void> saveDevice(OmemoDevice device) async {
    final hiveDevice = await HiveOmemoDevice.fromOmemoDevice(device);
    await _deviceBox.put('current', hiveDevice);
  }
  
  Future<OmemoDevice?> loadDevice() async {
    final hiveDevice = _deviceBox.get('current');
    return hiveDevice?.toOmemoDevice();
  }
  
  // Ratchet operations
  Future<void> commitRatchets(List<OmemoRatchetData> ratchets) async {
    for (final ratchet in ratchets) {
      final key = '${ratchet.jid}:${ratchet.deviceId}';
      final hiveRatchet = HiveRatchet()
        ..jid = ratchet.jid
        ..deviceId = ratchet.deviceId
        ..ratchetData = ratchet.toJson();
      
      await _ratchetBox.put(key, hiveRatchet);
    }
  }
  
  Future<OmemoDataPackage?> loadRatchets(String jid) async {
    final devices = _deviceListBox.get(jid);
    if (devices == null) return null;
    
    final ratchets = <RatchetMapKey, OmemoDoubleRatchet>{};
    
    for (final deviceId in devices) {
      final key = '$jid:$deviceId';
      final hiveRatchet = _ratchetBox.get(key);
      
      if (hiveRatchet != null) {
        ratchets[RatchetMapKey(jid, deviceId)] = 
          OmemoDoubleRatchet.fromJson(hiveRatchet.ratchetData);
      }
    }
    
    return OmemoDataPackage(devices, ratchets);
  }
}
```

### 3. Encrypted Storage

#### Using flutter_secure_storage

```dart
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';

class SecurePersistenceManager {
  static const _storage = FlutterSecureStorage();
  
  // Encrypt sensitive keys
  Future<void> saveDevice(OmemoDevice device) async {
    final deviceData = await _serializeDevice(device);
    
    // Encrypt and store
    await _storage.write(
      key: 'omemo_device',
      value: jsonEncode(deviceData),
    );
  }
  
  Future<OmemoDevice?> loadDevice() async {
    final data = await _storage.read(key: 'omemo_device');
    if (data == null) return null;
    
    return _deserializeDevice(jsonDecode(data));
  }
  
  // Store ratchets encrypted
  Future<void> saveRatchet(String jid, int deviceId, OmemoDoubleRatchet ratchet) async {
    final key = 'ratchet_${jid}_$deviceId';
    final data = _serializeRatchet(ratchet);
    
    await _storage.write(
      key: key,
      value: jsonEncode(data),
    );
  }
  
  // Additional encryption layer for extra sensitive data
  Future<void> saveWithExtraEncryption(String key, Map<String, dynamic> data) async {
    // Use platform keychain/keystore
    final encrypted = await _platformEncrypt(jsonEncode(data));
    await _storage.write(key: key, value: encrypted);
  }
}
```

## Migration Strategies

### 1. Version Migration

```dart
class MigrationManager {
  static const currentVersion = 2;
  
  Future<void> migrate(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Migrate from v1 to v2
      await _migrateV1ToV2(db);
    }
  }
  
  Future<void> _migrateV1ToV2(Database db) async {
    // Add new columns
    await db.execute('ALTER TABLE ratchets ADD COLUMN acknowledged BOOLEAN DEFAULT FALSE');
    
    // Update data format
    final ratchets = await db.query('ratchets');
    for (final ratchet in ratchets) {
      // Transform old format to new
      await db.update(
        'ratchets',
        _transformRatchetV1ToV2(ratchet),
        where: 'id = ?',
        whereArgs: [ratchet['id']],
      );
    }
  }
}
```

### 2. Backup and Restore

```dart
class BackupManager {
  Future<String> exportBackup(String password) async {
    final backup = <String, dynamic>{};
    
    // Collect all data
    backup['device'] = await _exportDevice();
    backup['ratchets'] = await _exportRatchets();
    backup['trust'] = await _exportTrust();
    backup['timestamp'] = DateTime.now().toIso8601String();
    
    // Encrypt backup
    final encrypted = await _encryptBackup(jsonEncode(backup), password);
    
    return base64.encode(encrypted);
  }
  
  Future<void> importBackup(String backupData, String password) async {
    // Decrypt backup
    final decrypted = await _decryptBackup(base64.decode(backupData), password);
    final backup = jsonDecode(decrypted);
    
    // Validate backup
    if (!_validateBackup(backup)) {
      throw Exception('Invalid backup format');
    }
    
    // Import data
    await _importDevice(backup['device']);
    await _importRatchets(backup['ratchets']);
    await _importTrust(backup['trust']);
  }
}
```

## Performance Optimization

### 1. Lazy Loading

```dart
class LazyRatchetManager {
  final Map<RatchetMapKey, OmemoDoubleRatchet> _cache = {};
  final int _maxCacheSize = 50;
  
  Future<OmemoDoubleRatchet?> getRatchet(String jid, int deviceId) async {
    final key = RatchetMapKey(jid, deviceId);
    
    // Check cache first
    if (_cache.containsKey(key)) {
      return _cache[key];
    }
    
    // Load from storage
    final ratchet = await _loadRatchetFromStorage(key);
    
    if (ratchet != null) {
      // Add to cache
      _cache[key] = ratchet;
      
      // Evict old entries if needed
      if (_cache.length > _maxCacheSize) {
        _evictOldest();
      }
    }
    
    return ratchet;
  }
  
  void _evictOldest() {
    // Implement LRU eviction
  }
}
```

### 2. Batch Operations

```dart
class BatchPersistenceManager {
  final List<OmemoRatchetData> _pendingRatchets = [];
  Timer? _batchTimer;
  
  void queueRatchetUpdate(OmemoRatchetData ratchet) {
    _pendingRatchets.add(ratchet);
    
    // Start batch timer
    _batchTimer ??= Timer(Duration(seconds: 1), _flushBatch);
  }
  
  Future<void> _flushBatch() async {
    if (_pendingRatchets.isEmpty) return;
    
    // Batch commit
    await commitRatchets(_pendingRatchets.toList());
    
    _pendingRatchets.clear();
    _batchTimer = null;
  }
}
```

### 3. Indexing

```dart
class IndexedStorage {
  // Maintain indices for fast lookup
  final Map<String, List<int>> _deviceIndex = {};
  final Map<String, Set<String>> _trustIndex = {};
  
  Future<void> rebuildIndices() async {
    // Rebuild from storage
    final allDevices = await loadAllDeviceLists();
    for (final entry in allDevices.entries) {
      _deviceIndex[entry.key] = entry.value;
    }
    
    final allTrust = await loadAllTrustData();
    for (final trust in allTrust) {
      _trustIndex.putIfAbsent(trust.jid, () => {}).add(
        '${trust.device}:${trust.state}',
      );
    }
  }
  
  List<int>? getDevicesFromIndex(String jid) {
    return _deviceIndex[jid];
  }
}
```

## Data Cleanup

### 1. Stale Ratchet Removal

```dart
class CleanupManager {
  Future<void> cleanupStaleRatchets({
    Duration maxAge = const Duration(days: 90),
  }) async {
    final now = DateTime.now();
    final staleRatchets = await db.query(
      'ratchets',
      where: 'updated_at < ?',
      whereArgs: [
        now.subtract(maxAge).millisecondsSinceEpoch ~/ 1000,
      ],
    );
    
    for (final ratchet in staleRatchets) {
      await removeRatchet(
        RatchetMapKey(
          ratchet['jid'] as String,
          ratchet['device_id'] as int,
        ),
      );
    }
  }
  
  Future<void> cleanupOrphanedData() async {
    // Remove skipped keys without ratchets
    await db.execute('''
      DELETE FROM skipped_keys 
      WHERE ratchet_id NOT IN (SELECT id FROM ratchets)
    ''');
    
    // Remove trust data for unknown devices
    await db.execute('''
      DELETE FROM trust 
      WHERE NOT EXISTS (
        SELECT 1 FROM device_lists 
        WHERE device_lists.jid = trust.jid 
        AND device_lists.devices LIKE '%' || trust.device_id || '%'
      )
    ''');
  }
}
```

### 2. OPK Management

```dart
class OpkManager {
  Future<void> replenishOpks(OmemoDevice device) async {
    final currentCount = device.opks.length;
    
    if (currentCount < 25) {
      // Critical - replenish to 100
      final newDevice = await _generateNewOpks(device, 100 - currentCount);
      await saveDevice(newDevice);
      
      // Publish updated bundle
      await publishBundle(newDevice);
    }
  }
  
  Future<void> rotateOldOpks(OmemoDevice device) async {
    // Get OPK age
    final opkAges = await _getOpkAges();
    
    // Remove OPKs older than 30 days
    final cutoff = DateTime.now().subtract(Duration(days: 30));
    final toRemove = <int>[];
    
    for (final entry in opkAges.entries) {
      if (entry.value.isBefore(cutoff)) {
        toRemove.add(entry.key);
      }
    }
    
    if (toRemove.isNotEmpty) {
      final newDevice = await _removeAndRegenerateOpks(device, toRemove);
      await saveDevice(newDevice);
    }
  }
}
```

## Testing Persistence

### 1. Unit Tests

```dart
void main() {
  group('Persistence Tests', () {
    late PersistenceManager persistence;
    
    setUp(() async {
      persistence = PersistenceManager();
      await persistence.initialize(':memory:'); // In-memory DB for tests
    });
    
    test('Device roundtrip', () async {
      final device = await OmemoDevice.generateNewDevice('test@example.com');
      
      await persistence.saveDevice(device);
      final loaded = await persistence.loadDevice('test@example.com');
      
      expect(await loaded?.equals(device), isTrue);
    });
    
    test('Ratchet persistence', () async {
      final ratchets = [
        createTestRatchet('alice@example.com', 123),
        createTestRatchet('bob@example.com', 456),
      ];
      
      await persistence.commitRatchets(ratchets);
      
      final aliceData = await persistence.loadRatchets('alice@example.com');
      expect(aliceData?.ratchets.length, equals(1));
      
      final bobData = await persistence.loadRatchets('bob@example.com');
      expect(bobData?.ratchets.length, equals(1));
    });
    
    test('Trust data persistence', () async {
      final trustData = BTBVTrustData(
        'alice@example.com',
        123,
        BTBVTrustState.verified,
        true,
        true,
      );
      
      await persistence.setTrust(trustData);
      
      final loaded = await persistence.loadTrustData('alice@example.com');
      expect(loaded.length, equals(1));
      expect(loaded.first.state, equals(BTBVTrustState.verified));
    });
  });
}
```

### 2. Integration Tests

```dart
void main() {
  testWidgets('Full persistence flow', (tester) async {
    final persistence = PersistenceManager();
    await persistence.initialize();
    
    // Create managers with persistence
    final alice = await createManagerWithPersistence(
      'alice@example.com',
      persistence,
    );
    
    final bob = await createManagerWithPersistence(
      'bob@example.com',
      persistence,
    );
    
    // Exchange messages
    final encrypted = await alice.onOutgoingStanza(
      OmemoOutgoingStanza(['bob@example.com'], 'Hello'),
    );
    
    // Verify persistence
    final aliceRatchets = await persistence.loadRatchets('alice@example.com');
    expect(aliceRatchets?.ratchets.isNotEmpty, isTrue);
    
    // Simulate app restart
    final aliceRestored = await createManagerWithPersistence(
      'alice@example.com',
      persistence,
    );
    
    // Should be able to continue conversation
    final encrypted2 = await aliceRestored.onOutgoingStanza(
      OmemoOutgoingStanza(['bob@example.com'], 'Still here'),
    );
    
    expect(encrypted2.canSend, isTrue);
  });
}
```

## Best Practices

1. **Always use transactions** for multi-table updates
2. **Implement proper error handling** for storage failures
3. **Use encryption** for sensitive data at rest
4. **Regular backups** for user data protection
5. **Test migration paths** thoroughly
6. **Monitor storage size** and implement cleanup
7. **Use indices** for frequently queried data
8. **Batch operations** when possible
9. **Implement cache layers** for performance
10. **Version your storage schema** for future migrations
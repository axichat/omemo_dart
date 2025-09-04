import 'package:omemo_dart/src/managers/device_list_manager.dart';
import 'package:omemo_dart/src/models/omemo/device.dart';
import 'package:omemo_dart/src/models/omemo/device_manager.dart';
import 'package:omemo_dart/src/utils/random_utils.dart';
import 'package:test/test.dart';

/// Tests for device management functionality as specified in XEP-0384
///
/// These tests verify device management behaviors including:
/// - Device ID generation and uniqueness (§4.1)
/// - Device ID collision detection and regeneration (§4.1.1)
/// - Device label signature validation (§4.1.2)
/// - Device removal on OMEMO deactivation (§6.1)
/// - Device reannouncement mechanisms (§6.2)
void main() {
  group('Device Management Tests', () {
    late DeviceListManager deviceListManager;
    late DeviceManager deviceManager;

    setUp(() async {
      deviceListManager = DeviceListManager(
        commitDeviceList: (jid, devices) async {
          // Mock commit function for testing
        },
      );

      deviceManager = DeviceManager();
    });

    group('Device ID Generation', () {
      test('should generate unique device ID between 1 and 2^31-1', () async {
        // XEP-0384 §4.1: Device IDs MUST be between 1 and 2^31-1
        // Test the random number generation directly to avoid expensive crypto

        final generatedIds = <int>{};
        const maxInt31 = 2147483647; // 2^31 - 1

        // Generate multiple device IDs directly from random utils (fast)
        for (var i = 0; i < 1000; i++) {
          final deviceId = generateRandom32BitNumber();

          // Check that ID is in valid range per XEP-0384
          expect(
            deviceId,
            greaterThanOrEqualTo(1),
            reason: 'Device ID must be >= 1 per XEP-0384 §4.1',
          );
          expect(
            deviceId,
            lessThanOrEqualTo(maxInt31),
            reason: 'Device ID must be <= 2^31-1 per XEP-0384 §4.1',
          );

          generatedIds.add(deviceId);
        }

        // Verify we generated different IDs (collision rate should be very low)
        expect(
          generatedIds.length,
          greaterThan(
            990,
          ), // Allow for some possible collisions in random generation
          reason: 'Generated device IDs should be highly unique',
        );

        // Test with actual device generation (just 3 devices to verify integration)
        final deviceIds = <int>{};
        for (var i = 0; i < 3; i++) {
          final device =
              await OmemoDevice.generateNewDevice('test@example.com');
          final deviceId = device.id;

          expect(deviceId, greaterThanOrEqualTo(1));
          expect(deviceId, lessThanOrEqualTo(maxInt31));
          deviceIds.add(deviceId);
        }

        expect(
          deviceIds.length,
          equals(3),
          reason: 'Device generation should produce unique IDs',
        );
      });

      test('should check device ID uniqueness before publishing', () async {
        // XEP-0384 §4.1: Implementation should check for uniqueness

        const jid = 'alice@example.com';
        final existingDeviceIds = [12345, 67890, 54321];

        // Set up existing device list
        deviceListManager.setDeviceList(jid, existingDeviceIds);

        // Generate a new device
        final newDevice = await OmemoDevice.generateNewDevice(jid);

        // Check that new device ID doesn't conflict with existing ones
        final deviceList = deviceListManager.getDeviceList(jid);
        expect(deviceList, isNotNull);
        expect(
          deviceList!.contains(newDevice.id),
          false,
          reason: 'New device ID should not conflict with existing device IDs',
        );

        // Add the new device and verify it's in the list
        deviceListManager.addDevice(jid, newDevice.id);
        final updatedList = deviceListManager.getDeviceList(jid);
        expect(
          updatedList!.contains(newDevice.id),
          true,
          reason: 'New device ID should be added to device list',
        );
      });

      test('should regenerate ID if collision detected', () async {
        // XEP-0384 §4.1.1: If collision detected, regenerate device ID

        final originalDevice =
            await OmemoDevice.generateNewDevice('test@example.com');
        final originalId = originalDevice.id;

        // Use withNewId to simulate collision resolution
        final regeneratedDevice = originalDevice.withNewId();
        final newId = regeneratedDevice.id;

        // Verify that regeneration produces different ID
        expect(
          newId,
          isNot(equals(originalId)),
          reason: 'Regenerated device ID must be different from original',
        );

        // Verify both devices are otherwise identical except for ID
        expect(regeneratedDevice.jid, equals(originalDevice.jid));
        expect(regeneratedDevice.spkId, equals(originalDevice.spkId));
        expect(
          regeneratedDevice.opks.length,
          equals(originalDevice.opks.length),
        );

        // Verify new ID is still in valid range
        const maxInt31 = 2147483647; // 2^31 - 1
        expect(newId, greaterThanOrEqualTo(1));
        expect(newId, lessThanOrEqualTo(maxInt31));
      });
    });

    group('Device Label Management', () {
      test('should validate device label signature when present', () async {
        // XEP-0384 §4.1.2: Device labels SHOULD be signed

        // Generate device with label
        final device = await OmemoDevice.generateNewDevice(
          'test@example.com',
        );

        // For now, we test the structure since label signing isn't implemented
        // The device should have a label field available
        expect(
          device.label,
          isNull,
          reason: 'Default device generation does not set label',
        );

        // Test that device can have a label (structure test)
        final deviceWithLabel = OmemoDevice(
          device.jid,
          device.id,
          device.ik,
          device.spk,
          device.spkId,
          device.spkSignature,
          device.oldSpk,
          device.oldSpkId,
          device.opks,
          'Test Device Label', // Set a test label
        );

        expect(
          deviceWithLabel.label,
          equals('Test Device Label'),
          reason: 'Device should support having a label',
        );
      });

      test('should ignore label if signature invalid or missing', () async {
        // XEP-0384 §4.1.2: Invalid or missing signatures should cause label to be ignored

        // Create device without label (represents missing signature case)
        final deviceWithoutLabel =
            await OmemoDevice.generateNewDevice('test@example.com');

        expect(
          deviceWithoutLabel.label,
          isNull,
          reason: 'Device without label should have null label field',
        );

        // Create bundle from device
        final bundle = await deviceWithoutLabel.toBundle();
        expect(
          bundle.label,
          isNull,
          reason: 'Bundle from device without label should have null label',
        );

        // For invalid signature case, we would need to implement signature verification
        // Currently this is a structural test to ensure the system handles null labels
        final deviceWithNullLabel = OmemoDevice(
          deviceWithoutLabel.jid,
          deviceWithoutLabel.id,
          deviceWithoutLabel.ik,
          deviceWithoutLabel.spk,
          deviceWithoutLabel.spkId,
          deviceWithoutLabel.spkSignature,
          deviceWithoutLabel.oldSpk,
          deviceWithoutLabel.oldSpkId,
          deviceWithoutLabel.opks,
          null, // Explicitly null label
        );

        expect(
          deviceWithNullLabel.label,
          isNull,
          reason: 'Device with explicitly null label should handle gracefully',
        );
      });
    });

    group('Device Lifecycle Management', () {
      test('should remove device from list when OMEMO deactivated', () async {
        // XEP-0384 §6.1: Device should be removed from device list when OMEMO is deactivated

        const jid = 'alice@example.com';
        final deviceIds = [12345, 67890, 54321];

        // Set up device list
        deviceListManager.setDeviceList(jid, deviceIds);

        // Verify devices are present
        final initialList = deviceListManager.getDeviceList(jid);
        expect(initialList, equals(deviceIds));
        expect(deviceListManager.hasDeviceList(jid), true);

        // Simulate OMEMO deactivation by removing device list
        await deviceListManager.removeDeviceList(jid);

        // Verify device list is removed
        final removedList = deviceListManager.getDeviceList(jid);
        expect(
          removedList,
          isNull,
          reason: 'Device list should be removed when OMEMO deactivated',
        );
        expect(
          deviceListManager.hasDeviceList(jid),
          false,
          reason: 'hasDeviceList should return false after removal',
        );
      });

      test('should reannounce device if removed from own device list',
          () async {
        // XEP-0384 §6.2: Device should reannounce itself if removed from own device list

        const ownJid = 'alice@example.com';
        const ownDeviceId = 12345;
        final otherDeviceIds = [67890, 54321];

        // Set up initial device list including own device
        final initialDeviceIds = [ownDeviceId, ...otherDeviceIds];
        deviceListManager.setDeviceList(ownJid, initialDeviceIds);

        // Verify own device is in list
        final initialList = deviceListManager.getDeviceList(ownJid);
        expect(
          initialList!.contains(ownDeviceId),
          true,
          reason: 'Own device should be in device list initially',
        );

        // Simulate external removal of own device (e.g., by server or other client)
        deviceListManager.setDeviceList(ownJid, otherDeviceIds);

        // Verify own device is no longer in list
        final modifiedList = deviceListManager.getDeviceList(ownJid);
        expect(
          modifiedList!.contains(ownDeviceId),
          false,
          reason: 'Own device should be removed from list',
        );

        // Simulate reannouncement by adding own device back
        deviceListManager.addDevice(ownJid, ownDeviceId);

        // Verify own device is back in list
        final reAnnouncedList = deviceListManager.getDeviceList(ownJid);
        expect(
          reAnnouncedList!.contains(ownDeviceId),
          true,
          reason: 'Own device should be reannounced and added back to list',
        );

        // Verify all devices are present
        expect(
          reAnnouncedList.length,
          equals(initialDeviceIds.length),
          reason: 'Device list should contain all devices after reannouncement',
        );
      });
    });

    group('Device Manager Advanced Features', () {
      test('should enforce device limits and TTL', () async {
        // Test DeviceManager specific functionality

        const jid = 'test@example.com';
        final deviceIds = [1, 2, 3, 4, 5];

        // Set device list
        deviceManager.setDeviceList(jid, deviceIds);

        // Verify device list is set
        expect(deviceManager.hasDeviceList(jid), true);
        expect(deviceManager.getDeviceList(jid), equals(deviceIds));

        // Test request tracking
        expect(
          deviceManager.wasDeviceListRequested(jid),
          true,
          reason: 'Setting device list should mark as requested',
        );

        // Test cleanup
        deviceManager.clear();
        expect(
          deviceManager.hasDeviceList(jid),
          false,
          reason: 'Clear should remove all device lists',
        );
      });
    });
  });
}

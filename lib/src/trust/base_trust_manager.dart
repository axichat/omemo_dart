import 'package:meta/meta.dart';
import 'package:omemo_dart/src/trust/base.dart';

/// Base implementation of TrustManager that provides common functionality
/// and helper methods for concrete trust manager implementations.
abstract class BaseTrustManager extends TrustManager {
  /// Creates a new BaseTrustManager instance.
  BaseTrustManager();

  /// Validates that the JID is not empty.
  /// Throws ArgumentError if JID is empty.
  @protected
  void validateJid(String jid) {
    if (jid.isEmpty) {
      throw ArgumentError('JID cannot be empty');
    }
  }

  /// Validates that the device ID is positive.
  /// Throws ArgumentError if device ID is not positive.
  @protected
  void validateDeviceId(int deviceId) {
    if (deviceId <= 0) {
      throw ArgumentError('Device ID must be positive, got: $deviceId');
    }
  }

  /// Validates both JID and device ID using guard clauses.
  @protected
  void validateInput(String jid, int deviceId) {
    validateJid(jid);
    validateDeviceId(deviceId);
  }

  /// Provides a default no-op implementation for simple trust managers.
  /// Override this method if your trust manager needs to handle new sessions.
  @override
  Future<void> onNewSession(String jid, int deviceId) async {
    validateInput(jid, deviceId);
    // Default: no action needed
  }

  /// Provides a default no-op implementation for simple trust managers.
  /// Override this method if your trust manager needs to handle enablement.
  @override
  Future<void> setEnabled(String jid, int deviceId, bool enabled) async {
    validateInput(jid, deviceId);
    // Default: no action needed
  }

  /// Provides a default no-op implementation for simple trust managers.
  /// Override this method if your trust manager needs persistent storage.
  @override
  Future<void> removeTrustDecisionsForJid(String jid) async {
    validateJid(jid);
    // Default: no action needed
  }

  /// Provides a default no-op implementation for simple trust managers.
  /// Override this method if your trust manager needs to load trust data.
  @override
  Future<void> loadTrustData(String jid) async {
    validateJid(jid);
    // Default: no action needed
  }
}

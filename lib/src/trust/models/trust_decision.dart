import 'package:meta/meta.dart';

/// Represents a trust decision for a specific device.
/// This value object encapsulates the trust state and enablement status
/// of a device in an immutable way.
@immutable
class TrustDecision {
  /// Creates a new trust decision.
  const TrustDecision({
    required this.jid,
    required this.deviceId,
    required this.trusted,
    required this.enabled,
  });

  /// The JID this decision applies to.
  final String jid;

  /// The device ID this decision applies to.
  final int deviceId;

  /// Whether the device is trusted.
  final bool trusted;

  /// Whether the device is enabled for encryption.
  final bool enabled;

  /// Creates a copy of this trust decision with the given fields replaced.
  TrustDecision copyWith({
    String? jid,
    int? deviceId,
    bool? trusted,
    bool? enabled,
  }) {
    return TrustDecision(
      jid: jid ?? this.jid,
      deviceId: deviceId ?? this.deviceId,
      trusted: trusted ?? this.trusted,
      enabled: enabled ?? this.enabled,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TrustDecision &&
        other.jid == jid &&
        other.deviceId == deviceId &&
        other.trusted == trusted &&
        other.enabled == enabled;
  }

  @override
  int get hashCode {
    return Object.hash(jid, deviceId, trusted, enabled);
  }

  @override
  String toString() {
    return 'TrustDecision(jid: $jid, deviceId: $deviceId, trusted: $trusted, enabled: $enabled)';
  }
}

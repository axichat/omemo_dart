import 'package:meta/meta.dart';
import 'package:omemo_dart/src/trust/base_trust_manager.dart';

/// Only use for testing!
/// An implementation of TrustManager that always trusts every device and thus
/// has no internal state.
@visibleForTesting
class AlwaysTrustingTrustManager extends BaseTrustManager {
  @override
  Future<bool> isTrusted(String jid, int deviceId) async {
    validateInput(jid, deviceId);
    return true;
  }

  @override
  Future<bool> isEnabled(String jid, int deviceId) async {
    validateInput(jid, deviceId);
    return true;
  }
}

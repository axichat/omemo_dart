import 'package:omemo_dart/src/trust/implementations/always.dart';
import 'package:omemo_dart/src/trust/base.dart';
import 'package:omemo_dart/src/trust/implementations/btbv.dart';
import 'package:omemo_dart/src/trust/implementations/never.dart';

/// Factory for creating different types of trust managers.
class TrustManagerFactory {
  /// Creates an AlwaysTrustingTrustManager for testing purposes.
  static TrustManager createAlwaysTrusting() {
    return AlwaysTrustingTrustManager();
  }

  /// Creates a NeverTrustingTrustManager for testing purposes.
  static TrustManager createNeverTrusting() {
    return NeverTrustingTrustManager();
  }

  /// Creates a BlindTrustBeforeVerificationTrustManager with the provided callbacks.
  static TrustManager createBlindTrustBeforeVerification({
    BTBVLoadDataCallback? loadData,
    BTBVTrustCommitCallback? commit,
    BTBVRemoveTrustForJidCallback? removeTrust,
  }) {
    return BlindTrustBeforeVerificationTrustManager(
      loadData: loadData ?? btbvLoadDataStub,
      commit: commit ?? btbvCommitStub,
      removeTrust: removeTrust ?? btbvRemoveTrustStub,
    );
  }
}

import 'package:omemo_dart/src/trust/implementations/always.dart';

/// Test trust manager that tracks session creation for testing
class TestingTrustManager extends AlwaysTrustingTrustManager {
  final Map<String, int> devices = {};

  @override
  Future<void> onNewSession(String jid, int deviceId) async {
    devices[jid] = deviceId;
  }
}

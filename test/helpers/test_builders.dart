import 'package:omemo_dart/omemo_dart.dart';
import 'test_trust_manager.dart';

/// Builder for creating test OmemoDevice instances
class TestDeviceBuilder {
  String _jid = 'test@example.com';
  int _opkAmount = 1;

  void withJid(String jid) {
    _jid = jid;
  }

  void withOpkAmount(int amount) {
    _opkAmount = amount;
  }

  Future<OmemoDevice> build() async {
    return OmemoDevice.generateNewDevice(_jid, opkAmount: _opkAmount);
  }
}

/// Builder for creating test OmemoManager instances
class TestManagerBuilder {
  OmemoDevice? _device;
  TrustManager? _trustManager;
  SendEmptyOmemoMessageFunction? _sendEmptyMessage;
  FetchDeviceListFunction? _fetchDeviceList;
  FetchDeviceBundleFunction? _fetchDeviceBundle;
  DeviceListSubscribeFunction? _fetchDeviceListSubscriptions;
  PublishDeviceBundleFunction? _publishDeviceBundle;

  void withDevice(OmemoDevice device) {
    _device = device;
  }

  void withTrustManager(TrustManager trustManager) {
    _trustManager = trustManager;
  }

  void withEmptyMessageHandler(
    SendEmptyOmemoMessageFunction handler,
  ) {
    _sendEmptyMessage = handler;
  }

  void withDeviceListFetcher(FetchDeviceListFunction fetcher) {
    _fetchDeviceList = fetcher;
  }

  void withBundleFetcher(FetchDeviceBundleFunction fetcher) {
    _fetchDeviceBundle = fetcher;
  }

  void withSubscriptionsFetcher(
    DeviceListSubscribeFunction fetcher,
  ) {
    _fetchDeviceListSubscriptions = fetcher;
  }

  void withBundlePublisher(
    PublishDeviceBundleFunction publisher,
  ) {
    _publishDeviceBundle = publisher;
  }

  OmemoManager build() {
    final device = _device;
    if (device == null) {
      throw StateError('Device is required');
    }
    return OmemoManager(
      device,
      _trustManager ?? TestingTrustManager(),
      _sendEmptyMessage ?? (_, __) async {},
      _fetchDeviceList ?? (_) async => [],
      _fetchDeviceBundle ?? (_, __) async => null,
      _fetchDeviceListSubscriptions ?? (_) async {},
      _publishDeviceBundle ?? (_) async {},
    );
  }
}

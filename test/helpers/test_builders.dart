import 'package:omemo_dart/omemo_dart.dart';
import 'test_trust_manager.dart';

/// Builder for creating test OmemoDevice instances
class TestDeviceBuilder {
  String _jid = 'test@example.com';
  int _opkAmount = 1;

  TestDeviceBuilder withJid(String jid) {
    _jid = jid;
    return this;
  }

  TestDeviceBuilder withOpkAmount(int amount) {
    _opkAmount = amount;
    return this;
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

  TestManagerBuilder withDevice(OmemoDevice device) {
    _device = device;
    return this;
  }

  TestManagerBuilder withTrustManager(TrustManager trustManager) {
    _trustManager = trustManager;
    return this;
  }

  TestManagerBuilder withEmptyMessageHandler(SendEmptyOmemoMessageFunction handler) {
    _sendEmptyMessage = handler;
    return this;
  }

  TestManagerBuilder withDeviceListFetcher(FetchDeviceListFunction fetcher) {
    _fetchDeviceList = fetcher;
    return this;
  }

  TestManagerBuilder withBundleFetcher(FetchDeviceBundleFunction fetcher) {
    _fetchDeviceBundle = fetcher;
    return this;
  }

  TestManagerBuilder withSubscriptionsFetcher(DeviceListSubscribeFunction fetcher) {
    _fetchDeviceListSubscriptions = fetcher;
    return this;
  }

  TestManagerBuilder withBundlePublisher(PublishDeviceBundleFunction publisher) {
    _publishDeviceBundle = publisher;
    return this;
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

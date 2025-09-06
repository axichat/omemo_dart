# OMEMO XMPP Integration Guide

> **📖 Documentation Standards**
>
> This guide follows consistent conventions:
> - **🏛️ Library APIs**: omemo_dart provided functionality (import directly)
> - **👷 Consumer Implementation**: Code you must write for your project  
> - **📝 Template Code**: Complete implementation examples for integration
> - **⚠️ Integration Notes**: Critical requirements for proper OMEMO compliance
>
> Cross-references:
> - [Quick Start](omemo-quick-start.md) - Basic usage examples
> - [Library Boundaries](../CLAUDE.md#library-boundaries) - What's provided vs required
> - [API Reference](omemo-api-reference.md) - Complete callback templates

## Overview

This guide covers integrating omemo_dart with XMPP libraries and implementing XEP-0384 (OMEMO Encryption) properly.

## XEP-0384 Requirements

### Namespaces

```dart
const omemoNamespace = 'urn:xmpp:omemo:2';
const omemoBundlesNamespace = 'urn:xmpp:omemo:2:bundles';
const omemoDevicesNamespace = 'urn:xmpp:omemo:2:devices';
const sceNamespace = 'urn:xmpp:sce:1';
```

### PubSub Nodes

```dart
// Device list node
String getDeviceListNode() => omemoDevicesNamespace;

// Bundle node for specific device
String getBundleNode(int deviceId) => '$omemoBundlesNamespace:$deviceId';
```

## XMPP Stanza Formats

### 1. Device List Publication

```xml
<iq from='alice@example.com' type='set' id='announce1'>
  <pubsub xmlns='http://jabber.org/protocol/pubsub'>
    <publish node='urn:xmpp:omemo:2:devices'>
      <item id='current'>
        <devices xmlns='urn:xmpp:omemo:2'>
          <device id='12345' />
          <device id='67890' label='Phone' />
        </devices>
      </item>
    </publish>
  </pubsub>
</iq>
```

### 2. Bundle Publication

```xml
<iq type='set' from='alice@example.com' id='announce2'>
  <pubsub xmlns='http://jabber.org/protocol/pubsub'>
    <publish node='urn:xmpp:omemo:2:bundles:12345'>
      <item id='current'>
        <bundle xmlns='urn:xmpp:omemo:2'>
          <spk id='1'>base64-encoded-spk</spk>
          <spks>base64-signature</spks>
          <ik>base64-encoded-ik</ik>
          <prekeys>
            <pk id='1'>base64-opk-1</pk>
            <pk id='2'>base64-opk-2</pk>
            <!-- More OPKs -->
          </prekeys>
        </bundle>
      </item>
    </publish>
  </pubsub>
</iq>
```

### 3. Encrypted Message

```xml
<message from='alice@example.com' to='bob@example.com' id='msg1'>
  <encrypted xmlns='urn:xmpp:omemo:2'>
    <header sid='12345'>
      <keys jid='bob@example.com'>
        <key rid='67890' kex='true'>base64-key-material</key>
        <key rid='11111'>base64-key-material</key>
      </keys>
      <keys jid='alice@example.com'>
        <key rid='99999'>base64-key-material</key>
      </keys>
    </header>
    <payload>base64-encrypted-payload</payload>
  </encrypted>
  <store xmlns='urn:xmpp:hints' />
</message>
```

## Integration Implementations

### 1. xmpp Package Integration

```dart
import 'package:xmpp/xmpp.dart';
import 'package:omemo_dart/omemo_dart.dart';

class XmppOmemoIntegration {
  final XmppConnection connection;
  late final OmemoManager omemoManager;
  final Map<String, List<int>> _deviceListCache = {};
  
  Future<void> initialize() async {
    // Create device
    final device = await _loadOrCreateDevice();
    
    // Initialize OMEMO manager
    omemoManager = OmemoManager(
      device,
      BlindTrustBeforeVerificationTrustManager(),
      _sendEmptyOmemoMessage,
      _fetchDeviceList,
      _fetchDeviceBundle,
      _subscribeToDeviceList,
      _publishDeviceBundle,
    );
    
    // Set up XMPP handlers
    _setupStanzaHandlers();
    
    // Announce our device
    await _announceDevice();
  }
  
  void _setupStanzaHandlers() {
    // Handle incoming OMEMO messages
    connection.incomingStanzas.listen((stanza) {
      if (stanza is MessageStanza) {
        _handleIncomingMessage(stanza);
      }
    });
    
    // Handle PubSub events
    connection.pubsubEvents.listen((event) {
      if (event.node.startsWith(omemoDevicesNamespace)) {
        _handleDeviceListUpdate(event);
      }
    });
  }
  
  Future<void> _handleIncomingMessage(MessageStanza stanza) async {
    final encrypted = stanza.getChild('encrypted', namespace: omemoNamespace);
    if (encrypted == null) return;
    
    // Extract OMEMO data
    final header = encrypted.getChild('header');
    final sid = int.parse(header!.getAttribute('sid')!);
    
    // Find our keys
    final ourJid = connection.fullJid.bare;
    final keysElement = header.children.firstWhere(
      (child) => child.name == 'keys' && child.getAttribute('jid') == ourJid,
    );
    
    final encryptedKeys = <EncryptedKey>[];
    for (final keyElement in keysElement.children) {
      if (keyElement.name == 'key') {
        encryptedKeys.add(EncryptedKey(
          int.parse(keyElement.getAttribute('rid')!),
          keyElement.text!,
          keyElement.getAttribute('kex') == 'true',
        ));
      }
    }
    
    // Get payload
    final payloadElement = encrypted.getChild('payload');
    final payload = payloadElement?.text;
    
    // Decrypt
    final result = await omemoManager.onIncomingStanza(
      OmemoIncomingStanza(
        stanza.from.bare,
        sid,
        encryptedKeys,
        payload,
        false, // Set true if from MAM
      ),
    );
    
    if (result.error == null && result.payload != null) {
      // Process decrypted message
      _processDecryptedMessage(stanza, result.payload!);
    }
  }
  
  Future<void> sendEncryptedMessage(String to, String body) async {
    // Wrap in SCE using standardized helper
    final envelope = SCEHelper.createEnvelope(
      content: body,
      from: connection.fullJid.bare,
      to: to, // Optional recipient JID
    );
    
    // Encrypt
    final result = await omemoManager.onOutgoingStanza(
      OmemoOutgoingStanza([to], envelope),
    );
    
    if (!result.canSend) {
      throw Exception('Failed to encrypt message');
    }
    
    // Build message stanza
    final message = MessageStanza()
      ..to = JID.fromString(to)
      ..type = MessageType.chat
      ..id = _generateMessageId();
    
    // Add encrypted element
    final encrypted = XmlElement('encrypted', namespace: omemoNamespace);
    
    // Add header
    final header = XmlElement('header');
    header.addAttribute('sid', omemoManager.getDeviceId().toString());
    
    // Group keys by JID
    for (final entry in result.encryptedKeys.entries) {
      final keysElement = XmlElement('keys');
      keysElement.addAttribute('jid', entry.key);
      
      for (final key in entry.value) {
        final keyElement = XmlElement('key');
        keyElement.addAttribute('rid', key.rid.toString());
        if (key.kex) {
          keyElement.addAttribute('kex', 'true');
        }
        keyElement.text = key.value;
        keysElement.addChild(keyElement);
      }
      
      header.addChild(keysElement);
    }
    
    encrypted.addChild(header);
    
    // Add payload
    if (result.ciphertext != null) {
      final payload = XmlElement('payload');
      payload.text = base64.encode(result.ciphertext!);
      encrypted.addChild(payload);
    }
    
    message.addChild(encrypted);
    
    // Add hints
    message.addChild(XmlElement('store', namespace: 'urn:xmpp:hints'));
    
    // Send
    await connection.sendStanza(message);
  }
  
  // Callback implementations
  Future<void> _sendEmptyOmemoMessage(
    EncryptionResult result,
    String recipientJid,
  ) async {
    // Build heartbeat message (no payload)
    final message = MessageStanza()
      ..to = JID.fromString(recipientJid)
      ..type = MessageType.chat;
    
    // Add encrypted element without payload
    // ... similar to sendEncryptedMessage but without payload element
    
    await connection.sendStanza(message);
  }
  
  Future<List<int>?> _fetchDeviceList(String jid) async {
    // Check cache first
    if (_deviceListCache.containsKey(jid)) {
      return _deviceListCache[jid];
    }
    
    // Fetch from PubSub
    final iq = IqStanza(IqType.get)
      ..to = JID.fromString(jid)
      ..addChild(
        XmlElement('pubsub', namespace: 'http://jabber.org/protocol/pubsub')
          ..addChild(
            XmlElement('items')
              ..addAttribute('node', omemoDevicesNamespace),
          ),
      );
    
    final response = await connection.sendIqAndWaitForResponse(iq);
    
    if (response.type != IqType.result) return null;
    
    // Parse device list
    final devices = <int>[];
    final items = response.getChild('pubsub')?.getChild('items');
    final devicesElement = items?.getChild('item')?.getChild('devices');
    
    if (devicesElement != null) {
      for (final device in devicesElement.children) {
        if (device.name == 'device') {
          devices.add(int.parse(device.getAttribute('id')!));
        }
      }
    }
    
    _deviceListCache[jid] = devices;
    return devices;
  }
  
  Future<OmemoBundle?> _fetchDeviceBundle(String jid, int deviceId) async {
    final iq = IqStanza(IqType.get)
      ..to = JID.fromString(jid)
      ..addChild(
        XmlElement('pubsub', namespace: 'http://jabber.org/protocol/pubsub')
          ..addChild(
            XmlElement('items')
              ..addAttribute('node', '$omemoBundlesNamespace:$deviceId'),
          ),
      );
    
    final response = await connection.sendIqAndWaitForResponse(iq);
    
    if (response.type != IqType.result) return null;
    
    // Parse bundle
    final bundle = response
        .getChild('pubsub')
        ?.getChild('items')
        ?.getChild('item')
        ?.getChild('bundle');
    
    if (bundle == null) return null;
    
    // Extract bundle data
    final spk = bundle.getChild('spk');
    final spks = bundle.getChild('spks');
    final ik = bundle.getChild('ik');
    final prekeys = bundle.getChild('prekeys');
    
    final opks = <int, String>{};
    if (prekeys != null) {
      for (final pk in prekeys.children) {
        if (pk.name == 'pk') {
          opks[int.parse(pk.getAttribute('id')!)] = pk.text!;
        }
      }
    }
    
    return OmemoBundle(
      jid,
      deviceId,
      spk!.text!,
      int.parse(spk.getAttribute('id')!),
      spks!.text!,
      ik!.text!,
      opks,
      null, // label not in bundle
    );
  }
  
  Future<void> _subscribeToDeviceList(String jid) async {
    // Subscribe to PubSub node
    final iq = IqStanza(IqType.set)
      ..to = connection.serverJid
      ..addChild(
        XmlElement('pubsub', namespace: 'http://jabber.org/protocol/pubsub')
          ..addChild(
            XmlElement('subscribe')
              ..addAttribute('node', omemoDevicesNamespace)
              ..addAttribute('jid', connection.fullJid.toString()),
          ),
      );
    
    await connection.sendIqAndWaitForResponse(iq);
  }
  
  Future<void> _publishDeviceBundle(OmemoDevice device) async {
    final bundle = await device.toBundle();
    
    // Build bundle XML
    final bundleElement = XmlElement('bundle', namespace: omemoNamespace);
    
    // Add SPK
    bundleElement.addChild(
      XmlElement('spk')
        ..addAttribute('id', bundle.spkId.toString())
        ..text = bundle.spk,
    );
    
    // Add SPK signature
    bundleElement.addChild(XmlElement('spks')..text = bundle.spkSignature);
    
    // Add IK
    bundleElement.addChild(XmlElement('ik')..text = bundle.ik);
    
    // Add OPKs
    final prekeysElement = XmlElement('prekeys');
    for (final entry in bundle.opks.entries) {
      prekeysElement.addChild(
        XmlElement('pk')
          ..addAttribute('id', entry.key.toString())
          ..text = entry.value,
      );
    }
    bundleElement.addChild(prekeysElement);
    
    // Publish to PubSub
    final iq = IqStanza(IqType.set)
      ..addChild(
        XmlElement('pubsub', namespace: 'http://jabber.org/protocol/pubsub')
          ..addChild(
            XmlElement('publish')
              ..addAttribute('node', '$omemoBundlesNamespace:${device.id}')
              ..addChild(
                XmlElement('item')
                  ..addAttribute('id', 'current')
                  ..addChild(bundleElement),
              ),
          ),
      );
    
    await connection.sendIqAndWaitForResponse(iq);
  }
  
  Future<void> _announceDevice() async {
    // Get current device list
    final ourJid = connection.fullJid.bare;
    var devices = await _fetchDeviceList(ourJid) ?? [];
    
    // Add our device if not present
    if (!devices.contains(omemoManager.getDeviceId())) {
      devices.add(omemoManager.getDeviceId());
      
      // Publish updated list
      await _publishDeviceList(devices);
    }
    
    // Publish our bundle
    await _publishDeviceBundle(await omemoManager.getDevice());
  }
  
  Future<void> _publishDeviceList(List<int> devices) async {
    final devicesElement = XmlElement('devices', namespace: omemoNamespace);
    
    for (final deviceId in devices) {
      devicesElement.addChild(
        XmlElement('device')..addAttribute('id', deviceId.toString()),
      );
    }
    
    final iq = IqStanza(IqType.set)
      ..addChild(
        XmlElement('pubsub', namespace: 'http://jabber.org/protocol/pubsub')
          ..addChild(
            XmlElement('publish')
              ..addAttribute('node', omemoDevicesNamespace)
              ..addChild(
                XmlElement('item')
                  ..addAttribute('id', 'current')
                  ..addChild(devicesElement),
              ),
          ),
      );
    
    await connection.sendIqAndWaitForResponse(iq);
  }
}
```

### 2. moxxmpp Integration

```dart
import 'package:moxxmpp/moxxmpp.dart';
import 'package:omemo_dart/omemo_dart.dart';

class MoxxmppOmemoManager extends XmppManagerBase {
  late OmemoManager _omemoManager;
  
  @override
  String get id => 'org.moxxmpp.omemo';
  
  @override
  String get name => 'OmemoManager';
  
  @override
  Future<void> onXmppEvent(XmppEvent event) async {
    if (event is MessageEvent) {
      await _handleMessage(event);
    } else if (event is StreamNegotiationsDoneEvent) {
      await _onConnected();
    }
  }
  
  @override
  Future<bool> isSupported() async => true;
  
  Future<void> initialize() async {
    // Initialize OMEMO
    final device = await _loadOrCreateDevice();
    
    _omemoManager = OmemoManager(
      device,
      BlindTrustBeforeVerificationTrustManager(),
      _sendHeartbeat,
      _fetchDeviceList,
      _fetchBundle,
      _subscribeToDeviceList,
      _publishBundle,
    );
    
    // Register features
    getAttributes()
      .getManagerById<DiscoManager>(discoManager)!
      .addFeature(omemoNamespace);
  }
  
  Future<void> sendEncryptedMessage(
    JID to,
    String body, {
    String? conversationId,
  }) async {
    // Create SCE envelope
    final envelope = buildSCEEnvelope(
      body: body,
      from: getAttributes().getFullJID().toBare().toString(),
    );
    
    // Encrypt
    final encrypted = await _omemoManager.onOutgoingStanza(
      OmemoOutgoingStanza([to.toBare().toString()], envelope),
    );
    
    if (!encrypted.canSend) {
      throw OmemoEncryptionException(encrypted.deviceEncryptionErrors);
    }
    
    // Build stanza
    final stanza = Stanza.message(
      to: to.toString(),
      type: 'chat',
      children: [
        _buildEncryptedElement(encrypted),
        StanzaElement(
          tag: 'store',
          namespace: 'urn:xmpp:hints',
        ),
      ],
    );
    
    // Send
    await getAttributes().sendStanza(stanza);
  }
  
  Future<void> _handleMessage(MessageEvent event) async {
    final encrypted = event.stanza.firstTag('encrypted', namespace: omemoNamespace);
    if (encrypted == null) return;
    
    // Extract OMEMO data
    final header = encrypted.firstTag('header')!;
    final sid = int.parse(header.attributes['sid']!);
    
    // Get our keys
    final ourJid = getAttributes().getFullJID().toBare().toString();
    final keys = _extractKeysForJid(header, ourJid);
    
    // Get payload
    final payload = encrypted.firstTag('payload')?.innerText;
    
    // Decrypt
    final result = await _omemoManager.onIncomingStanza(
      OmemoIncomingStanza(
        JID.fromString(event.stanza.from!).toBare().toString(),
        sid,
        keys,
        payload,
        false,
      ),
    );
    
    if (result.error == null && result.payload != null) {
      // Parse SCE envelope
      final envelope = parseSCEEnvelope(result.payload!);
      
      // Emit decrypted message event
      getAttributes().sendEvent(
        OmemoMessageEvent(
          from: event.stanza.from!,
          body: envelope.body,
          timestamp: envelope.timestamp,
        ),
      );
    }
  }
  
  StanzaElement _buildEncryptedElement(EncryptionResult result) {
    final children = <StanzaElement>[];
    
    // Build header
    final headerChildren = <StanzaElement>[];
    for (final entry in result.encryptedKeys.entries) {
      final keysChildren = <StanzaElement>[];
      
      for (final key in entry.value) {
        final attrs = <String, String>{
          'rid': key.rid.toString(),
        };
        if (key.kex) attrs['kex'] = 'true';
        
        keysChildren.add(StanzaElement(
          tag: 'key',
          attributes: attrs,
          text: key.value,
        ));
      }
      
      headerChildren.add(StanzaElement(
        tag: 'keys',
        attributes: {'jid': entry.key},
        children: keysChildren,
      ));
    }
    
    children.add(StanzaElement(
      tag: 'header',
      attributes: {'sid': _omemoManager.getDeviceId().toString()},
      children: headerChildren,
    ));
    
    // Add payload if present
    if (result.ciphertext != null) {
      children.add(StanzaElement(
        tag: 'payload',
        text: base64.encode(result.ciphertext!),
      ));
    }
    
    return StanzaElement(
      tag: 'encrypted',
      namespace: omemoNamespace,
      children: children,
    );
  }
}
```

### 3. Stanza Content Encryption (XEP-0420)

```dart
class SCEHelper {
  static String createEnvelope({
    required String content,
    required String from,
    String? to,
    DateTime? timestamp,
    Map<String, String>? additionalElements,
  }) {
    final buffer = StringBuffer();
    buffer.write('<envelope xmlns="urn:xmpp:sce:1">');
    
    // Content
    buffer.write('<content>');
    buffer.write(content);
    buffer.write('</content>');
    
    // Random padding (XEP-0420 requirement)
    buffer.write('<rpad>');
    buffer.write(_generateStandardPadding());
    buffer.write('</rpad>');
    
    // From
    buffer.write('<from jid="$from"/>');
    
    // To (optional)
    if (to != null) {
      buffer.write('<to jid="$to"/>');
    }
    
    // Time
    buffer.write('<time stamp="${(timestamp ?? DateTime.now().toUtc()).toIso8601String()}"/>');
    
    // Additional elements
    additionalElements?.forEach((key, value) {
      buffer.write('<$key>$value</$key>');
    });
    
    buffer.write('</envelope>');
    
    return buffer.toString();
  }
  
  static SCEEnvelope parseEnvelope(String xml) {
    final doc = XmlDocument.parse(xml);
    final envelope = doc.rootElement;
    
    // Extract content
    final content = envelope.findElements('content').first;
    
    // Extract metadata
    final from = envelope.findElements('from').first.getAttribute('jid')!;
    final to = envelope.findElements('to').firstOrNull?.getAttribute('jid');
    
    final timeStr = envelope.findElements('time').first.getAttribute('stamp')!;
    final timestamp = DateTime.parse(timeStr);
    
    return SCEEnvelope(
      content: content.innerXml,
      from: from,
      to: to,
      timestamp: timestamp,
    );
  }
  
  // EXAMPLE ONLY - Consumer must implement
  // Standardized padding generation using same pattern as quick-start
  static String _generateStandardPadding() {
    // Generate 16-200 random characters (XEP-0420 recommendation)
    final length = 16 + Random.secure().nextInt(185);
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    
    return List.generate(
      length,
      (_) => chars[Random.secure().nextInt(chars.length)],
    ).join();
  }
}

class SCEEnvelope {
  final String content;
  final String from;
  final String? to;
  final DateTime timestamp;
  
  const SCEEnvelope({
    required this.content,
    required this.from,
    this.to,
    required this.timestamp,
  });
  
  String get body {
    // Extract body from content
    final doc = XmlDocument.parse('<root>$content</root>');
    return doc.findAllElements('body').first.text;
  }
}
```

## PubSub Configuration

### 1. Node Configuration

```dart
class OmemoPubSubConfig {
  static Future<void> configureDeviceListNode(XmppConnection connection) async {
    final config = {
      'pubsub#persist_items': 'true',
      'pubsub#access_model': 'open',
      'pubsub#max_items': '1',
    };
    
    await _configureNode(
      connection,
      omemoDevicesNamespace,
      config,
    );
  }
  
  static Future<void> configureBundleNode(
    XmppConnection connection,
    int deviceId,
  ) async {
    final config = {
      'pubsub#persist_items': 'true',
      'pubsub#access_model': 'open',
      'pubsub#max_items': '1',
    };
    
    await _configureNode(
      connection,
      '$omemoBundlesNamespace:$deviceId',
      config,
    );
  }
  
  static Future<void> _configureNode(
    XmppConnection connection,
    String node,
    Map<String, String> config,
  ) async {
    // Build configuration form
    final form = XmlElement('x', namespace: 'jabber:x:data')
      ..addAttribute('type', 'submit');
    
    for (final entry in config.entries) {
      form.addChild(
        XmlElement('field')
          ..addAttribute('var', entry.key)
          ..addChild(XmlElement('value')..text = entry.value),
      );
    }
    
    // Send configuration
    final iq = IqStanza(IqType.set)
      ..addChild(
        XmlElement('pubsub', namespace: 'http://jabber.org/protocol/pubsub#owner')
          ..addChild(
            XmlElement('configure')
              ..addAttribute('node', node)
              ..addChild(form),
          ),
      );
    
    await connection.sendIqAndWaitForResponse(iq);
  }
}
```

### 2. Automatic Node Creation

```dart
class AutoNodeCreator {
  static Future<void> ensureNodesExist(
    XmppConnection connection,
    int deviceId,
  ) async {
    // Check/create device list node
    if (!await _nodeExists(connection, omemoDevicesNamespace)) {
      await _createNode(connection, omemoDevicesNamespace);
      await OmemoPubSubConfig.configureDeviceListNode(connection);
    }
    
    // Check/create bundle node
    final bundleNode = '$omemoBundlesNamespace:$deviceId';
    if (!await _nodeExists(connection, bundleNode)) {
      await _createNode(connection, bundleNode);
      await OmemoPubSubConfig.configureBundleNode(connection, deviceId);
    }
  }
  
  static Future<bool> _nodeExists(
    XmppConnection connection,
    String node,
  ) async {
    try {
      final iq = IqStanza(IqType.get)
        ..to = connection.serverJid
        ..addChild(
          XmlElement('pubsub', namespace: 'http://jabber.org/protocol/pubsub')
            ..addChild(
              XmlElement('items')..addAttribute('node', node),
            ),
        );
      
      final response = await connection.sendIqAndWaitForResponse(iq);
      return response.type == IqType.result;
    } catch (e) {
      return false;
    }
  }
  
  static Future<void> _createNode(
    XmppConnection connection,
    String node,
  ) async {
    final iq = IqStanza(IqType.set)
      ..to = connection.serverJid
      ..addChild(
        XmlElement('pubsub', namespace: 'http://jabber.org/protocol/pubsub')
          ..addChild(
            XmlElement('create')..addAttribute('node', node),
          ),
      );
    
    await connection.sendIqAndWaitForResponse(iq);
  }
}
```

## Message Archive Management (MAM) Integration

```dart
class MAMOmemoHandler {
  final OmemoManager omemoManager;
  
  Future<void> processMamMessages(List<MamMessage> messages) async {
    // Group messages by conversation
    final conversations = <String, List<MamMessage>>{};
    
    for (final msg in messages) {
      final key = msg.from.toBare().toString();
      conversations.putIfAbsent(key, () => []).add(msg);
    }
    
    // Process each conversation
    for (final entry in conversations.entries) {
      await _processConversation(entry.key, entry.value);
    }
  }
  
  Future<void> _processConversation(
    String jid,
    List<MamMessage> messages,
  ) async {
    // Sort by timestamp
    messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    
    // Track used OPKs
    final usedOpks = <int>{};
    
    for (final msg in messages) {
      if (!msg.hasOmemo) continue;
      
      // Decrypt with catchup flag
      final result = await omemoManager.onIncomingStanza(
        OmemoIncomingStanza(
          msg.from.toBare().toString(),
          msg.omemoSenderId!,
          msg.omemoKeys!,
          msg.omemoPayload,
          true, // Is catchup
        ),
      );
      
      if (result.usedOpkId != null) {
        usedOpks.add(result.usedOpkId!);
      }
      
      if (result.error == null) {
        // Store decrypted message
        await storeDecryptedMessage(msg, result.payload);
      }
    }
    
    // Replace used OPKs after processing all messages
    for (final opkId in usedOpks) {
      await omemoManager.replaceOnetimePrekey(opkId);
    }
  }
}
```

## Carbon Copies (XEP-0280) Support

```dart
class CarbonOmemoHandler {
  final OmemoManager omemoManager;
  
  Future<void> handleCarbonCopy(CarbonStanza carbon) async {
    final message = carbon.forwarded.stanza;
    
    // Check if it's an OMEMO message
    final encrypted = message.getChild('encrypted', namespace: omemoNamespace);
    if (encrypted == null) return;
    
    // Determine if we sent or received
    final isOutgoing = carbon.type == CarbonType.sent;
    
    if (isOutgoing) {
      // Decrypt our own message (we encrypted to ourselves)
      await _handleOwnMessage(message);
    } else {
      // Handle as normal incoming
      await _handleIncomingMessage(message);
    }
  }
  
  Future<void> _handleOwnMessage(MessageStanza message) async {
    // Extract keys for our JID
    final ourJid = connection.fullJid.bare;
    final header = message.getChild('encrypted')!.getChild('header')!;
    
    // Find our keys
    final keysElement = header.children.firstWhere(
      (child) => child.name == 'keys' && child.getAttribute('jid') == ourJid,
      orElse: () => null,
    );
    
    if (keysElement == null) {
      // We didn't encrypt to ourselves
      return;
    }
    
    // Process as incoming from ourselves
    // This allows us to see our own messages on other devices
  }
}
```

## Error Handling

```dart
class OmemoXmppErrorHandler {
  static void handleEncryptionError(
    Map<String, List<EncryptToJidError>> errors,
  ) {
    for (final entry in errors.entries) {
      final jid = entry.key;
      
      for (final error in entry.value) {
        if (error.error is NoKeyMaterialAvailableError) {
          print('No bundle available for $jid:${error.device}');
          // Queue for retry
        } else if (error.error is NotTrustedError) {
          print('Device ${error.device} of $jid is not trusted');
          // Notify user
        }
      }
    }
  }
  
  static void handleDecryptionError(OmemoError error, String from) {
    if (error is InvalidMessageHMACError) {
      print('Message from $from failed HMAC verification');
      // Log security event
    } else if (error is NoSessionWithDeviceError) {
      print('No session with $from');
      // Request key exchange
    } else if (error is MalformedCiphertextError) {
      print('Malformed ciphertext from $from: ${error.ex}');
      // Request resend
    }
  }
}
```

## Testing XMPP Integration

```dart
void main() {
  group('XMPP Integration Tests', () {
    late MockXmppConnection connection;
    late XmppOmemoIntegration integration;
    
    setUp(() async {
      connection = MockXmppConnection();
      integration = XmppOmemoIntegration(connection);
      await integration.initialize();
    });
    
    test('Device announcement', () async {
      // Verify device list publication
      verify(() => connection.sendStanza(
        argThat(isA<IqStanza>()
          .having((iq) => iq.type, 'type', IqType.set)
          .having(
            (iq) => iq.children.first.children.first.getAttribute('node'),
            'node',
            omemoDevicesNamespace,
          )),
      )).called(1);
      
      // Verify bundle publication
      verify(() => connection.sendStanza(
        argThat(isA<IqStanza>()
          .having(
            (iq) => iq.children.first.children.first.getAttribute('node'),
            'node',
            startsWith(omemoBundlesNamespace),
          )),
      )).called(1);
    });
    
    test('Message encryption flow', () async {
      // Mock device list fetch
      when(() => connection.sendIqAndWaitForResponse(any()))
        .thenAnswer((_) async => createMockDeviceListResponse());
      
      // Send encrypted message
      await integration.sendEncryptedMessage(
        'bob@example.com',
        'Hello Bob!',
      );
      
      // Verify encrypted stanza
      verify(() => connection.sendStanza(
        argThat(isA<MessageStanza>()
          .having(
            (msg) => msg.children.any((c) => c.name == 'encrypted'),
            'has encrypted',
            true,
          )),
      )).called(1);
    });
  });
}
```

## Best Practices

1. **Always use SCE** - Wrap content in XEP-0420 envelopes
2. **Handle PubSub errors gracefully** - Nodes may not exist
3. **Cache device lists** - Reduce PubSub queries
4. **Batch bundle fetches** - When encrypting to multiple devices
5. **Subscribe to device updates** - Stay synchronized
6. **Encrypt to self** - For multi-device support
7. **Handle MAM properly** - Don't replace OPKs during catchup
8. **Implement retry logic** - For failed bundle fetches
9. **Log security events** - Track HMAC failures
10. **Test with real servers** - PubSub implementations vary
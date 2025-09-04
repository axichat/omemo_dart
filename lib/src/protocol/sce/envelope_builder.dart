import 'dart:math';
import 'package:omemo_dart/src/protocol/sce/envelope.dart';

/// Builder for creating SCE envelopes with proper validation and defaults
class SceEnvelopeBuilder {
  String? _content;
  String? _rpad;
  String? _from;
  String? _to;
  String? _timestamp;
  bool _isGroupChat = false;

  static final Random _random = Random.secure();

  /// Sets the content to be encrypted
  SceEnvelopeBuilder withContent(String content) {
    _content = content;
    return this;
  }

  /// Sets custom random padding. If not called, random padding will be generated.
  SceEnvelopeBuilder withRandomPadding(String rpad) {
    _rpad = rpad;
    return this;
  }

  /// Sets the sender's JID (SHOULD be present according to XEP-0384)
  SceEnvelopeBuilder withFrom(String from) {
    _from = from;
    return this;
  }

  /// Sets the recipient's JID (MUST be present for group chats)
  SceEnvelopeBuilder withTo(String to) {
    _to = to;
    return this;
  }

  /// Sets the timestamp
  SceEnvelopeBuilder withTimestamp(String timestamp) {
    _timestamp = timestamp;
    return this;
  }

  /// Indicates this is a group chat message (makes 'to' element mandatory)
  SceEnvelopeBuilder asGroupChatMessage() {
    _isGroupChat = true;
    return this;
  }

  /// Generates random padding of specified length using secure random bytes
  String _generateRandomPadding([int length = 16]) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_';
    return String.fromCharCodes(
      List.generate(
        length,
        (_) => chars.codeUnitAt(_random.nextInt(chars.length)),
      ),
    );
  }

  /// Builds the SCE envelope with validation
  SceEnvelope build() {
    // Validate required fields
    if (_content == null || _content!.trim().isEmpty) {
      throw ArgumentError('Content is required for SCE envelope');
    }

    // Generate random padding if not provided
    final rpad = _rpad ?? _generateRandomPadding();

    // Validate group chat requirements
    if (_isGroupChat && (_to == null || _to!.trim().isEmpty)) {
      throw ArgumentError('To field is required for group chat messages');
    }

    return SceEnvelope(
      content: _content!,
      rpad: rpad,
      from: _from,
      to: _to,
      timestamp: _timestamp,
    );
  }
}

import 'package:meta/meta.dart';

/// Represents an SCE (Stanza Content Encryption) envelope as defined in XEP-0420
/// for use with OMEMO according to XEP-0384.
@immutable
class SceEnvelope {
  const SceEnvelope({
    required this.content,
    required this.rpad,
    this.from,
    this.to,
    this.timestamp,
  });

  /// The content to be encrypted, typically the body of the message
  final String content;

  /// Required random padding to prevent length-based attacks
  final String rpad;

  /// SHOULD be present - the sender's JID
  final String? from;

  /// MUST be present for group chats - the recipient's JID
  final String? to;

  /// Optional timestamp element
  final String? timestamp;

  /// Converts the envelope to its XML representation
  String toXml() {
    final buffer = StringBuffer();
    buffer.write("<envelope xmlns='urn:xmpp:sce:1'>");

    // Content element
    buffer.write('<content>');
    buffer.write(content);
    buffer.write('</content>');

    // Required rpad element
    buffer.write('<rpad>');
    buffer.write(rpad);
    buffer.write('</rpad>');

    // Optional from element
    if (from != null) {
      buffer.write("<from jid='$from' />");
    }

    // Required to element for group chats
    if (to != null) {
      buffer.write("<to jid='$to' />");
    }

    // Optional timestamp element
    if (timestamp != null) {
      buffer.write("<time stamp='$timestamp' />");
    }

    buffer.write('</envelope>');
    return buffer.toString();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SceEnvelope &&
        other.content == content &&
        other.rpad == rpad &&
        other.from == from &&
        other.to == to &&
        other.timestamp == timestamp;
  }

  @override
  int get hashCode {
    return Object.hash(content, rpad, from, to, timestamp);
  }
}

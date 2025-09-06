import 'package:omemo_dart/src/protocol/stanza/stanza.dart';

/// Validation result for stanza validation operations.
class StanzaValidationResult {
  const StanzaValidationResult._(this.isValid, this.errors);

  /// Creates a successful validation result.
  const StanzaValidationResult.valid() : this._(true, const []);

  /// Creates a failed validation result with errors.
  const StanzaValidationResult.invalid(List<String> errors)
      : this._(false, errors);

  /// Whether the validation passed.
  final bool isValid;

  /// List of validation error messages.
  final List<String> errors;
}

/// Validator for OMEMO stanza objects.
class StanzaValidator {
  /// Validates an incoming OMEMO stanza.
  static StanzaValidationResult validateIncoming(OmemoIncomingStanza stanza) {
    final errors = <String>[];

    if (stanza.bareSenderJid.trim().isEmpty) {
      errors.add('Bare sender JID cannot be empty');
    }

    if (stanza.senderDeviceId < 0) {
      errors.add('Sender device ID must be non-negative');
    }

    if (!_isValidJid(stanza.bareSenderJid)) {
      errors.add('Invalid JID format for sender');
    }

    return errors.isEmpty
        ? const StanzaValidationResult.valid()
        : StanzaValidationResult.invalid(errors);
  }

  /// Validates an outgoing OMEMO stanza.
  static StanzaValidationResult validateOutgoing(OmemoOutgoingStanza stanza) {
    final errors = <String>[];

    if (stanza.recipientJids.isEmpty) {
      errors.add('At least one recipient JID is required');
    }

    for (final jid in stanza.recipientJids) {
      if (jid.trim().isEmpty) {
        errors.add('Recipient JID cannot be empty');
      } else if (!_isValidJid(jid)) {
        errors.add('Invalid JID format: $jid');
      }
    }

    return errors.isEmpty
        ? const StanzaValidationResult.valid()
        : StanzaValidationResult.invalid(errors);
  }

  /// Basic JID format validation.
  static bool _isValidJid(String jid) {
    if (jid.trim().isEmpty) return false;

    // Must contain exactly one @ character
    final atCount = jid.split('@').length - 1;
    if (atCount != 1) return false;

    // Basic check: must contain @ and have parts before and after
    final atIndex = jid.indexOf('@');
    if (atIndex <= 0 || atIndex >= jid.length - 1) return false;

    // Check for valid domain part (after @)
    final domain = jid.substring(atIndex + 1);
    if (domain.contains('..') ||
        domain.startsWith('.') ||
        domain.endsWith('.')) {
      return false;
    }

    return true;
  }
}

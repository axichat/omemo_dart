import 'package:omemo_dart/src/protocol/sce/envelope.dart';
import 'package:omemo_dart/src/protocol/sce/envelope_builder.dart';
import 'package:test/test.dart';

void main() {
  group('SceEnvelope', () {
    test('creates envelope with required elements', () {
      const envelope = SceEnvelope(
        content: '<body>Hello World</body>',
        rpad: 'random-padding-123',
      );

      final xml = envelope.toXml();

      expect(xml, contains("<envelope xmlns='urn:xmpp:sce:1'>"));
      expect(xml, contains('<content><body>Hello World</body></content>'));
      expect(xml, contains('<rpad>random-padding-123</rpad>'));
      expect(xml, contains('</envelope>'));
    });

    test('creates envelope with optional elements', () {
      const envelope = SceEnvelope(
        content: '<body>Hello World</body>',
        rpad: 'random-padding-123',
        from: 'alice@example.com',
        to: 'bob@example.com',
        timestamp: '2023-01-01T00:00:00Z',
      );

      final xml = envelope.toXml();

      expect(xml, contains("<from jid='alice@example.com' />"));
      expect(xml, contains("<to jid='bob@example.com' />"));
      expect(xml, contains("<time stamp='2023-01-01T00:00:00Z' />"));
    });
  });

  group('SceEnvelopeBuilder', () {
    test('builds basic envelope', () {
      final envelope =
          SceEnvelopeBuilder().withContent('<body>Test message</body>').build();

      expect(envelope.content, equals('<body>Test message</body>'));
      expect(envelope.rpad.isNotEmpty, isTrue);
      expect(envelope.from, isNull);
      expect(envelope.to, isNull);
      expect(envelope.timestamp, isNull);
    });

    test('builds envelope with all optional fields', () {
      final envelope = SceEnvelopeBuilder()
          .withContent('<body>Test message</body>')
          .withRandomPadding('custom-pad')
          .withFrom('sender@example.com')
          .withTo('recipient@example.com')
          .withTimestamp('2023-01-01T00:00:00Z')
          .build();

      expect(envelope.content, equals('<body>Test message</body>'));
      expect(envelope.rpad, equals('custom-pad'));
      expect(envelope.from, equals('sender@example.com'));
      expect(envelope.to, equals('recipient@example.com'));
      expect(envelope.timestamp, equals('2023-01-01T00:00:00Z'));
    });

    test('validates group chat requirements', () {
      expect(
        () => SceEnvelopeBuilder()
            .withContent('<body>Test</body>')
            .asGroupChatMessage()
            .build(),
        throwsArgumentError,
      );

      final envelope = SceEnvelopeBuilder()
          .withContent('<body>Test</body>')
          .withTo('group@example.com')
          .asGroupChatMessage()
          .build();

      expect(envelope.to, equals('group@example.com'));
    });

    test('validates required content', () {
      expect(
        () => SceEnvelopeBuilder().build(),
        throwsArgumentError,
      );

      expect(
        () => SceEnvelopeBuilder().withContent('').build(),
        throwsArgumentError,
      );
    });

    test('generates secure random padding', () {
      final envelope1 =
          SceEnvelopeBuilder().withContent('<body>Test</body>').build();

      final envelope2 =
          SceEnvelopeBuilder().withContent('<body>Test</body>').build();

      // Random padding should be different each time
      expect(envelope1.rpad, isNot(equals(envelope2.rpad)));
      expect(envelope1.rpad.length, equals(16)); // default length
      expect(envelope2.rpad.length, equals(16));
    });
  });
}

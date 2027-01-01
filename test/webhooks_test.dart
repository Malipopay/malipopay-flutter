import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:malipopay/malipopay.dart';
import 'package:test/test.dart';

const secret = 'whsec_test_secret_123';

String sign(String payload, String secret) {
  final digest =
      Hmac(sha256, utf8.encode(secret)).convert(utf8.encode(payload));
  return 'sha256=$digest';
}

void main() {
  group('Webhooks', () {
    final webhooks = Webhooks(secret: secret);

    group('verify', () {
      test('returns true for valid signature', () {
        const payload =
            '{"type":"payment.completed","data":{"reference":"PAY-123"}}';
        final signature = sign(payload, secret);
        expect(webhooks.verify(payload, signature), isTrue);
      });

      test('returns false for invalid signature', () {
        const payload = '{"type":"payment.completed"}';
        final signature = sign(payload, 'wrong-secret');
        expect(webhooks.verify(payload, signature), isFalse);
      });

      test('handles signature without sha256= prefix', () {
        const payload = '{"type":"payment.completed"}';
        final digest =
            Hmac(sha256, utf8.encode(secret)).convert(utf8.encode(payload));
        expect(webhooks.verify(payload, digest.toString()), isTrue);
      });

      test('throws if no secret available', () {
        final noSecret = Webhooks();
        expect(
          () => noSecret.verify('payload', 'sig'),
          throwsA(isA<MalipopayException>()),
        );
      });

      test('accepts secret as method parameter', () {
        final noSecret = Webhooks();
        const payload = '{"type":"test"}';
        final signature = sign(payload, secret);
        expect(noSecret.verify(payload, signature, secret: secret), isTrue);
      });
    });

    group('the messages Malipopay sends', () {
      // Field by field as the server writes them, with made-up values.
      final messages = {
        for (final line in File('test/fixtures/webhooks.jsonl')
            .readAsLinesSync()
            .where((l) => l.isNotEmpty))
          (jsonDecode(line) as Map<String, dynamic>)['event'] as String: line,
      };
      final confirmed = messages['payment.confirmed']!;

      test('cover payments and payouts', () {
        expect(messages.keys, {
          WebhookEventType.paymentConfirmed,
          WebhookEventType.paymentFailed,
          WebhookEventType.paymentRefunded,
          WebhookEventType.payoutApproved,
          WebhookEventType.payoutConfirmed,
          WebhookEventType.payoutFailed,
        });
      });

      messages.forEach((name, body) {
        test('$name is read', () {
          final json = jsonDecode(body) as Map<String, dynamic>;
          final event = webhooks.constructEvent(body, sign(body, secret));
          expect(event.event, name);
          expect(event.type, json['type']);
          expect(event.reference, json['reference']);
          expect(event.customerReference, json['customerReference']);
          expect(event.status, json['status']);
          expect(event.amount, json['amount']);
          expect(event.message, json['message']);
          expect(event.code, json['code']);
          expect(event.timestamp, json['timestamp']);
          expect(event.payload, json);
        });
      });

      test('a changed body and a wrong secret are refused', () {
        final signature = sign(confirmed, secret);
        final changed = confirmed.replaceFirst('45000', '99000');
        expect(changed, isNot(confirmed));
        for (final call in [
          () => webhooks.constructEvent(changed, signature),
          () => webhooks.constructEvent(confirmed, sign(confirmed, 'other')),
          () => webhooks.constructEvent(confirmed, ''),
        ]) {
          expect(call, throwsA(isA<MalipopayException>()));
        }
      });

      test('an event the SDK does not know reaches your code', () {
        final body = confirmed.replaceFirst('payment.confirmed', 'loan.new');
        final event = webhooks.constructEvent(body, sign(body, secret));
        expect(event.event, 'loan.new');
        expect(event.payload['amount'], 45000);
      });

      test('a message with few fields is not an error', () {
        const body = '{"event":"sms.delivered"}';
        final event = webhooks.constructEvent(body, sign(body, secret));
        expect(event.reference, isNull);
        expect(event.amount, isNull);
      });

      test('a signed body that is not a message is refused', () {
        for (final body in ['not json', '[]', '{}']) {
          expect(() => webhooks.constructEvent(body, sign(body, secret)),
              throwsA(isA<MalipopayException>()));
        }
      });
    });

    group('sign (static)', () {
      test('produces a valid signature', () {
        const payload = '{"test":true}';
        final sig = Webhooks.sign(payload, secret);
        expect(sig, startsWith('sha256='));
        expect(webhooks.verify(payload, sig), isTrue);
      });
    });
  });
}

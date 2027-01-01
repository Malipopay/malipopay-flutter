import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'exceptions.dart';

/// One message from Malipopay.
class WebhookEvent {
  /// Reads a message. Every field is at the top level.
  WebhookEvent.fromJson(this.payload)
      : event = payload['event'] as String,
        type = payload['type'] as String?,
        reference = payload['reference'] as String?,
        customerReference = payload['customerReference'] as String?,
        status = payload['status'] as String?,
        amount = payload['amount'] as num?,
        message = payload['message'] as String?,
        code = payload['code'] as int?,
        timestamp = payload['timestamp'] as String?;

  /// What happened, such as `payment.confirmed`. See [WebhookEventType]. A name
  /// this version does not know is handed to you as it came.
  final String event;

  /// The kind of payment, such as CHARGE or PAYOUT. What happened is in [event].
  final String? type;

  /// Malipopay's reference for the payment.
  final String? reference;

  /// Your own reference, when you sent one.
  final String? customerReference;

  /// The payment's status, such as SUCCESSFUL, PARTIAL, FAILED or REFUNDED.
  final String? status;

  /// What was paid, sent or refunded. 0 when nothing was.
  final num? amount;

  /// One sentence you can show to a person.
  final String? message;

  /// The outcome as a number, the same for every network.
  final int? code;

  /// When the message was made: yyyymmddHHMMss.
  final String? timestamp;

  /// The whole message, with the fields that have no name here, such as
  /// `customer`, `channel` and `invoice`.
  final Map<String, dynamic> payload;
}

/// The events Malipopay sends, for [WebhookEvent.event].
abstract class WebhookEventType {
  /// Money arrived. `status` is SUCCESSFUL or PAID, or PARTIAL for a part of it.
  static const paymentConfirmed = 'payment.confirmed';

  /// A collection failed, was rejected, was cancelled or expired.
  static const paymentFailed = 'payment.failed';

  /// A collection was refunded or reversed.
  static const paymentRefunded = 'payment.refunded';

  /// A payout was approved. The money has not arrived yet.
  static const payoutApproved = 'payout.approved';

  /// A payout arrived.
  static const payoutConfirmed = 'payout.confirmed';

  /// A payout failed.
  static const payoutFailed = 'payout.failed';

  /// You added money to your own wallet at a bank.
  static const depositReceived = 'deposit.received';

  /// An invoice was created.
  static const invoiceCreated = 'invoice.created';

  /// An invoice was changed.
  static const invoiceUpdated = 'invoice.updated';

  /// An invoice was paid.
  static const invoicePaid = 'invoice.paid';

  /// An invoice was cancelled.
  static const invoiceCancelled = 'invoice.cancelled';

  /// An SMS was delivered.
  static const smsDelivered = 'sms.delivered';

  /// An SMS was not delivered.
  static const smsFailed = 'sms.failed';
}

/// Webhook signature verification and event parsing.
class Webhooks {
  /// Creates a new [Webhooks] instance.
  Webhooks({this.secret});

  /// Secret used for signature verification. May be overridden per-call.
  final String? secret;

  /// Verify an HMAC-SHA256 webhook signature.
  ///
  /// Returns `true` if the [signature] matches the expected HMAC of [payload].
  bool verify(String payload, String signature, {String? secret}) {
    final key = secret ?? this.secret;
    if (key == null) {
      throw MalipopayException(
          'Webhook secret is required. Pass it to the Webhooks constructor or to verify().');
    }

    final expected =
        Hmac(sha256, utf8.encode(key)).convert(utf8.encode(payload)).toString();

    final sig =
        signature.startsWith('sha256=') ? signature.substring(7) : signature;

    return _timingSafeEqual(expected, sig);
  }

  /// Verify and parse a webhook payload into a [WebhookEvent].
  ///
  /// Throws [MalipopayException] if the signature is invalid or the payload is malformed.
  WebhookEvent constructEvent(String payload, String signature,
      {String? secret}) {
    if (!verify(payload, signature, secret: secret)) {
      throw MalipopayException('Webhook signature verification failed');
    }

    try {
      final decoded = jsonDecode(payload) as Map<String, dynamic>;
      return WebhookEvent.fromJson(decoded);
    } catch (e) {
      throw MalipopayException('Invalid webhook payload: $e');
    }
  }

  /// Static helper to sign a payload with a secret.
  static String sign(String payload, String secret) {
    final digest =
        Hmac(sha256, utf8.encode(secret)).convert(utf8.encode(payload));
    return 'sha256=$digest';
  }

  bool _timingSafeEqual(String a, String b) {
    if (a.length != b.length) return false;
    var result = 0;
    for (var i = 0; i < a.length; i++) {
      result |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return result == 0;
  }
}

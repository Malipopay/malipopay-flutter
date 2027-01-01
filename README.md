# Malipopay Dart/Flutter SDK

Official Dart/Flutter SDK for the [Malipopay](https://malipopay.co.tz) payment platform. Accept payments via Mobile Money (M-Pesa, Airtel Money, Mixx/YAS, Halopesa, T-Pesa), Bank Transfer (CRDB, NMB), USSD, and Card (Visa, Mastercard) in Tanzania.

## Installation

```bash
flutter pub add malipopay
```

Or add to `pubspec.yaml`:

```yaml
dependencies:
  malipopay: ^1.2.0
```

## Quick Start

```dart
import 'package:malipopay/malipopay.dart';

Future<void> main() async {
  final client = Malipopay('your-api-key');

  final payment = await client.payments.collect({
    'description': 'Order #1234',
    'amount': 10000,
    'phoneNumber': '255712345678',
  });

  print('Reference: ${payment['reference']}');
}
```

## Configuration

```dart
final client = Malipopay(
  'your-api-key',
  environment: MalipopayEnvironment.uat, // .production or .uat
  retries: 2, // how often a read is repeated after an error
  webhookSecret: 'whsec_...', // for webhook verification
);
```

- **A payment is sent once**, whatever you set in `retries`. So is every other call that creates, sends or changes something. Only reads (`list`, `get`, `search`, `verify`) are repeated.
- A read waits 30 seconds for an answer, and everything else 65. Malipopay itself gives up after 60 seconds and says so with a `504`. A `timeout` you set applies to every call. Do not go under 65 seconds on the client you use for payments.

## Usage

### Payments

```dart
// Collect via mobile money
final payment = await client.payments.collect({
  'description': 'Order #1234',
  'amount': 10000,
  'phoneNumber': '255712345678',
  'reference': 'ORDER-1234', // your own, so you can find the payment again
});

// Verify payment
final status = await client.payments.verify('PAY-abc123');

// Create payment link
final link = await client.payments.createLink({
  'amount': 25000,
  'phoneNumber': '255712345678',
});

// A list for January, page 2
final january = await client.payments.list(params: {
  'dateFrom': '2027-01-01',
  'dateTo': '2027-01-31',
  'page': 2,
  'limit': 20,
});
```

A payment that is paid has the status `SUCCESSFUL` or `PAID`.

#### When a payment gets no clear answer

**A timeout or a `504` on a payment means "not known".** It does not cancel the payment, and the customer may still get the prompt and pay. Look for your own reference, and do not send the payment again:

```dart
try {
  await client.payments.collect(order);
} on ConnectionException {
  final found = await client.payments
      .search({'customerReference': order['reference']});
  // A payment is there (found['docs'] is not empty): follow its status.
  // Nothing yet: look again in a few minutes.
}
```

A `504` arrives as an `ApiException`. Treat it the same way.

Your `reference` is a label. Two payments with the same one are two payments.

### Customers

```dart
// The name the network has for a number
final customer = await client.customers.verify('255712345678');

// A customer you have
final known = await client.customers.getByPhone('255712345678');
```

A customer is saved by itself when you collect from a number or make an invoice for one.

### Invoices

```dart
final invoice = await client.invoices.create({
  'type': 'INVOICE',
  'customer': {
    'firstname': 'John',
    'lastname': 'Doe',
    'phoneNumber': '255712345678',
  },
  'items': [
    {
      'name': 'Web development',
      'description': 'Web development',
      'quantity': 1,
      'unit_price': 500000,
      'tax_code': 1,
    },
  ],
  'due_date': '2027-05-01',
});
```

The names are written with `_`: `unit_price`, not `unitPrice`. `tax_code` is the tax class: 1 to 5, for A to E. The server works out the totals and the tax.

### Calls that need a signed-in user

These calls work with `Malipopay.session(...)`, for someone signed in to your business. They need a dashboard sign-in and are not open to API keys yet: with a key, the server answers with an error.

| Call | What it does |
| --- | --- |
| `payments.disburse` | Send money out |
| `payments.approve` | Approve a payout |
| `payments.confirmApproval` | Confirm an approval with its code |
| `payments.dashboard` | Totals for the dashboard |
| `customers.create` | Add a customer |
| `customers.list` | List your customers |
| `customers.search` | Search your customers |
| `invoices.update` | Change an invoice |
| `invoices.approveDraft` | Turn a draft into an invoice |
| `invoices.nextInvoiceNo` | The next invoice number |
| `invoices.dashboard` | Invoice totals |
| `products.create` | Add a product |
| `products.update` | Change a product |
| `transactions.list` | List transactions |
| `transactions.get` | One transaction |
| `transactions.search` | Search transactions |
| `transactions.paginate` | Transactions of a period |
| `account.transactions` | Account transactions |
| `account.searchTransactions` | Search account transactions |
| `account.getTransaction` | One account transaction |

### SMS

```dart
await client.sms.send({
  'sender': 'MALIPOPAY',
  'phoneNumber': '255712345678',
  'message': 'Your payment was received!',
});

await client.sms.sendBulk({
  'sender': 'MALIPOPAY',
  'phoneNumber': ['255712345678', '255713456789'],
  'message': 'Special offer!',
});
```

### Reference Data

```dart
final banks = await client.references.banks();
final currencies = await client.references.currencies();
final countries = await client.references.countries();
```

## Webhook Handling

Webhooks arrive at your server, not in the app. The signature is in the `X-Malipopay-Signature` header. Check it against the body exactly as it came, before you decode it.

```dart
final webhooks = Webhooks(secret: 'whsec_your_secret');

final event = webhooks.constructEvent(rawBody, signatureHeader);

switch (event.event) {
  case WebhookEventType.paymentConfirmed:
    // Also comes for a part payment. orderTotal is yours: what the order
    // costs in your own records.
    final total = orderTotal(event.customerReference);
    final paid = event.status == 'SUCCESSFUL' || event.status == 'PAID';
    if (paid && total != null && (event.amount ?? 0) >= total) {
      print('Paid in full: ${event.reference}, ${event.amount}');
    } else {
      print('Not paid in full: '
          '${event.reference}, ${event.amount}, ${event.status}');
    }
  case WebhookEventType.paymentFailed:
    print('Not paid: ${event.reference}. ${event.message}');
  default:
    print('Other event: ${event.event}');
}
```

| Event | When |
| --- | --- |
| `payment.confirmed` | Money arrived. `status` is `SUCCESSFUL` or `PAID`, or `PARTIAL` when only part of the amount has arrived |
| `payment.failed` | A collection failed, was rejected, was cancelled or expired |
| `payment.refunded` | A collection was refunded or reversed, in whole or in part. `amount` is what went back: compare it with what was paid |
| `payout.approved` | A payout was approved. The money has not arrived yet |
| `payout.confirmed` | A payout arrived |
| `payout.failed` | A payout failed |
| `deposit.received` | You added money to your own wallet at a bank. It belongs to no order |
| `invoice.created`, `invoice.updated`, `invoice.paid`, `invoice.cancelled` | An invoice changed. The details are in `invoice` |
| `sms.delivered`, `sms.failed` | An SMS was delivered, or was not |

Nothing is sent while a payment is still waiting or being processed.

**Check `status` and `amount` before you hand over anything.** `payment.confirmed` also comes when only part of the amount has arrived. `amount` is everything that has come in through Malipopay so far, not only the last part. Compare it with the price in your own records, never with a price from the message. If you also took cash for the order, it is not in `amount`: look at that order yourself.

**When you change the webhook secret**, the old and the new secret can work side by side for a time. Every message then carries two signatures: `X-Malipopay-Signature`, made with the old secret, and `X-Malipopay-Signature-New`, made with the new one. After that time there is only `X-Malipopay-Signature`, made with the new secret. To change over without losing a message, check the first header with the secret you have now. If it does not fit and the second header is there, check that one with the same secret. Refuse the message when neither fits.

Every field of the message is in `event.payload`. New events may be added. They reach your code with their name in `event.event`, also when this version does not know them.

Malipopay waits 30 seconds for a `2xx` answer. Without one, it sends the same message again, up to 5 times in all: after 1 minute, 5 minutes, 15 minutes and 1 hour.

The same message can arrive more than once. Look at what you already stored before you act. Use `reference`, `event` and `amount` together: one payment can be paid in parts, or confirmed and refunded later, and every message carries the same reference.

**Two copies can arrive at the same moment.** Then both find nothing stored. Take a lock on the `reference` while you handle a message, or write a unique key of `reference`, `event` and `amount` in the same database transaction as the change to the order.

**An old message can arrive late.** When a message comes again, it keeps the `timestamp` it was first made with, and that can be more than an hour ago. Store the `timestamp` of the last message you handled for each `reference`, and do not change the order for an older one. Otherwise a late `payment.confirmed` makes a refunded payment look paid.

## Error Handling

```dart
try {
  await client.payments.collect({...});
} on AuthenticationException catch (e) {
  print('Invalid API key: ${e.message}');
} on ValidationException catch (e) {
  print('Validation failed: ${e.fields}');
} on RateLimitException catch (e) {
  print('Rate limited, retry after ${e.retryAfter}s');
} on MalipopayException catch (e) {
  print('Error: ${e.message}');
}
```

## Requirements

- Dart SDK ^3.0.0
- Flutter (if using in a Flutter app)
- Malipopay API key ([get one here](https://app.malipopay.co.tz))

## License

MIT

---

## See Also

| SDK | Install |
|-----|---------|
| [Node.js](https://github.com/Malipopay/malipopay-node) | `npm install malipopay` |
| [Python](https://github.com/Malipopay/malipopay-python) | `pip install malipopay` |
| [PHP](https://github.com/Malipopay/malipopay-php) | `composer require malipopay/malipopay-php` |
| [Java](https://github.com/Malipopay/malipopay-java) | Maven / Gradle |
| [.NET](https://github.com/Malipopay/malipopay-dotnet) | `dotnet add package Malipopay` |
| [Ruby](https://github.com/Malipopay/malipopay-ruby) | `gem install malipopay` |
| [Flutter/Dart](https://github.com/Malipopay/malipopay-flutter) | `flutter pub add malipopay` |

[API Reference](https://developers.malipopay.co.tz) | [OpenAPI Spec](https://github.com/Malipopay/malipopay-openapi)

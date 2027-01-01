import 'dart:convert';
import 'dart:io';

import 'package:malipopay/malipopay.dart';

/// Stands in for your own records: what each order costs.
const orders = {'ORDER-1001': 45000};

/// True when the whole order is paid.
bool paidInFull(WebhookEvent event) {
  final total = orders[event.customerReference];
  final paid = event.status == 'SUCCESSFUL' || event.status == 'PAID';
  return paid && total != null && (event.amount ?? 0) >= total;
}

Future<void> main() async {
  final webhooks = Webhooks(secret: 'whsec_your_webhook_secret');

  final server = await HttpServer.bind(InternetAddress.anyIPv4, 3000);
  print('Webhook server listening on port 3000');

  await for (final request in server) {
    if (request.method == 'POST' && request.uri.path == '/webhooks/malipopay') {
      try {
        final rawBody = await utf8.decoder.bind(request).join();
        final signature = request.headers.value('x-malipopay-signature') ?? '';

        final event = webhooks.constructEvent(rawBody, signature);

        switch (event.event) {
          case WebhookEventType.paymentConfirmed:
            // Also comes when only part of the amount has arrived.
            print(paidInFull(event)
                ? 'Paid in full: ${event.reference}, ${event.amount}'
                : 'Not paid in full: '
                    '${event.reference}, ${event.amount}, ${event.status}');
          case WebhookEventType.paymentFailed:
            print('Not paid: ${event.reference}. ${event.message}');
          case WebhookEventType.payoutConfirmed:
            print('Payout arrived: ${event.reference}');
          default:
            print('Other event: ${event.event}');
        }

        request.response.statusCode = 200;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'received': true}));
        await request.response.close();
      } catch (e) {
        print('Webhook error: $e');
        request.response.statusCode = 400;
        request.response.write(jsonEncode({'error': e.toString()}));
        await request.response.close();
      }
    } else {
      request.response.statusCode = 404;
      await request.response.close();
    }
  }
}

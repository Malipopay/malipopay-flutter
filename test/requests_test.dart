import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:malipopay/malipopay.dart';
import 'package:test/test.dart';

/// Runs [body] with a clock that does not wait, and returns every wait of a
/// second or more that it asked for.
Future<List<Duration>> waits(Future<void> Function() body) async {
  final asked = <Duration>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer: (self, parent, zone, duration, run) {
        if (duration.inSeconds < 1) {
          return parent.createTimer(zone, duration, run);
        }
        asked.add(duration);
        return parent.createTimer(zone, Duration.zero, run);
      },
    ),
  );
  return asked;
}

void main() {
  late List<http.Request> sent;

  Malipopay client(
    Future<http.Response> Function() answer, {
    Duration? timeout,
    int retries = 2,
  }) {
    sent = [];
    final transport = MockClient((request) {
      sent.add(request);
      return answer();
    });
    return timeout == null
        ? Malipopay('k', retries: retries, httpClient: transport)
        : Malipopay('k',
            retries: retries, timeout: timeout, httpClient: transport);
  }

  Future<http.Response> ok() async => http.Response('{"data":{}}', 200);
  Future<http.Response> broken() async => http.Response('{}', 503);
  Future<http.Response> silent() => Completer<http.Response>().future;

  /// Everything that creates, sends or changes something.
  final changes = <String, Future<dynamic> Function(Malipopay)>{
    'payments.retry': (c) => c.payments.retry('ML00001'),
    'payments.collect': (c) => c.payments.collect({'amount': 1000}),
    'payments.disburse': (c) => c.payments.disburse({'amount': 1000}),
    'payments.createLink': (c) => c.payments.createLink({'amount': 1000}),
    'invoices.update': (c) => c.invoices.update('1', {'taxRate': 18}),
    'products.update': (c) => c.products.update({'name': 'Tea'}),
    'sms.send': (c) => c.sms.send({'message': 'Hello'}),
  };

  final reads = <String, Future<dynamic> Function(Malipopay)>{
    'payments.verify': (c) => c.payments.verify('ML00001'),
    'payments.list': (c) => c.payments.list(),
    'sms.list': (c) => c.sms.list(),
  };

  group('sent once, whatever `retries` says', () {
    changes.forEach((name, call) {
      test('$name after an error', () async {
        await waits(() => expectLater(call(client(broken, retries: 5)),
            throwsA(isA<MalipopayException>())));
        expect(sent, hasLength(1));
      });

      test('$name after no answer, and it waits 65 seconds', () async {
        final asked = await waits(() => expectLater(
            call(client(silent, retries: 5)),
            throwsA(isA<ConnectionException>())));
        expect(sent, hasLength(1));
        expect(asked, [const Duration(seconds: 65)]);
      });
    });
  });

  group('repeated', () {
    reads.forEach((name, call) {
      test('$name, and it waits 30 seconds each time', () async {
        final asked = await waits(() => expectLater(
            call(client(silent)), throwsA(isA<ConnectionException>())));
        expect(sent, hasLength(3));
        expect(asked.where((d) => d.inSeconds >= 20),
            List.filled(3, const Duration(seconds: 30)));
      });
    });
  });

  test('a timeout you set applies to every call', () async {
    for (final call in [changes['payments.collect']!, reads['sms.list']!]) {
      final asked = await waits(() => expectLater(
          call(
              client(silent, timeout: const Duration(seconds: 90), retries: 0)),
          throwsA(isA<ConnectionException>())));
      expect(asked, [const Duration(seconds: 90)]);
    }
  });

  test('a payment without an answer is not called failed', () async {
    Future<String> message(Future<dynamic> Function(Malipopay) call,
        Future<http.Response> Function() answer) async {
      late String text;
      await waits(() async {
        try {
          await call(client(answer));
        } on ConnectionException catch (e) {
          text = e.message;
        }
      });
      return text;
    }

    Future<http.Response> cut() async => throw http.ClientException('closed');
    const advice =
        'The payment may exist: check its status by reference before trying again.';
    for (final answer in [silent, cut]) {
      expect(await message(changes['payments.collect']!, answer),
          endsWith(advice));
      expect(
          await message(changes['payments.retry']!, answer), endsWith(advice));
      expect(await message(changes['sms.send']!, answer),
          endsWith('check before trying again.'));
      expect(await message(reads['payments.verify']!, answer),
          isNot(contains('trying again')));
    }
  });

  test('the SMS calls go to the address the server has', () async {
    final c = client(ok);
    await c.sms.send({});
    await c.sms.sendBulk({});
    await c.sms.schedule({});
    await c.sms.list();
    await c.sms.get('1');
    await c.sms.search({'reference': 'A'});
    expect(sent.map((r) => '${r.method} ${r.url.path}'), [
      'POST /api/v1/sms',
      'POST /api/v1/sms/bulk',
      'POST /api/v1/sms/schedule',
      'GET /api/v1/sms',
      'GET /api/v1/sms/1',
      'GET /api/v1/sms/search',
    ]);
  });

  test('the SMS calls of a signed-in user still carry the slug', () async {
    final headers = <Map<String, String>>[];
    final c = Malipopay.session(
      SessionAuth(
          token: () async => 'jwt',
          projectId: () => 'id',
          projectSlug: () => 'duka'),
      httpClient: MockClient((r) async {
        headers.add(r.headers);
        return http.Response('{}', 200);
      }),
    );
    await c.sms.send({});
    await c.payments.list();
    expect(headers.map((h) => h['project']), ['duka', 'id']);
  });

  test('dates go out under the names the server reads', () async {
    final c = client(ok);
    const old = {'from': '2027-01-01', 'to': '2027-01-31', 'status': 'PAID'};
    const now = {'dateFrom': '2027-01-01', 'dateTo': '2027-01-31'};
    for (final params in [old, now]) {
      await c.payments.list(params: params);
      await c.payments.search(params);
      await c.customers.list(params: params);
      await c.customers.search(params);
      await c.transactions.paginate(params: params);
    }
    for (final r in sent) {
      expect(r.url.queryParameters, containsPair('dateFrom', '2027-01-01'));
      expect(r.url.queryParameters, containsPair('dateTo', '2027-01-31'));
      expect(r.url.queryParameters.keys, isNot(contains('from')));
    }
  });

  test('from and to of the SMS list are people, not dates', () async {
    await client(ok).sms.list(params: {'from': 'DUKA', 'to': '255700000001'});
    expect(sent.single.url.queryParameters,
        {'from': 'DUKA', 'to': '255700000001'});
  });

  test('page 2 is page 2', () async {
    final c = client(ok);
    const params = {'page': 3, 'limit': 20};
    await c.payments.list(params: params);
    await c.payments.search(params);
    await c.customers.list(params: params);
    await c.customers.search(params);
    await c.invoices.list(params: params);
    await c.products.list(params: params);
    await c.transactions.search(params);
    await c.sms.list(params: params);
    await c.sms.search(params);
    expect(sent.map((r) => r.url.queryParameters['skip']).toSet(), {'40'});

    await c.payments.list(params: {'page': 2});
    expect(sent.last.url.queryParameters['skip'], '10');
    await c.payments.list(params: {'page': 2, 'skip': 5});
    expect(sent.last.url.queryParameters['skip'], '5');
    await c.payments.list(params: {'page': 1});
    expect(sent.last.url.queryParameters.keys, isNot(contains('skip')));
    // This one reads `page` itself.
    await c.transactions.paginate(params: params);
    expect(sent.last.url.queryParameters.keys, isNot(contains('skip')));
  });

  test('tariffs takes what the server asks for', () async {
    await client(ok).transactions.tariffs(params: {
      'amount': 1000,
      'provider': 'Vodacom',
      'category': 'COLLECTION',
      'network': 'on-net',
    });
    expect(sent.single.url.queryParameters['provider'], 'Vodacom');
    expect(jsonEncode(sent.single.body), '""');
  });
}

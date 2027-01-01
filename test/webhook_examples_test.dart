// The two webhook examples, run on real messages. An order counts as paid only
// when the status says so and the amount covers it.
import 'dart:convert';
import 'dart:io';

import 'package:malipopay/malipopay.dart';
import 'package:test/test.dart';

const secret = 'whsec_your_secret';

void main() {
  final paid =
      jsonDecode(File('test/fixtures/webhooks.jsonl').readAsLinesSync().first)
          as Map<String, dynamic>;
  final whole = [
    <String, Object?>{},
    {'status': 'PAID'},
    {'amount': 50000},
  ];
  final less = [
    {'status': 'PARTIAL', 'amount': 20000},
    {'status': 'PARTIAL'},
    {'amount': 44999},
    {'customerReference': null},
    {'customerReference': 'ORDER-9999'},
  ];
  final packages = File('.dart_tool/package_config.json').absolute.path;
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('malipopay'));
  tearDown(() => folder.deleteSync(recursive: true));

  String write(String code) {
    final file = File('${folder.path}/example.dart');
    file.writeAsStringSync(
        code.replaceAll('whsec_your_webhook_secret', secret));
    return file.path;
  }

  void check(List<String> said) {
    expect(said, hasLength(whole.length + less.length));
    for (final line in said.take(whole.length)) {
      expect(line, startsWith('Paid in full: ML00001'));
    }
    for (final line in said.skip(whole.length)) {
      expect(line, startsWith('Not paid in full: ML00001'));
    }
  }

  final bodies = [
    for (final fields in [...whole, ...less]) jsonEncode({...paid, ...fields})
  ];

  test('the README takes only a whole payment as paid', () async {
    final example = RegExp(r'```dart\n(.*?)```', dotAll: true)
        .allMatches(File('README.md').readAsStringSync())
        .map((block) => block.group(1)!)
        .singleWhere((code) => code.contains('constructEvent('));
    final file = write('''
import 'dart:convert';
import 'package:malipopay/malipopay.dart';
int? orderTotal(String? order) => order == 'ORDER-1001' ? 45000 : null;
void main(List<String> messages) {
  for (final message in messages) {
    final rawBody = utf8.decode(base64.decode(message));
    final signatureHeader = Webhooks.sign(rawBody, '$secret');
    $example
  }
}
''');
    final run = await Process.run(Platform.resolvedExecutable, [
      '--packages=$packages',
      file,
      for (final body in bodies) base64.encode(utf8.encode(body)),
    ]);
    expect(run.exitCode, 0, reason: '${run.stderr}');
    check(const LineSplitter().convert('${run.stdout}'.trim()));
  });

  test('the example server takes only a whole payment as paid', () async {
    final code = File('example/webhook_handler.dart')
        .readAsStringSync()
        .replaceFirst('anyIPv4, 3000', 'loopbackIPv4, 0')
        .replaceFirst('port 3000', r'port ${server.port}');
    final server = await Process.start(
        Platform.resolvedExecutable, ['--packages=$packages', write(code)]);
    addTearDown(server.kill);
    final said = <String>[];
    final client = HttpClient();
    addTearDown(client.close);

    Future<int> send(int port, String body, String signature) async {
      final request =
          await client.post('127.0.0.1', port, '/webhooks/malipopay');
      request.headers.set('X-Malipopay-Signature', signature);
      request.write(body);
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    var done = false;
    await for (final line in server.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())) {
      if (line.contains('listening on port')) {
        final port = int.parse(line.split(' ').last);
        for (final body in bodies) {
          expect(await send(port, body, Webhooks.sign(body, secret)), 200);
        }
        final body = bodies.first;
        expect(await send(port, '$body ', Webhooks.sign(body, secret)), 400);
        continue;
      }
      if (line.startsWith('Webhook error')) done = true;
      if (done) break;
      said.add(line);
    }
    check(said);
  });
}

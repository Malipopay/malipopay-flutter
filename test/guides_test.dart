// The guides show only calls an API key may make, with fields the server reads.
// The other calls say in their own comment that a key cannot use them.
import 'dart:io';

import 'package:test/test.dart';

const closed = {
  'payments': ['disburse', 'approve', 'confirmApproval', 'dashboard'],
  'customers': ['create', 'list', 'search'],
  'invoices': ['update', 'approveDraft', 'nextInvoiceNo', 'dashboard'],
  'products': ['create', 'update'],
  'transactions': ['list', 'get', 'search', 'paginate'],
  'account': ['transactions', 'searchTransactions', 'getTransaction'],
};
final notRead = RegExp(
    r'\b(unitPrice|dueDate|taxRate|invoiceId|customerId|customerName|customer_name|callbackUrl|callback_url|redirectUrl|bankCode|MOBILE_MONEY|expiresIn|paymentUrl)\b');

void main() {
  final files = [
    File('README.md'),
    ...Directory('example').listSync().whereType<File>(),
  ];
  for (final file in files) {
    test('${file.path} shows only what an API key can do', () {
      final text = file.readAsStringSync();
      final blocks = file.path.endsWith('.md')
          ? RegExp(r'```\w+\n(.*?)```', dotAll: true)
              .allMatches(text)
              .map((block) => block[1]!)
          : [text];
      for (final block in blocks) {
        closed.forEach((resource, methods) => expect(
            block, isNot(matches('\\.$resource\\.(${methods.join('|')})\\('))));
        expect(block, isNot(matches(notRead)));
        if (block.contains('.collect(')) {
          expect(block, isNot(matches(r'\bprovider\b')));
        }
      }
    });
  }

  closed.forEach((resource, methods) {
    for (final method in methods) {
      test('$resource.$method says that it needs a dashboard sign-in', () {
        final source =
            File('lib/src/resources/$resource.dart').readAsStringSync();
        final before =
            source.substring(0, source.indexOf('Future<dynamic> $method('));
        expect(before.substring(before.lastIndexOf('\n\n')),
            contains('not open to API keys yet'));
      });
    }
  });
}

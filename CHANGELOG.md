## 1.2.0

### Changed

- **`payments.retry` is sent once.** It asks the customer to pay again, and it was repeated after an error like a read. The same goes for `invoices.update` and `products.update`. Only reads are repeated now.
- **A payment waits 65 seconds for an answer, and a read 30.** Malipopay gives up after 60 seconds, so 30 was too short to hear what happened to a payment. A `timeout` you set yourself still applies to every call.
- When a payment call gets no answer, the error says that the payment may exist and that you should check its status by reference before trying again. It is still a `ConnectionException`.

### Correction to 1.1.0

- The entry for 1.1.0 says that a POST is repeated when you send a `reference`, and that Malipopay uses it to recognise a repeat. **Both are wrong.** Version 1.1.0 never repeated a POST, and your `reference` is a label. Two payments with the same one are two payments, so do not send a payment again because you gave it a reference.

### Fixed

- **Webhooks: the event's name is in `event`, and every field is at the top level.** `WebhookEvent` read a message that Malipopay never sent, with the name in `type`, the details in `data`, and names such as `payment.completed`. Code written with it never saw a payment. Use `event.event`, `event.reference`, `event.amount` and `event.status`, and `event.payload` for the whole message. `data` is gone. `type` now holds the kind of payment, such as `CHARGE`.
- `WebhookEventType` has the names Malipopay sends. `paymentCompleted`, `paymentInitiated`, `paymentReversed`, `collectionCompleted`, `collectionFailed`, `disbursementCompleted`, `disbursementFailed` and `invoiceOverdue` are gone: no message ever had them. An event this version does not know reaches your code too. The signature check has not changed.
- **The SMS calls work.** They went to an address the server does not have, so every one of them failed.
- **`page` works.** The server starts a list at a row number and does not look at `page`, so page 2 was page 1 again. The SDK now works out the row.
- Payment and customer lists and `transactions.paginate` accept `from` and `to` for dates, and send the `dateFrom` and `dateTo` that the server reads. It ignored the short names, so such a list held every date.
- `transactions.tariffs` takes the `amount`, `provider`, `category` and `network` that the server asks for. Without them it always failed.

### Guides

- **Invoices: the guides and examples now use the names the server reads.** They said `unitPrice`, `dueDate`, `taxRate`, a customer id and `invoiceId`. The server does not read those, so it refuses an invoice made from the old guide. Use `unit_price`, `tax_code`, `due_date` and a `customer` with a phone number, and `invoice_no` to record a payment. Look for the old names in your code.
- **Calls that an API key cannot make yet are marked.** Sending money out, approvals, lists of customers and transactions, and a few more need `Malipopay.session`. With a key, the server answers with an error. They are listed in the [README](README.md#calls-that-need-a-signed-in-user) and in each call's own comment.
- **Check the status and the amount before you hand over anything.** `payment.confirmed` also comes when only part of the amount has arrived. The README and the example now do both checks, and compare with the price in your own records. Look for this in your code.
- The README says which header carries which signature while you change the webhook secret.

### Not working yet

- `account.searchTransactions` and `account.searchReconciliation`. Use `transactions.search` and `account.getReconciliation`.

## 1.1.0

### Added

- **Dashboard and mobile authentication.** `Malipopay.session(SessionAuth(...))`
  authenticates as a signed-in user acting on a project, sending
  `Authorization: Bearer` plus a `project` header. The token and project are
  read through callbacks on every request, so refreshing a token or switching
  business needs no new client. `Malipopay(apiKey)` is unchanged.
- `onUnauthorized`, called on any 401 before the exception is thrown, for apps
  that need to refresh or sign the user out.
- `MalipopayEnvironment.staging`.
- `MalipopayHttpClient` is exported, so the public resource classes can
  actually be constructed outside the package.

### Fixed

- **POST is no longer retried blindly.** A `/payment/collection` or
  `/payment/disbursement` that timed out may already have moved money, and the
  response cannot say which side of the wire failed. POST is retried only when
  the caller supplied a `reference`, which is the backend's idempotency key.
  GET, PUT and DELETE are unchanged.
- HTTP 400 now raises `ValidationException` rather than a generic
  `ApiException`. Central-api returns 400 for most validation failures.
- `ValidationException.fields` is populated from the response, accepting both
  `{"field": "reason"}` and `{"field": ["reason"]}`.
- Error messages prefer the response's `details` over `message`. `message`
  carries a code label, which is why failures used to read as
  `controller:x:y->error`.
- The business `code` is attached on every error, not only the default branch.
- A malformed response body raises `ApiException` instead of
  `ConnectionException`. The connection was fine.

### Tests

First HTTP coverage in the package: auth header selection per persona and per
path, retry safety, error mapping, and a conformance runner that executes the
shared `malipopay-sdk-tests` scenarios against a mock transport.

## 1.0.0

- Initial release of the Malipopay Dart/Flutter SDK.
- Resource-oriented API: payments, customers, invoices, products, transactions, account, sms, references.
- Webhook signature verification (HMAC-SHA256).
- Error hierarchy: `MalipopayException`, `AuthenticationException`, `ValidationException`, `RateLimitException`, `ApiException`, `ConnectionException`.
- Automatic retries with exponential backoff on 429/5xx.
- Production and UAT environment support.

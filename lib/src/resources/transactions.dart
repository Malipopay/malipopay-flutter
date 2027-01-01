import '../filters.dart';
import '../http_client.dart';

/// Transactions resource for querying transactions.
class Transactions {
  /// Creates a new [Transactions] resource.
  Transactions(this._http);

  final MalipopayHttpClient _http;

  /// List all transactions.
  /// Needs a dashboard sign-in, not open to API keys yet.
  /// Use it with `Malipopay.session`.
  Future<dynamic> list({Map<String, dynamic>? params}) {
    return _http.get('/api/v1/transactions', params: params);
  }

  /// Get a transaction by ID.
  /// Needs a dashboard sign-in, not open to API keys yet.
  /// Use it with `Malipopay.session`.
  Future<dynamic> get(String id) {
    return _http.get('/api/v1/transactions/${Uri.encodeComponent(id)}');
  }

  /// Search transactions.
  /// Needs a dashboard sign-in, not open to API keys yet.
  /// Use it with `Malipopay.session`.
  Future<dynamic> search(Map<String, dynamic> params) {
    return _http.get('/api/v1/transactions/search', params: withSkip(params));
  }

  /// Get paginated transactions.
  /// Needs a dashboard sign-in, not open to API keys yet.
  /// Use it with `Malipopay.session`.
  Future<dynamic> paginate({Map<String, dynamic>? params}) {
    return _http.get('/api/v1/transactions/pagination',
        params: withDates(params));
  }

  /// Get tariff information.
  ///
  /// The server needs `amount`, `provider`, `category` and `network`.
  Future<dynamic> tariffs({Map<String, dynamic>? params}) {
    return _http.get('/api/v1/transactions/tariffs', params: params);
  }
}

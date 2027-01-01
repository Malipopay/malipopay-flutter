/// A query for the server, and what the caller wrote.
typedef Params = Map<String, dynamic>;

/// The lists start at the row number in `skip` and do not look at `page`, so
/// asking for page 2 used to return page 1 again. This adds the `skip` that
/// starts the page you asked for. Not for `transactions.paginate`, which reads
/// `page` itself.
Params? withSkip(Params? params) {
  final page = _number(params?['page']) ?? 1;
  if (params == null || page <= 1 || params['skip'] != null) return params;
  return {...params, 'skip': (page - 1) * (_number(params['limit']) ?? 10)};
}

/// The server filters on `dateFrom` and `dateTo`, and ignores `from` and `to`.
/// Both are accepted here, and the one the server reads is sent.
Params? withDates(Params? params) {
  if (params == null) return null;
  return {
    ...params,
    'dateFrom': params['dateFrom'] ?? params['from'],
    'dateTo': params['dateTo'] ?? params['to'],
  }
    ..remove('from')
    ..remove('to');
}

int? _number(Object? value) => int.tryParse('$value');

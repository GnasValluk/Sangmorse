/// Parsing and serialising the `sangmorse://join` link printed as a QR code.
library;

/// Values needed to enter a LAN exam.
final class JoinLink {
  /// Creates a link.
  const JoinLink({
    required this.host,
    required this.port,
    required this.joinCode,
  });

  /// Parses a QR payload.
  ///
  /// Accepts `sangmorse://join?host=…&port=…&code=…` and the equivalent
  /// `sangmorse:join?...` form. Returns `null` for unrelated or malformed
  /// payloads so a stray QR code never breaks the join form.
  static JoinLink? parse(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'sangmorse') return null;
    final query = uri.queryParameters;
    final host = (query['host'] ?? '').trim();
    final code = (query['code'] ?? '').trim().toUpperCase();
    final port = int.tryParse((query['port'] ?? '').trim());
    if (host.isEmpty || code.isEmpty || port == null) return null;
    if (port <= 0 || port > 65535) return null;
    if (host.contains(RegExp(r'\s'))) return null;
    return JoinLink(host: host, port: port, joinCode: code);
  }

  /// LAN host or IP address.
  final String host;

  /// HTTP port.
  final int port;

  /// Six-character exam code.
  final String joinCode;

  /// Server base URI.
  Uri get baseUri => Uri(scheme: 'http', host: host, port: port);

  /// QR payload.
  Uri toUri() => Uri(
    scheme: 'sangmorse',
    host: 'join',
    queryParameters: {'host': host, 'port': '$port', 'code': joinCode},
  );

  @override
  String toString() => toUri().toString();
}

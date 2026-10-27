import 'package:postgres/postgres.dart';

/// ponytail: keeps the stores' v2-style `query(sql, substitutionValues:)`
/// calls on postgres v3. Parameters go out untyped, so Postgres infers each
/// one from the column or cast it lands in. Never pass unused keys: v3
/// rejects superfluous variables.
extension NamedQuery on Session {
  Future<Result> query(
    String sql, {
    Map<String, Object?> substitutionValues = const {},
  }) {
    if (substitutionValues.isEmpty) {
      return execute(sql);
    }
    return execute(Sql.named(sql), parameters: substitutionValues);
  }
}

Future<Connection> openPostgreSqlConnection(String connectionUri) {
  final uri = Uri.parse(connectionUri);
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'postgres' && scheme != 'postgresql') {
    throw ArgumentError(
      'Unsupported database scheme "$scheme". Use postgres:// or postgresql://',
    );
  }

  final databaseName = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
  if (databaseName.isEmpty) {
    throw ArgumentError(
      'Database name missing in connection URI: $connectionUri',
    );
  }

  final userInfo = uri.userInfo.split(':');
  final username = userInfo.isNotEmpty && userInfo.first.isNotEmpty
      ? Uri.decodeComponent(userInfo.first)
      : null;
  final password = userInfo.length > 1 && userInfo[1].isNotEmpty
      ? Uri.decodeComponent(userInfo[1])
      : null;

  final sslMode = uri.queryParameters['sslmode']?.toLowerCase();
  final useSsl =
      sslMode != null &&
      sslMode != 'disable' &&
      sslMode != 'allow' &&
      sslMode != 'prefer';

  return Connection.open(
    Endpoint(
      host: uri.host.isEmpty ? 'localhost' : uri.host,
      port: uri.hasPort ? uri.port : 5432,
      database: databaseName,
      username: username,
      password: password,
    ),
    settings: ConnectionSettings(
      sslMode: useSsl ? SslMode.require : SslMode.disable,
      timeZone: 'UTC',
    ),
  );
}

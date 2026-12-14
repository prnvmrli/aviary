import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as path;
import 'package:aviary_server/aviary_server.dart' as aviary;

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption('host', abbr: 'h', defaultsTo: '0.0.0.0')
    ..addOption('port', abbr: 'p', defaultsTo: '4000')
    ..addOption(
      'database',
      abbr: 'd',
      help: 'PostgreSQL connection URI (or set AVIARY_DATABASE_URL)',
    )
    ..addOption('proxy-origin', abbr: 'o', defaultsTo: '')
    ..addOption('web-root', defaultsTo: '')
    ..addFlag(
      'trust-proxy',
      defaultsTo: false,
      help: 'Only set behind a reverse proxy you control',
    );

  final results = parser.parse(args);
  if (results.rest.isNotEmpty) {
    print('Got unexpected arguments: "${results.rest.join(' ')}".\n\nUsage:\n');
    print(parser.usage);
    exit(1);
  }

  final dbArg = (results['database'] as String?)?.trim() ?? '';
  final dbEnv = Platform.environment['AVIARY_DATABASE_URL']?.trim() ?? '';
  final databaseUri = dbArg.isNotEmpty ? dbArg : dbEnv;
  if (databaseUri.isEmpty) {
    stderr.writeln(
      'Error: --database or AVIARY_DATABASE_URL is required.\n\n'
      'Usage:\n${parser.usage}',
    );
    exit(64);
  }

  final proxyOrigin = (results['proxy-origin'] as String).trim();
  final webRoot = (results['web-root'] as String).trim();

  // One database holds packages, users, tokens and subscriptions.
  final db = await aviary.openPostgreSqlConnection(databaseUri);

  final app = aviary.App(
    metaStore: aviary.PostgreSqlMetaStore(db),
    packageStore: aviary.FileStore(path.absolute('aviary-packages')),
    tokenStore: aviary.PostgreSqlTokenStore(db),
    proxy_origin: proxyOrigin.isEmpty ? null : Uri.parse(proxyOrigin),
    webRoot: webRoot.isEmpty ? null : path.absolute(webRoot),
    trustProxy: results['trust-proxy'] as bool,
  );

  final server = await app.serve(
    results['host'] as String,
    int.parse(results['port'] as String),
  );
  print('Serving at http://${server.address.host}:${server.port}');
}

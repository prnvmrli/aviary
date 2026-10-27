import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as path;
import 'package:unpub/unpub.dart' as unpub;

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption('host', abbr: 'h', defaultsTo: '0.0.0.0')
    ..addOption('port', abbr: 'p', defaultsTo: '4000')
    ..addOption(
      'database',
      abbr: 'd',
      defaultsTo: 'postgresql://localhost:5432/dart_pub?sslmode=disable',
    )
    ..addOption('proxy-origin', abbr: 'o', defaultsTo: '')
    ..addOption('web-root', defaultsTo: '');

  final results = parser.parse(args);
  if (results.rest.isNotEmpty) {
    print('Got unexpected arguments: "${results.rest.join(' ')}".\n\nUsage:\n');
    print(parser.usage);
    exit(1);
  }

  final proxyOrigin = (results['proxy-origin'] as String).trim();
  final webRoot = (results['web-root'] as String).trim();

  // One database holds packages, users, tokens and subscriptions.
  final db = await unpub.openPostgreSqlConnection(
    results['database'] as String,
  );

  final app = unpub.App(
    metaStore: unpub.PostgreSqlMetaStore(db),
    packageStore: unpub.FileStore(path.absolute('unpub-packages')),
    tokenStore: unpub.PostgreSqlTokenStore(db),
    proxy_origin: proxyOrigin.isEmpty ? null : Uri.parse(proxyOrigin),
    webRoot: webRoot.isEmpty ? null : path.absolute(webRoot),
  );

  final server = await app.serve(
    results['host'] as String,
    int.parse(results['port'] as String),
  );
  print('Serving at http://${server.address.host}:${server.port}');
}

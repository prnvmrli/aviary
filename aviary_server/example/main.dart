import 'package:aviary_server/aviary_server.dart' as aviary;

main(List<String> args) async {
  final db = await aviary.openPostgreSqlConnection(
    'postgresql://localhost:5432/dart_pub?sslmode=disable',
  );

  final app = aviary.App(
    metaStore: aviary.PostgreSqlMetaStore(db),
    packageStore: aviary.FileStore('./aviary-packages'),
  );

  final server = await app.serve('0.0.0.0', 4000);
  print('Serving at http://${server.address.host}:${server.port}');
}

import 'package:aviary_server/aviary_server.dart' as aviary;
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'utils.dart';

void main() {
  late Connection db;
  late aviary.PostgreSqlMetaStore metaStore;

  setUpAll(() async {
    db = await openTestDb();
    metaStore = aviary.PostgreSqlMetaStore(db);
    await metaStore.ready;
  });

  tearDownAll(() async {
    await db.query('DROP TABLE IF EXISTS package_stats, packages CASCADE');
    await db.close();
  });

  setUp(() async {
    await db.query('DELETE FROM package_stats');
    await db.query('DELETE FROM packages');
  });

  aviary.AviaryVersion makeVersion(String version) {
    return aviary.AviaryVersion(
      version,
      {'name': 'test_pkg', 'version': version, 'description': 'desc'},
      'pubspec_yaml',
      'dev@aviary.dev',
      'readme',
      'changelog',
      DateTime.now().toUtc(),
    );
  }

  test('adding a package defaults visibility to catalog', () async {
    await metaStore.addVersion('pkg_core', makeVersion('1.0.0'));

    final pkg = await metaStore.queryPackage('pkg_core');
    expect(pkg, isNotNull);
    expect(pkg!.name, 'pkg_core');
    expect(pkg.visibility, 'catalog');
  });

  test('updating package visibility to dependency and internal', () async {
    await metaStore.addVersion('pkg_engine', makeVersion('1.0.0'));

    await metaStore.updatePackageVisibility('pkg_engine', 'dependency');
    var pkg = await metaStore.queryPackage('pkg_engine');
    expect(pkg!.visibility, 'dependency');

    await metaStore.updatePackageVisibility('pkg_engine', 'internal');
    pkg = await metaStore.queryPackage('pkg_engine');
    expect(pkg!.visibility, 'internal');

    await metaStore.updatePackageVisibility('pkg_engine', 'catalog');
    pkg = await metaStore.queryPackage('pkg_engine');
    expect(pkg!.visibility, 'catalog');
  });

  test('updatePackageVisibility rejects invalid visibility value', () async {
    await metaStore.addVersion('pkg_invalid', makeVersion('1.0.0'));

    expect(
      () => metaStore.updatePackageVisibility('pkg_invalid', 'secret'),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('queryPackages filters by visibility accurately', () async {
    await metaStore.addVersion('pkg_catalog_1', makeVersion('1.0.0'));
    await metaStore.addVersion('pkg_catalog_2', makeVersion('1.0.0'));
    await metaStore.addVersion('pkg_dep', makeVersion('1.0.0'));
    await metaStore.addVersion('pkg_secret', makeVersion('1.0.0'));

    await metaStore.updatePackageVisibility('pkg_dep', 'dependency');
    await metaStore.updatePackageVisibility('pkg_secret', 'internal');

    // Default or catalog filter
    final catalogResult = await metaStore.queryPackages(
      size: 10,
      page: 0,
      sort: 'name',
      visibility: 'catalog',
    );
    expect(catalogResult.count, 2);
    expect(catalogResult.packages.map((p) => p.name).toList(), [
      'pkg_catalog_1',
      'pkg_catalog_2',
    ]);

    // Dependency filter
    final depResult = await metaStore.queryPackages(
      size: 10,
      page: 0,
      sort: 'name',
      visibility: 'dependency',
    );
    expect(depResult.count, 1);
    expect(depResult.packages.first.name, 'pkg_dep');

    // Internal filter
    final internalResult = await metaStore.queryPackages(
      size: 10,
      page: 0,
      sort: 'name',
      visibility: 'internal',
    );
    expect(internalResult.count, 1);
    expect(internalResult.packages.first.name, 'pkg_secret');

    // All filter
    final allResult = await metaStore.queryPackages(
      size: 10,
      page: 0,
      sort: 'name',
      visibility: 'all',
    );
    expect(allResult.count, 4);
  });
}

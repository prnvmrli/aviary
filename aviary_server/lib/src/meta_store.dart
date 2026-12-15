import 'package:aviary_server/src/models.dart';

abstract class MetaStore {
  Future<AviaryPackage?> queryPackage(String name);

  Future<void> addVersion(String name, AviaryVersion version);

  Future<void> addUploader(String name, String email);

  Future<void> removeUploader(String name, String email);

  void increaseDownloads(String name, String version);

  Future<void> updatePackageVisibility(String name, String visibility);

  Future<AviaryQueryResult> queryPackages({
    required int size,
    required int page,
    required String sort,
    String? keyword,
    String? uploader,
    String? dependency,
    String? visibility,
  });

  Future<List<String>> queryPackageNames({
    required String sort,
    String? keyword,
    String? uploader,
    String? dependency,
    String? visibility,
  });

  Future<List<AviaryPackage>> queryPackagesByNames(List<String> names);
}

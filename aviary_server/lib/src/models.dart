import 'package:json_annotation/json_annotation.dart';

part 'models.g.dart';

DateTime identity(DateTime x) => x;

@JsonSerializable(includeIfNull: false)
class AviaryVersion {
  final String version;
  final Map<String, dynamic> pubspec;
  final String? pubspecYaml;
  final String? uploader; // TODO: not sure why null. keep it nullable
  final String? readme;
  final String? changelog;

  @JsonKey(fromJson: identity, toJson: identity)
  final DateTime createdAt;

  AviaryVersion(
    this.version,
    this.pubspec,
    this.pubspecYaml,
    this.uploader,
    this.readme,
    this.changelog,
    this.createdAt,
  );

  factory AviaryVersion.fromJson(Map<String, dynamic> map) =>
      _$AviaryVersionFromJson(map);

  Map<String, dynamic> toJson() => _$AviaryVersionToJson(this);
}

@JsonSerializable()
class AviaryPackage {
  final String name;
  final List<AviaryVersion> versions;
  final bool private;
  final List<String>? uploaders;

  @JsonKey(fromJson: identity, toJson: identity)
  final DateTime createdAt;

  @JsonKey(fromJson: identity, toJson: identity)
  final DateTime updatedAt;

  final int? download;
  final String visibility;

  AviaryPackage(
    this.name,
    this.versions,
    this.private,
    this.uploaders,
    this.createdAt,
    this.updatedAt,
    this.download, {
    this.visibility = 'catalog',
  });

  factory AviaryPackage.fromJson(Map<String, dynamic> map) =>
      _$AviaryPackageFromJson(map);

  Map<String, dynamic> toJson() => _$AviaryPackageToJson(this);
}

@JsonSerializable()
class AviaryQueryResult {
  int count;
  List<AviaryPackage> packages;

  AviaryQueryResult(this.count, this.packages);

  factory AviaryQueryResult.fromJson(Map<String, dynamic> map) =>
      _$AviaryQueryResultFromJson(map);

  Map<String, dynamic> toJson() => _$AviaryQueryResultToJson(this);
}

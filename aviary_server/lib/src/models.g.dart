// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AviaryVersion _$AviaryVersionFromJson(Map<String, dynamic> json) =>
    AviaryVersion(
      json['version'] as String,
      json['pubspec'] as Map<String, dynamic>,
      json['pubspecYaml'] as String?,
      json['uploader'] as String?,
      json['readme'] as String?,
      json['changelog'] as String?,
      identity(json['createdAt'] as DateTime),
    );

Map<String, dynamic> _$AviaryVersionToJson(AviaryVersion instance) =>
    <String, dynamic>{
      'version': instance.version,
      'pubspec': instance.pubspec,
      'pubspecYaml': ?instance.pubspecYaml,
      'uploader': ?instance.uploader,
      'readme': ?instance.readme,
      'changelog': ?instance.changelog,
      'createdAt': identity(instance.createdAt),
    };

AviaryPackage _$AviaryPackageFromJson(Map<String, dynamic> json) =>
    AviaryPackage(
      json['name'] as String,
      (json['versions'] as List<dynamic>)
          .map((e) => AviaryVersion.fromJson(e as Map<String, dynamic>))
          .toList(),
      json['private'] as bool,
      (json['uploaders'] as List<dynamic>?)?.map((e) => e as String).toList(),
      identity(json['createdAt'] as DateTime),
      identity(json['updatedAt'] as DateTime),
      (json['download'] as num?)?.toInt(),
      visibility: json['visibility'] as String? ?? 'catalog',
    );

Map<String, dynamic> _$AviaryPackageToJson(AviaryPackage instance) =>
    <String, dynamic>{
      'name': instance.name,
      'versions': instance.versions,
      'private': instance.private,
      'uploaders': instance.uploaders,
      'createdAt': identity(instance.createdAt),
      'updatedAt': identity(instance.updatedAt),
      'download': instance.download,
      'visibility': instance.visibility,
    };

AviaryQueryResult _$AviaryQueryResultFromJson(Map<String, dynamic> json) =>
    AviaryQueryResult(
      (json['count'] as num).toInt(),
      (json['packages'] as List<dynamic>)
          .map((e) => AviaryPackage.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$AviaryQueryResultToJson(AviaryQueryResult instance) =>
    <String, dynamic>{'count': instance.count, 'packages': instance.packages};

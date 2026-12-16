# aviary_aws

S3 package storage for the Aviary server. Works with AWS S3 or any S3-compatible endpoint.

## Use it

Pass an `S3Store` as the server's `packageStore` instead of the default `FileStore`:

```dart
import 'package:aviary_aws/aviary_aws.dart' as aviary_aws;
import 'package:aviary_server/aviary_server.dart' as aviary;

Future<void> main() async {
  final db = await aviary.openPostgreSqlConnection(
    'postgresql://localhost:5432/dart_pub?sslmode=disable',
  );

  final app = aviary.App(
    metaStore: aviary.PostgreSqlMetaStore(db),
    tokenStore: aviary.PostgreSqlTokenStore(db),
    packageStore: aviary_aws.S3Store(
      'my-bucket-name',
      // Optional. Defaults to AWS_DEFAULT_REGION; throws if neither is set.
      region: 'us-east-1',
      // Optional. A different S3-compatible endpoint.
      endpoint: 's3.example.com',
      // Optional. Where each archive goes in the bucket.
      getObjectPath: (name, version) => '$name/$name-$version.tar.gz',
    ),
  );

  final server = await app.serve('0.0.0.0', 4000);
  print('Serving at http://${server.address.host}:${server.port}');
}
```

## Credentials

Set them in the environment (preferred):

```dotenv
AWS_ACCESS_KEY_ID=...
AWS_SECRET_ACCESS_KEY=...
AWS_DEFAULT_REGION=us-west-2
AWS_S3_ENDPOINT=s3.amazonaws.com
```

Or pass `credentials: AwsCredentials(awsAccessKeyId: ..., awsSecretAccessKey: ...)` to `S3Store`. Keep keys out of source control.

You need an existing bucket, and credentials that can read and write objects in it.

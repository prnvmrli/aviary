import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:collection/collection.dart' show IterableExtension;
import 'package:path/path.dart' as path;
import 'package:shelf/shelf.dart' as shelf;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:mime/mime.dart';
import 'package:http_parser/http_parser.dart';
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:pub_semver/pub_semver.dart' as semver;
import 'package:archive/archive.dart';
import 'package:aviary_server/src/models.dart';
import 'package:aviary_api/models.dart';
import 'package:aviary_server/src/meta_store.dart';
import 'package:aviary_server/src/package_store.dart';
import 'package:aviary_server/src/token_store.dart';
import 'utils.dart';
import 'static/index.html.dart' as index_html;
import 'static/main.dart.js.dart' as main_dart_js;

part 'app.g.dart';

class App {
  static const proxyOriginHeader = "proxy-origin";
  static const _downloadPathPattern =
      r'^/packages/([^/]+)/versions/(.+)\.tar\.gz$';
  static const _packageMetadataPathPattern = r'^/api/packages/([^/]+)$';
  static const _versionMetadataPathPattern =
      r'^/api/packages/([^/]+)/versions/(.+)$';
  static const _packageVersionsPathPattern = r'^/packages/([^/]+)\.json$';
  static const _sessionCookieName = 'aviary_session';
  static const _sessionContextKey = 'aviary.session';
  static const _loginRateLimitMaxFailures = 5;
  static const _loginRateLimitWindow = Duration(minutes: 15);
  static const _securityHeaders = <String, String>{
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer',
    'Strict-Transport-Security': 'max-age=31536000',
  };

  /// meta information store
  final MetaStore metaStore;

  /// package(tarball) store
  final PackageStore packageStore;

  /// upstream url, default: https://pub.dev
  final String upstream;
  final String? overrideUploaderEmail;

  /// A forward proxy uri
  final Uri? proxy_origin;
  final String? webRoot;
  final TokenStore? tokenStore;
  final Duration sessionTtl;
  final bool trustProxy;
  // ponytail: single-process memory, resets on restart; move to Postgres if running multiple instances.
  final Map<String, ({int count, DateTime windowEnds})> _loginFailures = {};

  /// validate if the package can be published
  ///
  /// for more details, see: https://github.com/bytedance/unpub#package-validator
  final Future<void> Function(
    Map<String, dynamic> pubspec,
    String uploaderEmail,
  )?
  uploadValidator;

  App({
    required this.metaStore,
    required this.packageStore,
    this.upstream = 'https://pub.dev',
    this.overrideUploaderEmail,
    this.uploadValidator,
    this.proxy_origin,
    this.webRoot,
    this.tokenStore,
    Duration? sessionTtl,
    this.trustProxy = false,
  }) : sessionTtl = sessionTtl ?? const Duration(days: 30);

  static shelf.Response _okWithJson(Map<String, dynamic> data) =>
      shelf.Response.ok(
        json.encode(data),
        headers: {
          HttpHeaders.contentTypeHeader: ContentType.json.mimeType,
          'Access-Control-Allow-Origin': '*',
        },
      );

  static shelf.Response _successMessage(String message) => _okWithJson({
    'success': {'message': message},
  });

  static shelf.Response _badRequest(
    String message, {
    int status = HttpStatus.badRequest,
    String? wwwAuthenticate,
  }) => shelf.Response(
    status,
    headers: {
      HttpHeaders.contentTypeHeader: ContentType.json.mimeType,
      if (wwwAuthenticate != null)
        HttpHeaders.wwwAuthenticateHeader: wwwAuthenticate,
    },
    body: json.encode({
      'error': {'message': message},
    }),
  );

  static shelf.Response _unauthorized([
    String message = 'unauthorized',
    String? authError,
  ]) {
    final challenge = StringBuffer('Bearer realm="pub"');
    if (authError != null && authError.isNotEmpty) {
      challenge.write(', error="$authError"');
    }
    challenge.write(', message="$message"');

    return _badRequest(
      message,
      status: HttpStatus.unauthorized,
      wwwAuthenticate: challenge.toString(),
    );
  }

  static shelf.Response _forbidden([
    String message = 'forbidden',
    String? authError,
  ]) {
    final challenge = StringBuffer('Bearer realm="pub"');
    if (authError != null && authError.isNotEmpty) {
      challenge.write(', error="$authError"');
    }
    challenge.write(', message="$message"');

    return _badRequest(
      message,
      status: HttpStatus.forbidden,
      wwwAuthenticate: challenge.toString(),
    );
  }

  String _resolveUrl(shelf.Request req, String reference) {
    if (proxy_origin != null) {
      return proxy_origin!.resolve(reference).toString();
    }
    String? proxyOriginInHeader = req.headers[proxyOriginHeader];
    if (proxyOriginInHeader != null) {
      return Uri.parse(proxyOriginInHeader).resolve(reference).toString();
    }
    return req.requestedUri.resolve(reference).toString();
  }

  Future<String> _getUploaderEmail(shelf.Request req) async {
    if (overrideUploaderEmail != null) return overrideUploaderEmail!;

    final token = _extractDownloadToken(req);
    if (token == null || tokenStore == null) {
      throw 'missing authorization header';
    }
    final validated = await tokenStore!.validateToken(token);
    if (validated == null || !validated.canPublish) {
      throw 'invalid publish token';
    }
    await tokenStore!.markTokenUsed(tokenId: validated.tokenId);
    return validated.ownerName;
  }

  Future<HttpServer> serve([String host = '0.0.0.0', int port = 4000]) async {
    var handler = const shelf.Pipeline()
        .addMiddleware(_securityHeadersMiddleware())
        .addMiddleware(corsHeaders())
        .addMiddleware(shelf.logRequests())
        .addMiddleware(_sessionValidationMiddleware())
        .addMiddleware(_tokenPermissionMiddleware())
        .addMiddleware(_downloadAuthMiddleware())
        .addHandler((req) async {
          final flutterAsset = await _tryServeFlutterAsset(req);
          if (flutterAsset != null) {
            return flutterAsset;
          }
          // Return 404 by default
          // https://github.com/google/dart-neats/issues/1
          var res = await router.call(req);
          return res;
        });
    var server = await shelf_io.serve(handler, host, port);
    return server;
  }

  shelf.Middleware _securityHeadersMiddleware() {
    return (innerHandler) {
      return (req) async {
        final res = await innerHandler(req);
        final updates = <String, Object>{
          for (final entry in _securityHeaders.entries)
            if (!res.headers.containsKey(entry.key)) entry.key: entry.value,
        };
        return updates.isEmpty ? res : res.change(headers: updates);
      };
    };
  }

  shelf.Middleware _downloadAuthMiddleware() {
    return (innerHandler) {
      return (req) async {
        final resource = _parseProtectedResource(req.requestedUri.path);
        if (resource == null || tokenStore == null) {
          return innerHandler(req);
        }

        void log(bool allowed, int statusCode, String reason) =>
            _logDownloadAccess(
              allowed: allowed,
              req: req,
              packageName: resource.packageName,
              version: resource.version,
              statusCode: statusCode,
              reason: reason,
            );

        final token = _extractDownloadToken(req);
        final validated = token == null
            ? null
            : await tokenStore!.validateToken(token);
        if (validated == null) {
          log(false, HttpStatus.unauthorized, 'missing or unknown token');
          return _unauthorized(
            token == null
                ? 'Authentication required. Provide an Aviary bearer token.'
                : 'invalid api key',
            token == null ? null : 'invalid_token',
          );
        }
        if (!validated.canDownload) {
          log(false, HttpStatus.forbidden, 'token missing download permission');
          return _forbidden(
            'missing download permission',
            'insufficient_scope',
          );
        }

        Future<shelf.Response> denyAccess(String reason, String message) async {
          log(false, HttpStatus.forbidden, reason);
          if (resource.kind == _ProtectedResourceKind.download) {
            await tokenStore!.logDownload(
              tokenId: validated.tokenId,
              userId: validated.userId,
              packageName: resource.packageName,
              version: resource.version,
              ipAddress: _extractClientIp(req),
              success: false,
            );
          }
          return _forbidden(message, 'insufficient_scope');
        }

        if (!validated.canPublish &&
            !(await tokenStore!.hasAnyActiveSubscription(validated.userId))) {
          return denyAccess(
            'active subscription required',
            'No active subscription.',
          );
        }

        final pkg = await metaStore.queryPackage(resource.packageName);
        if (pkg != null && pkg.visibility == 'internal') {
          if (!validated.canPublish) {
            return denyAccess(
              'internal package restricted to developers',
              'Package is restricted to internal developers.',
            );
          }
        }

        if (pkg != null && pkg.visibility == 'catalog') {
          if (!validated.canPublish) {
            final hasEntitlement = await tokenStore!.hasActiveEntitlement(
              userId: validated.userId,
              packageName: resource.packageName,
            );
            if (!hasEntitlement) {
              return denyAccess(
                'active subscription required for catalog package',
                'Active subscription required to access ${resource.packageName}.',
              );
            }
          }
        }

        final res = await innerHandler(req);
        await tokenStore!.markTokenUsed(tokenId: validated.tokenId);
        if (resource.kind == _ProtectedResourceKind.download) {
          await tokenStore!.logDownload(
            tokenId: validated.tokenId,
            userId: validated.userId,
            packageName: resource.packageName,
            version: resource.version,
            ipAddress: _extractClientIp(req),
          );
        }
        log(true, res.statusCode, 'authorized via token db');
        return res;
      };
    };
  }

  shelf.Middleware _tokenPermissionMiddleware() {
    return (innerHandler) {
      return (req) async {
        if (tokenStore == null) return innerHandler(req);

        final isPublishRoute = _isPublishRoute(req);
        if (!isPublishRoute) return innerHandler(req);

        final token = _extractDownloadToken(req);
        if (token == null) {
          if (overrideUploaderEmail != null) return innerHandler(req);
          return _unauthorized(
            'Authentication required. Provide an Aviary bearer token.',
          );
        }

        final validated = await tokenStore!.validateToken(token);
        if (validated == null) {
          if (overrideUploaderEmail != null) return innerHandler(req);
          return _unauthorized('invalid api key', 'invalid_token');
        }
        if (!validated.canPublish) {
          return _forbidden(
            'Publishing packages requires developer permissions.',
            'insufficient_scope',
          );
        }
        return innerHandler(req);
      };
    };
  }

  bool _isPublishRoute(shelf.Request req) {
    final path = req.requestedUri.path;
    if (req.method == 'GET' && path == '/api/packages/versions/new') {
      return true;
    }
    if (req.method == 'POST' && path == '/api/packages/versions/newUpload') {
      return true;
    }

    if (req.method == 'POST' &&
        RegExp(r'^/api/packages/[^/]+/uploaders$').hasMatch(path)) {
      return true;
    }

    if (req.method == 'DELETE' &&
        RegExp(r'^/api/packages/[^/]+/uploaders/[^/]+$').hasMatch(path)) {
      return true;
    }

    return false;
  }

  _ProtectedResource? _parseProtectedResource(String path) {
    final download = _parseDownloadPath(path);
    if (download != null) {
      return _ProtectedResource(
        kind: _ProtectedResourceKind.download,
        packageName: download.$1,
        version: download.$2,
      );
    }

    final packageMeta = RegExp(_packageMetadataPathPattern).firstMatch(path);
    if (packageMeta != null) {
      return _ProtectedResource(
        kind: _ProtectedResourceKind.metadata,
        packageName: Uri.decodeComponent(packageMeta.group(1)!),
        version: 'latest',
      );
    }

    final versionMeta = RegExp(_versionMetadataPathPattern).firstMatch(path);
    if (versionMeta != null) {
      return _ProtectedResource(
        kind: _ProtectedResourceKind.metadata,
        packageName: Uri.decodeComponent(versionMeta.group(1)!),
        version: Uri.decodeComponent(versionMeta.group(2)!),
      );
    }

    final packageVersions = RegExp(
      _packageVersionsPathPattern,
    ).firstMatch(path);
    if (packageVersions != null) {
      return _ProtectedResource(
        kind: _ProtectedResourceKind.metadata,
        packageName: Uri.decodeComponent(packageVersions.group(1)!),
        version: 'all',
      );
    }

    return null;
  }

  (String, String)? _parseDownloadPath(String path) {
    final match = RegExp(_downloadPathPattern).firstMatch(path);
    if (match == null) return null;

    final name = Uri.decodeComponent(match.group(1)!);
    final version = Uri.decodeComponent(match.group(2)!);
    return (name, version);
  }

  String? _extractDownloadToken(shelf.Request req) {
    final auth = req.headers[HttpHeaders.authorizationHeader];
    if (auth != null && auth.startsWith('Bearer ')) {
      final bearerToken = auth.substring('Bearer '.length).trim();
      if (bearerToken.isNotEmpty) return bearerToken;
    }

    return null;
  }

  String? _cookieValue(shelf.Request req, String name) {
    final cookieHeader = req.headers[HttpHeaders.cookieHeader];
    if (cookieHeader == null || cookieHeader.trim().isEmpty) return null;

    for (final part in cookieHeader.split(';')) {
      final item = part.trim();
      if (!item.startsWith('$name=')) continue;
      return Uri.decodeComponent(item.substring(name.length + 1));
    }
    return null;
  }

  shelf.Middleware _sessionValidationMiddleware() {
    return (innerHandler) {
      return (req) async {
        final session = await _sessionFromCookie(req);
        if (session == null) {
          return innerHandler(req);
        }
        return innerHandler(
          req.change(context: {...req.context, _sessionContextKey: session}),
        );
      };
    };
  }

  Future<SessionRecord?> _sessionFromCookie(shelf.Request req) async {
    final sessionId = _cookieValue(req, _sessionCookieName);
    if (sessionId == null || sessionId.isEmpty) return null;
    if (tokenStore == null) return null;
    return tokenStore!.findSession(sessionId);
  }

  Future<SessionRecord?> _activeSession(shelf.Request req) async {
    final fromContext = req.context[_sessionContextKey];
    if (fromContext is SessionRecord) {
      return fromContext;
    }
    final fromCookie = await _sessionFromCookie(req);
    if (fromCookie != null) return fromCookie;

    final bearer = _extractDownloadToken(req);
    if (bearer != null && tokenStore != null) {
      return tokenStore!.findSession(bearer);
    }

    return null;
  }

  Future<_OperatorIdentity?> _operatorFromBearerToken(shelf.Request req) async {
    final token = _extractDownloadToken(req);
    if (token == null || tokenStore == null) return null;
    final validated = await tokenStore!.validateToken(token);
    if (validated == null) return null;
    return _OperatorIdentity(
      ownerName: validated.ownerName,
      token: token,
      role: validated.canPublish ? 'developer' : 'customer',
      canPublish: validated.canPublish,
      userId: validated.userId,
    );
  }

  Future<_OperatorIdentity?> _authenticateOperator(shelf.Request req) async {
    final session = await _activeSession(req);
    if (session != null) {
      return _OperatorIdentity(
        ownerName: session.email,
        token: null,
        role: session.role,
        canPublish: session.role == 'admin' || session.role == 'developer',
        userId: session.userId,
      );
    }

    return _operatorFromBearerToken(req);
  }

  bool _isHttpsRequest(shelf.Request req) =>
      req.requestedUri.scheme == 'https' ||
      req.headers['x-forwarded-proto']?.split(',').first.trim().toLowerCase() ==
          'https';

  shelf.Response _withSessionCookie(
    shelf.Response res,
    shelf.Request req, {
    required String sessionId,
  }) {
    final secure = _isHttpsRequest(req) ? '; Secure' : '';
    final cookie =
        '$_sessionCookieName=$sessionId; Path=/; HttpOnly; SameSite=Lax; Max-Age=${sessionTtl.inSeconds}$secure';
    return res.change(
      headers: {...res.headers, HttpHeaders.setCookieHeader: cookie},
    );
  }

  shelf.Response _clearSessionCookie(shelf.Response res, shelf.Request req) {
    final secure = _isHttpsRequest(req) ? '; Secure' : '';
    final cookie =
        '$_sessionCookieName=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0$secure';
    return res.change(
      headers: {...res.headers, HttpHeaders.setCookieHeader: cookie},
    );
  }

  void _logDownloadAccess({
    required bool allowed,
    required shelf.Request req,
    required String packageName,
    required String version,
    required int statusCode,
    required String reason,
  }) {
    final remote =
        _extractClientIp(req) ?? req.context['shelf.io.connection_info'];
    print(
      '[download-access] '
      'allowed=$allowed '
      'status=$statusCode '
      'package=$packageName '
      'version=$version '
      'method=${req.method} '
      'remote=$remote '
      'reason=$reason',
    );
  }

  String? _extractClientIp(shelf.Request req) {
    if (trustProxy) {
      final forwardedFor = req.headers['x-forwarded-for'];
      if (forwardedFor != null && forwardedFor.trim().isNotEmpty) {
        final hops = forwardedFor
            .split(',')
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .toList();
        if (hops.isNotEmpty) {
          // shortcut: assumes exactly one trusted proxy hop; take the Nth-from-last if more are chained.
          return hops.last;
        }
      }
    }

    final connectionInfo = req.context['shelf.io.connection_info'];
    if (connectionInfo is HttpConnectionInfo) {
      return connectionInfo.remoteAddress.address;
    }

    return null;
  }

  Map<String, dynamic> _versionToJson(AviaryVersion item, shelf.Request req) {
    var name = item.pubspec['name'] as String;
    var version = item.version;
    return {
      'archive_url': _resolveUrl(
        req,
        '/packages/$name/versions/$version.tar.gz',
      ),
      'pubspec': item.pubspec,
      'version': version,
    };
  }

  bool isPubClient(shelf.Request req) {
    var ua = req.headers[HttpHeaders.userAgentHeader];
    print(ua);
    return ua != null && ua.toLowerCase().contains('dart pub');
  }

  File? _webFile(String relativePath) {
    if (webRoot == null) return null;
    final cleanPath = relativePath.startsWith('/')
        ? relativePath.substring(1)
        : relativePath;
    final file = File(path.join(webRoot!, cleanPath));
    return file.existsSync() ? file : null;
  }

  Future<shelf.Response?> _serveWebAsset(String relativePath) async {
    final file = _webFile(relativePath);
    if (file == null) return null;

    final contentType =
        lookupMimeType(file.path) ?? ContentType.binary.mimeType;
    return shelf.Response.ok(
      file.openRead(),
      headers: {HttpHeaders.contentTypeHeader: contentType},
    );
  }

  Future<shelf.Response?> _tryServeFlutterAsset(shelf.Request req) async {
    var path = req.requestedUri.path;
    if (path.startsWith('/')) {
      path = path.substring(1);
    }
    if (path.isEmpty) return null;

    const topLevelAssets = <String>{
      'flutter.js',
      'flutter_bootstrap.js',
      'flutter_service_worker.js',
      'manifest.json',
      'version.json',
      'favicon.ico',
      'favicon.png',
      'main.dart.js',
      'main.dart.js.map',
    };

    if (topLevelAssets.contains(path)) {
      return _serveWebAsset(path);
    }

    if (path.startsWith('assets/') ||
        path.startsWith('icons/') ||
        path.startsWith('canvaskit/')) {
      return _serveWebAsset(path);
    }

    return null;
  }

  Router get router => _$AppRouter(this);

  @Route.get('/api/packages/<name>')
  Future<shelf.Response> getVersions(shelf.Request req, String name) async {
    var package = await metaStore.queryPackage(name);

    if (package == null) {
      return shelf.Response.found(
        Uri.parse(upstream).resolve('/api/packages/$name').toString(),
      );
    }

    package.versions.sort((a, b) {
      return semver.Version.prioritize(
        semver.Version.parse(a.version),
        semver.Version.parse(b.version),
      );
    });

    var versionMaps = package.versions
        .map((item) => _versionToJson(item, req))
        .toList();

    return _okWithJson({
      'name': name,
      'latest': versionMaps.last, // TODO: Exclude pre release
      'versions': versionMaps,
    });
  }

  @Route.get('/api/packages/<name>/versions/<version>')
  Future<shelf.Response> getVersion(
    shelf.Request req,
    String name,
    String version,
  ) async {
    // Important: + -> %2B, should be decoded here
    try {
      version = Uri.decodeComponent(version);
    } catch (err) {
      print(err);
    }

    var package = await metaStore.queryPackage(name);
    if (package == null) {
      return shelf.Response.found(
        Uri.parse(
          upstream,
        ).resolve('/api/packages/$name/versions/$version').toString(),
      );
    }

    var packageVersion = package.versions.firstWhereOrNull(
      (item) => item.version == version,
    );
    if (packageVersion == null) {
      return shelf.Response.notFound('Not Found');
    }

    return _okWithJson(_versionToJson(packageVersion, req));
  }

  @Route.get('/packages/<name>/versions/<version>.tar.gz')
  Future<shelf.Response> download(
    shelf.Request req,
    String name,
    String version,
  ) async {
    var package = await metaStore.queryPackage(name);
    if (package == null) {
      return shelf.Response.found(
        Uri.parse(
          upstream,
        ).resolve('/packages/$name/versions/$version.tar.gz').toString(),
      );
    }

    if (isPubClient(req)) {
      metaStore.increaseDownloads(name, version);
    }

    if (packageStore.supportsDownloadUrl) {
      return shelf.Response.found(
        await packageStore.downloadUrl(name, version),
      );
    } else {
      return shelf.Response.ok(
        packageStore.download(name, version),
        headers: {HttpHeaders.contentTypeHeader: ContentType.binary.mimeType},
      );
    }
  }

  @Route.get('/api/packages/versions/new')
  Future<shelf.Response> getUploadUrl(shelf.Request req) async {
    return _okWithJson({
      'url': _resolveUrl(req, '/api/packages/versions/newUpload').toString(),
      'fields': {},
    });
  }

  @Route.post('/api/packages/versions/newUpload')
  Future<shelf.Response> upload(shelf.Request req) async {
    try {
      var uploader = await _getUploaderEmail(req);

      var contentType = req.headers['content-type'];
      if (contentType == null) throw 'invalid content type';

      var mediaType = MediaType.parse(contentType);
      var boundary = mediaType.parameters['boundary'];
      if (boundary == null) throw 'invalid boundary';

      var transformer = MimeMultipartTransformer(boundary);
      MimeMultipart? fileData;

      // The map below makes the runtime type checker happy.
      // https://github.com/dart-lang/pub-dev/blob/19033f8154ca1f597ef5495acbc84a2bb368f16d/app/lib/fake/server/fake_storage_server.dart#L74
      final stream = req.read().map((a) => a).transform(transformer);
      await for (var part in stream) {
        if (fileData != null) continue;
        fileData = part;
      }

      var bb = await fileData!.fold(
        BytesBuilder(),
        (BytesBuilder byteBuilder, d) => byteBuilder..add(d),
      );
      var tarballBytes = bb.takeBytes();
      var tarBytes = GZipDecoder().decodeBytes(tarballBytes);
      var archive = TarDecoder().decodeBytes(tarBytes);
      ArchiveFile? pubspecArchiveFile;
      ArchiveFile? readmeFile;
      ArchiveFile? changelogFile;

      for (var file in archive.files) {
        if (file.name == 'pubspec.yaml') {
          pubspecArchiveFile = file;
          continue;
        }
        if (file.name.toLowerCase() == 'readme.md') {
          readmeFile = file;
          continue;
        }
        if (file.name.toLowerCase() == 'changelog.md') {
          changelogFile = file;
          continue;
        }
      }

      if (pubspecArchiveFile == null) {
        throw 'Did not find any pubspec.yaml file in upload. Aborting.';
      }

      var pubspecYaml = utf8.decode(pubspecArchiveFile.content);
      var pubspec = loadYamlAsMap(pubspecYaml)!;

      if (uploadValidator != null) {
        await uploadValidator!(pubspec, uploader);
      }

      // TODO: null
      var name = pubspec['name'] as String;
      var version = pubspec['version'] as String;

      var package = await metaStore.queryPackage(name);

      // Package already exists
      if (package != null) {
        if (package.private == false) {
          throw '$name is not a private package. Please upload it to https://pub.dev';
        }

        // Check uploaders
        if (package.uploaders?.contains(uploader) == false) {
          throw '$uploader is not an uploader of $name';
        }

        // Check duplicated version
        var duplicated = package.versions.firstWhereOrNull(
          (item) => version == item.version,
        );
        if (duplicated != null) {
          throw 'version invalid: $name@$version already exists.';
        }
      }

      // Upload package tarball to storage
      await packageStore.upload(name, version, tarballBytes);

      String? readme;
      String? changelog;
      if (readmeFile != null) {
        readme = utf8.decode(readmeFile.content);
      }
      if (changelogFile != null) {
        changelog = utf8.decode(changelogFile.content);
      }

      // Write package meta to database
      var aviaryVersion = AviaryVersion(
        version,
        pubspec,
        pubspecYaml,
        uploader,
        readme,
        changelog,
        DateTime.now(),
      );
      await metaStore.addVersion(name, aviaryVersion);

      // TODO: Upload docs
      return shelf.Response.found(
        _resolveUrl(req, '/api/packages/versions/newUploadFinish'),
      );
    } catch (err) {
      return shelf.Response.found(
        _resolveUrl(req, '/api/packages/versions/newUploadFinish?error=$err'),
      );
    }
  }

  @Route.get('/api/packages/versions/newUploadFinish')
  Future<shelf.Response> uploadFinish(shelf.Request req) async {
    var error = req.requestedUri.queryParameters['error'];
    if (error != null) {
      return _badRequest(error);
    }
    return _successMessage('Successfully uploaded package.');
  }

  @Route.post('/api/packages/<name>/uploaders')
  Future<shelf.Response> addUploader(shelf.Request req, String name) async {
    var body = await req.readAsString();
    var email = Uri.splitQueryString(body)['email']!; // TODO: null
    var operatorEmail = await _getUploaderEmail(req);
    var package = await metaStore.queryPackage(name);

    if (package?.uploaders?.contains(operatorEmail) == false) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }
    if (package?.uploaders?.contains(email) == true) {
      return _badRequest('email already exists');
    }

    await metaStore.addUploader(name, email);
    return _successMessage('uploader added');
  }

  @Route.delete('/api/packages/<name>/uploaders/<email>')
  Future<shelf.Response> removeUploader(
    shelf.Request req,
    String name,
    String email,
  ) async {
    email = Uri.decodeComponent(email);
    var operatorEmail = await _getUploaderEmail(req);
    var package = await metaStore.queryPackage(name);

    // TODO: null
    if (package?.uploaders?.contains(operatorEmail) == false) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }
    if (package?.uploaders?.contains(email) == false) {
      return _badRequest('email not uploader');
    }

    await metaStore.removeUploader(name, email);
    return _successMessage('uploader removed');
  }

  Future<bool> _isOperatorAdmin(String ownerName) async {
    if (tokenStore == null) return false;
    final user = await tokenStore!.findUserByEmail(ownerName);
    return user?.role == 'admin';
  }

  shelf.Response? _checkLoginRateLimit(String key) {
    final entry = _loginFailures[key];
    if (entry == null) return null;
    final now = DateTime.now().toUtc();
    if (!now.isBefore(entry.windowEnds)) {
      _loginFailures.remove(key);
      return null;
    }
    if (entry.count < _loginRateLimitMaxFailures) return null;
    final retryAfterSeconds =
        (entry.windowEnds.difference(now).inMilliseconds / 1000).ceil().clamp(
          1,
          _loginRateLimitWindow.inSeconds,
        );
    return shelf.Response(
      HttpStatus.tooManyRequests,
      headers: {
        HttpHeaders.contentTypeHeader: ContentType.json.mimeType,
        'Retry-After': '$retryAfterSeconds',
      },
      body: json.encode({
        'error': {'message': 'Too many login attempts. Try again later.'},
      }),
    );
  }

  void _recordLoginFailure(String key) {
    final now = DateTime.now().toUtc();
    _loginFailures.removeWhere((_, e) => !now.isBefore(e.windowEnds));
    final existing = _loginFailures[key];
    if (existing == null || !now.isBefore(existing.windowEnds)) {
      _loginFailures[key] = (
        count: 1,
        windowEnds: now.add(_loginRateLimitWindow),
      );
      return;
    }
    _loginFailures[key] = (
      count: existing.count + 1,
      windowEnds: existing.windowEnds,
    );
  }

  @Route.post('/auth/login')
  Future<shelf.Response> login(shelf.Request req) async {
    final bodyRaw = await req.readAsString();
    final body = bodyRaw.trim().isEmpty
        ? <String, dynamic>{}
        : (json.decode(bodyRaw) as Map<String, dynamic>);

    final ip = _extractClientIp(req) ?? 'unknown';

    final email = body['email']?.toString().trim();
    final password = body['password']?.toString() ?? '';
    if (email != null && email.isNotEmpty && password.isNotEmpty) {
      final rateLimitKey = '$ip:${email.toLowerCase()}';
      final rateLimited = _checkLoginRateLimit(rateLimitKey);
      if (rateLimited != null) return rateLimited;

      if (tokenStore == null) {
        return _badRequest(
          'token store not configured',
          status: HttpStatus.serviceUnavailable,
        );
      }
      final user = await tokenStore!.authenticateUser(
        email: email,
        password: password,
      );
      if (user == null) {
        _recordLoginFailure(rateLimitKey);
        return _unauthorized('invalid credentials');
      }

      _loginFailures.remove(rateLimitKey);
      final session = await tokenStore!.createSession(user.id, ttl: sessionTtl);

      return _withSessionCookie(
        _okWithJson({
          'data': {
            'user': {'id': user.id, 'email': user.email, 'role': user.role},
            'owner_name': user.email,
          },
        }),
        req,
        sessionId: session.id,
      );
    }

    final tokenRateLimitKey = '$ip:token';
    final rateLimited = _checkLoginRateLimit(tokenRateLimitKey);
    if (rateLimited != null) return rateLimited;

    final token = body['token']?.toString().trim();
    if (token == null || token.isEmpty) {
      _recordLoginFailure(tokenRateLimitKey);
      return _unauthorized('invalid credentials');
    }

    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }
    final validated = await tokenStore!.validateToken(token);
    if (validated == null) {
      _recordLoginFailure(tokenRateLimitKey);
      return _unauthorized('invalid credentials');
    }
    _loginFailures.remove(tokenRateLimitKey);
    final ownerName = validated.ownerName;
    await tokenStore!.markTokenUsed(tokenId: validated.tokenId);

    final session = await tokenStore!.createSession(
      validated.userId,
      ttl: sessionTtl,
    );

    return _withSessionCookie(
      _okWithJson({
        'data': {
          'user': {
            'id': validated.userId,
            'email': ownerName,
            'role': validated.canPublish ? 'developer' : 'customer',
          },
          'owner_name': ownerName,
        },
      }),
      req,
      sessionId: session.id,
    );
  }

  @Route.get('/auth/me')
  Future<shelf.Response> me(shelf.Request req) async {
    final session = await _activeSession(req);
    if (session != null) {
      return _okWithJson({
        'data': {
          'owner_name': session.email,
          'user': {
            'id': session.userId,
            'email': session.email,
            'role': session.role,
          },
        },
      });
    }

    final operator = await _operatorFromBearerToken(req);
    if (operator != null) {
      final user = await tokenStore?.findUserByEmail(operator.ownerName);
      return _okWithJson({
        'data': {
          'owner_name': operator.ownerName,
          if (user != null)
            'user': {'id': user.id, 'email': user.email, 'role': user.role},
        },
      });
    }

    return _unauthorized('not logged in');
  }

  @Route.post('/auth/logout')
  Future<shelf.Response> logout(shelf.Request req) async {
    final session = await _activeSession(req);
    if (session != null && tokenStore != null) {
      await tokenStore!.deleteSession(session.id);
    }
    return _clearSessionCookie(_successMessage('logged out'), req);
  }

  @Route.post('/admin/tokens')
  Future<shelf.Response> createToken(shelf.Request req) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }

    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final operatorEmail = operator.ownerName;
    final bodyRaw = await req.readAsString();
    final body = bodyRaw.trim().isEmpty
        ? <String, dynamic>{}
        : (json.decode(bodyRaw) as Map<String, dynamic>);

    final requestedOwner = body['owner_name']?.toString().trim();
    final owner = (requestedOwner == null || requestedOwner.isEmpty)
        ? operatorEmail
        : requestedOwner;
    final isOperatorAdmin = await _isOperatorAdmin(operatorEmail);
    if (!isOperatorAdmin && owner != operatorEmail) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    final tokenName = body['name']?.toString().trim();
    if (tokenName == null || tokenName.isEmpty) {
      return _badRequest('name is required');
    }

    final expiryDaysRaw = body['expiry_days']?.toString().trim();
    int? expiryDays;
    if (expiryDaysRaw != null && expiryDaysRaw.isNotEmpty) {
      expiryDays = int.tryParse(expiryDaysRaw);
      if (expiryDays == null || expiryDays < 1 || expiryDays > 3650) {
        return _badRequest('invalid expiry_days');
      }
    }

    final requestedCanPublish = body['can_publish'] == true;

    final ownerUser = await tokenStore!.findUserByEmail(owner);
    if (ownerUser == null) {
      return _badRequest('user not found', status: HttpStatus.notFound);
    }

    final isStaff = ownerUser.role == 'admin' || ownerUser.role == 'developer';
    late final bool canDownload;
    late final bool canPublish;
    if (isStaff) {
      canDownload = true;
      canPublish = true;
    } else {
      if (requestedCanPublish) {
        return _badRequest(
          'Only developers can publish',
          status: HttpStatus.forbidden,
        );
      }
      if (!(await tokenStore!.hasAnyActiveSubscription(ownerUser.id))) {
        return _badRequest(
          'No active subscription. Request access to a package first.',
          status: HttpStatus.forbidden,
        );
      }
      canDownload = true;
      canPublish = false;
    }

    String? expiresAt;
    if (expiryDays != null) {
      expiresAt = DateTime.now()
          .toUtc()
          .add(Duration(days: expiryDays))
          .toIso8601String();
    } else {
      final expiresAtRaw = body['expires_at']?.toString().trim();
      if (expiresAtRaw != null && expiresAtRaw.isNotEmpty) {
        try {
          expiresAt = DateTime.parse(expiresAtRaw).toUtc().toIso8601String();
        } catch (_) {
          return _badRequest('invalid expires_at (ISO-8601 expected)');
        }
      }
    }

    final created = await tokenStore!.createToken(
      ownerName: owner,
      name: tokenName,
      expiresAt: expiresAt == null || expiresAt.isEmpty ? null : expiresAt,
      canDownload: canDownload,
      canPublish: canPublish,
    );
    return _okWithJson({'data': created.toJson()});
  }

  @Route.get('/admin/tokens/me')
  Future<shelf.Response> listMyTokens(shelf.Request req) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }

    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final operatorEmail = operator.ownerName;
    final includeAll = req.requestedUri.queryParameters['all'] == '1';
    final canListAll = includeAll && (await _isOperatorAdmin(operatorEmail));
    final tokens = await tokenStore!.listTokens(
      ownerName: canListAll ? null : operatorEmail,
    );
    return _okWithJson({
      'data': [for (final token in tokens) token.toJson()],
    });
  }

  @Route.post('/admin/tokens/<id>/revoke')
  Future<shelf.Response> revokeToken(shelf.Request req, String id) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }

    final tokenId = int.tryParse(id);
    if (tokenId == null) {
      return _badRequest('invalid token id');
    }

    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final operatorEmail = operator.ownerName;
    final isOperatorAdmin = await _isOperatorAdmin(operatorEmail);
    final revoked = await tokenStore!.revokeToken(
      id: tokenId,
      ownerName: isOperatorAdmin ? null : operatorEmail,
    );
    if (!revoked) {
      return _badRequest('token not found', status: HttpStatus.notFound);
    }

    return _successMessage('token revoked');
  }

  @Route.get('/admin/downloads')
  Future<shelf.Response> listDownloads(shelf.Request req) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }

    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final operatorEmail = operator.ownerName;
    final includeAll = req.requestedUri.queryParameters['all'] == '1';
    final canListAll = includeAll && (await _isOperatorAdmin(operatorEmail));
    final limit = int.tryParse(req.requestedUri.queryParameters['limit'] ?? '');
    final downloads = await tokenStore!.listDownloads(
      ownerName: canListAll ? null : operatorEmail,
      limit: limit ?? 100,
    );
    return _okWithJson({
      'data': [for (final row in downloads) row.toJson()],
    });
  }

  @Route.get('/admin/users')
  Future<shelf.Response> listUsers(shelf.Request req) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }

    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManageUsers = await _isOperatorAdmin(operator.ownerName);
    if (!canManageUsers) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    final users = await tokenStore!.listUsers();
    return _okWithJson({
      'data': [for (final user in users) user.toJson()],
    });
  }

  @Route.post('/admin/users/<id>/disable')
  Future<shelf.Response> disableUser(shelf.Request req, String id) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }

    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManageUsers = await _isOperatorAdmin(operator.ownerName);
    if (!canManageUsers) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    final userId = int.tryParse(id);
    if (userId == null) {
      return _badRequest('invalid user id');
    }

    final disabled = await tokenStore!.disableUser(userId);
    if (!disabled) {
      return _badRequest('user not found', status: HttpStatus.notFound);
    }
    return _successMessage('user disabled');
  }

  @Route.post('/admin/users/<id>/enable')
  Future<shelf.Response> enableUser(shelf.Request req, String id) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }

    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManageUsers = await _isOperatorAdmin(operator.ownerName);
    if (!canManageUsers) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    final userId = int.tryParse(id);
    if (userId == null) {
      return _badRequest('invalid user id');
    }

    final enabled = await tokenStore!.enableUser(userId);
    if (!enabled) {
      return _badRequest('user not found', status: HttpStatus.notFound);
    }
    return _successMessage('user enabled');
  }

  @Route.post('/admin/users')
  Future<shelf.Response> createUser(shelf.Request req) async {
    if (tokenStore == null) {
      return _badRequest(
        'token store not configured',
        status: HttpStatus.serviceUnavailable,
      );
    }

    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManageUsers = await _isOperatorAdmin(operator.ownerName);
    if (!canManageUsers) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    final bodyRaw = await req.readAsString();
    final body = bodyRaw.trim().isEmpty
        ? <String, dynamic>{}
        : (json.decode(bodyRaw) as Map<String, dynamic>);

    final email = body['email']?.toString().trim();
    final password = body['password']?.toString().trim();
    final role = body['role']?.toString().trim() ?? 'customer';

    if (email == null || email.isEmpty) {
      return _badRequest('email is required');
    }
    if (password == null || password.isEmpty) {
      return _badRequest('password is required');
    }

    try {
      final user = await tokenStore!.createUser(
        email: email,
        password: password,
        role: role,
      );
      return _okWithJson({'data': user.toJson()});
    } on ArgumentError catch (e) {
      return _badRequest(e.message.toString());
    }
  }

  @Route('PATCH', '/admin/packages/<name>/visibility')
  Future<shelf.Response> updatePackageVisibility(
    shelf.Request req,
    String name,
  ) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManage = await _isOperatorAdmin(operator.ownerName);
    if (!canManage) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    final pkg = await metaStore.queryPackage(name);
    if (pkg == null) {
      return _badRequest('package not exists', status: HttpStatus.notFound);
    }

    final bodyRaw = await req.readAsString();
    final body = bodyRaw.trim().isEmpty
        ? <String, dynamic>{}
        : (json.decode(bodyRaw) as Map<String, dynamic>);
    final visibility = body['visibility']?.toString().trim();
    if (visibility == null ||
        !{'catalog', 'dependency', 'internal'}.contains(visibility)) {
      return _badRequest(
        "Invalid visibility: must be 'catalog', 'dependency', or 'internal'.",
      );
    }

    await metaStore.updatePackageVisibility(name, visibility);
    return _okWithJson({
      'data': {'name': name, 'visibility': visibility},
    });
  }

  @Route.get('/webapi/packages')
  Future<shelf.Response> getPackages(shelf.Request req) async {
    var params = req.requestedUri.queryParameters;
    var size = (int.tryParse(params['size'] ?? '') ?? 10).clamp(1, 100);
    var page = int.tryParse(params['page'] ?? '') ?? 0;
    if (page < 0) page = 0;
    var sort = params['sort'] ?? 'download';
    var q = params['q'];

    final operator = await _authenticateOperator(req);
    final isPrivileged =
        operator != null &&
        (operator.canPublish ||
            operator.role == 'admin' ||
            operator.role == 'developer');
    final isCustomer =
        operator != null && !isPrivileged && operator.userId != null;

    String? accessFilter;
    if (isCustomer && params.containsKey('access')) {
      final rawAccess = params['access']?.trim();
      if (rawAccess != 'active' && rawAccess != 'requestable') {
        return _badRequest('invalid access filter');
      }
      accessFilter = rawAccess;
    }

    String? requestedVisibility = params['visibility'];
    String? visibilityFilter;
    if (isPrivileged) {
      if (requestedVisibility != null &&
          requestedVisibility.trim().isNotEmpty) {
        visibilityFilter = requestedVisibility.trim() == 'all'
            ? null
            : requestedVisibility.trim();
      }
    } else {
      visibilityFilter = 'catalog';
    }

    String? keyword;
    String? uploader;
    String? dependency;

    if (q == null) {
    } else if (q.startsWith('email:')) {
      uploader = q.substring(6).trim();
    } else if (q.startsWith('dependency:')) {
      dependency = q.substring(11).trim();
    } else {
      keyword = q;
    }

    if (isCustomer && tokenStore != null) {
      // shortcut: visible catalog loads per customer request; counts and pages
      // truncate past 10000 packages.
      final allCatalog = await metaStore.queryPackages(
        size: 10000,
        page: 0,
        sort: sort,
        keyword: keyword,
        uploader: uploader,
        dependency: dependency,
        visibility: visibilityFilter,
      );
      final statuses = await tokenStore!.accessStatusFor(operator.userId!, [
        for (final pkg in allCatalog.packages) pkg.name,
      ]);

      var activeCount = 0;
      var requestableCount = 0;
      for (final pkg in allCatalog.packages) {
        final status = statuses[pkg.name] ?? 'none';
        if (status == 'active') {
          activeCount++;
        } else if (status == 'none') {
          requestableCount++;
        }
      }
      final counts = ListAccessCounts(
        all: allCatalog.packages.length,
        active: activeCount,
        requestable: requestableCount,
      );

      final filteredPackages = accessFilter == null
          ? allCatalog.packages
          : allCatalog.packages.where((pkg) {
              final status = statuses[pkg.name] ?? 'none';
              return accessFilter == 'active'
                  ? status == 'active'
                  : status == 'none';
            }).toList();

      final start = (page * size).clamp(0, filteredPackages.length);
      final end = (start + size).clamp(0, filteredPackages.length);
      final pagePackages = filteredPackages.sublist(start, end);

      final data = ListApi(filteredPackages.length, [
        for (final package in pagePackages)
          ListApiPackage(
            package.name,
            package.versions.last.pubspec['description'] as String?,
            getPackageTags(package.versions.last.pubspec),
            package.versions.last.version,
            package.updatedAt,
            visibility: package.visibility,
            access: statuses[package.name] ?? 'none',
          ),
      ], counts: counts);

      return _okWithJson({'data': data.toJson()});
    }

    final result = await metaStore.queryPackages(
      size: size,
      page: page,
      sort: sort,
      keyword: keyword,
      uploader: uploader,
      dependency: dependency,
      visibility: visibilityFilter,
    );

    var data = ListApi(result.count, [
      for (var package in result.packages)
        ListApiPackage(
          package.name,
          package.versions.last.pubspec['description'] as String?,
          getPackageTags(package.versions.last.pubspec),
          package.versions.last.version,
          package.updatedAt,
          visibility: package.visibility,
        ),
    ]);

    return _okWithJson({'data': data.toJson()});
  }

  @Route.get('/packages/<name>.json')
  Future<shelf.Response> getPackageVersions(
    shelf.Request req,
    String name,
  ) async {
    var package = await metaStore.queryPackage(name);
    if (package == null) {
      return _badRequest('package not exists', status: HttpStatus.notFound);
    }

    var versions = package.versions.map((v) => v.version).toList();
    versions.sort((a, b) {
      return semver.Version.prioritize(
        semver.Version.parse(b),
        semver.Version.parse(a),
      );
    });

    return _okWithJson({'name': name, 'versions': versions});
  }

  @Route.get('/webapi/package/<name>/<version>')
  Future<shelf.Response> getPackageDetail(
    shelf.Request req,
    String name,
    String version,
  ) async {
    var package = await metaStore.queryPackage(name);
    if (package == null) {
      return _okWithJson({'error': 'package not exists'});
    }

    final operator = await _authenticateOperator(req);
    final isAdminOrDeveloper =
        operator != null &&
        (operator.role == 'admin' || operator.role == 'developer');

    if (package.visibility == 'internal') {
      final isPrivileged =
          operator != null && (operator.canPublish || isAdminOrDeveloper);
      if (!isPrivileged) {
        return _okWithJson({'error': 'package not exists'});
      }
    }

    AviaryVersion? packageVersion;
    if (version == 'latest') {
      packageVersion = package.versions.last;
    } else {
      packageVersion = package.versions.firstWhereOrNull(
        (item) => item.version == version,
      );
    }
    if (packageVersion == null) {
      return _okWithJson({'error': 'version not exists'});
    }

    var versions = package.versions
        .map((v) => DetailViewVersion(v.version, v.createdAt))
        .toList();
    versions.sort((a, b) {
      return semver.Version.prioritize(
        semver.Version.parse(b.version),
        semver.Version.parse(a.version),
      );
    });

    var pubspec = packageVersion.pubspec;
    List<String?> authors;
    if (pubspec['author'] != null) {
      authors = RegExp(
        r'<(.*?)>',
      ).allMatches(pubspec['author']).map((match) => match.group(1)).toList();
    } else if (pubspec['authors'] != null) {
      authors = (pubspec['authors'] as List)
          .map((author) => RegExp(r'<(.*?)>').firstMatch(author)!.group(1))
          .toList();
    } else {
      authors = [];
    }

    var depMap = (pubspec['dependencies'] as Map? ?? {}).cast<String, String>();

    bool isSubscribed = false;
    String? subscriptionTier;
    DateTime? subscriptionExpiresAt;

    if (operator != null) {
      if (isAdminOrDeveloper) {
        isSubscribed = true;
        subscriptionTier = 'enterprise';
      } else if (operator.userId != null && tokenStore != null) {
        final subs = await tokenStore!.listSubscriptions(
          userId: operator.userId,
        );
        for (final sub in subs) {
          if ((sub.packageName == '*' || sub.packageName == package.name) &&
              sub.isActive) {
            isSubscribed = true;
            subscriptionTier = sub.tier;
            subscriptionExpiresAt = sub.expiresAt;
            break;
          }
        }
      }
    }

    var data = WebapiDetailView(
      package.name,
      packageVersion.version,
      packageVersion.pubspec['description'] ?? '',
      packageVersion.pubspec['homepage'] ?? '',
      isAdminOrDeveloper ? (package.uploaders ?? []) : [],
      packageVersion.createdAt,
      packageVersion.readme,
      packageVersion.changelog,
      versions,
      authors,
      depMap.keys.toList(),
      getPackageTags(packageVersion.pubspec),
      visibility: package.visibility,
      isSubscribed: isSubscribed,
      subscriptionTier: subscriptionTier,
      subscriptionExpiresAt: subscriptionExpiresAt,
    );

    return _okWithJson({'data': data.toJson()});
  }

  @Route.get('/admin/subscriptions')
  Future<shelf.Response> listSubscriptions(shelf.Request req) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManage = await _isOperatorAdmin(operator.ownerName);
    if (!canManage) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    if (tokenStore == null) {
      return _okWithJson({'data': []});
    }

    final userIdStr = req.requestedUri.queryParameters['userId'];
    final userId = userIdStr != null ? int.tryParse(userIdStr) : null;
    final packageName = req.requestedUri.queryParameters['package'];

    final subscriptions = await tokenStore!.listSubscriptions(
      userId: userId,
      packageName: packageName,
    );
    return _okWithJson({'data': subscriptions.map((s) => s.toJson()).toList()});
  }

  @Route.post('/admin/subscriptions')
  Future<shelf.Response> createSubscription(shelf.Request req) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManage = await _isOperatorAdmin(operator.ownerName);
    if (!canManage) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    if (tokenStore == null) {
      return _badRequest('token store not configured');
    }

    final bodyRaw = await req.readAsString();
    final body = bodyRaw.trim().isEmpty
        ? <String, dynamic>{}
        : (json.decode(bodyRaw) as Map<String, dynamic>);

    final userIdRaw = body['userId'];
    final userId = userIdRaw is int
        ? userIdRaw
        : int.tryParse(userIdRaw?.toString() ?? '');
    if (userId == null) {
      return _badRequest('userId is required');
    }

    final packageName = body['package']?.toString().trim();
    if (packageName == null || packageName.isEmpty) {
      return _badRequest('package is required');
    }

    final tier = body['tier']?.toString().trim() ?? 'enterprise';
    final status = body['status']?.toString().trim() ?? 'active';
    if (status != 'active' && status != 'requested') {
      return _badRequest("status must be 'active' or 'requested'");
    }

    final expiresAtStr = body['expiresAt']?.toString().trim();
    DateTime? expiresAt;
    if (expiresAtStr != null && expiresAtStr.isNotEmpty) {
      expiresAt = DateTime.tryParse(expiresAtStr);
      if (expiresAt == null) {
        return _badRequest('invalid expiresAt (ISO-8601 expected)');
      }
    }

    final targetUser = await tokenStore!.findUserById(userId);
    if (targetUser == null ||
        (targetUser.role != 'customer' && targetUser.role != 'client')) {
      return _badRequest('customer not found', status: HttpStatus.notFound);
    }

    final sub = await tokenStore!.setSubscription(
      userId: userId,
      packageName: packageName,
      tier: tier,
      status: status,
      expiresAt: expiresAt,
    );

    return _okWithJson({'data': sub.toJson()});
  }

  @Route.delete('/admin/subscriptions/<package>')
  Future<shelf.Response> revokeSubscription(
    shelf.Request req,
    String package,
  ) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManage = await _isOperatorAdmin(operator.ownerName);
    if (!canManage) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    if (tokenStore == null) {
      return _badRequest('token store not configured');
    }

    final userIdStr = req.requestedUri.queryParameters['userId'];
    final userId = userIdStr != null ? int.tryParse(userIdStr) : null;
    if (userId == null) {
      return _badRequest('userId query parameter is required');
    }

    final revoked = await tokenStore!.revokeSubscription(
      userId: userId,
      packageName: package,
    );

    return _okWithJson({
      'data': {'revoked': revoked},
    });
  }

  @Route.post('/webapi/packages/<name>/request-access')
  Future<shelf.Response> requestPackageAccess(
    shelf.Request req,
    String name,
  ) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    if (tokenStore == null) return _badRequest('token store not configured');

    if (operator.userId == null) {
      return _badRequest('unable to identify user');
    }

    final bodyRaw = await req.readAsString();
    final body = bodyRaw.trim().isEmpty
        ? <String, dynamic>{}
        : (json.decode(bodyRaw) as Map<String, dynamic>);
    final notes = body['notes']?.toString();

    final request = await tokenStore!.createAccessRequest(
      userId: operator.userId!,
      packageName: name,
      notes: notes,
    );

    return _okWithJson({'data': request.toJson()});
  }

  @Route.get('/admin/access-requests')
  Future<shelf.Response> listAccessRequests(shelf.Request req) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManage = await _isOperatorAdmin(operator.ownerName);
    if (!canManage) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }

    if (tokenStore == null) {
      return _okWithJson({'data': []});
    }

    final status = req.requestedUri.queryParameters['status'];
    final requests = await tokenStore!.listAccessRequests(status: status);
    return _okWithJson({'data': requests.map((r) => r.toJson()).toList()});
  }

  @Route.post('/admin/access-requests/<id>/approve')
  Future<shelf.Response> approveAccessRequest(
    shelf.Request req,
    String id,
  ) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManage = await _isOperatorAdmin(operator.ownerName);
    if (!canManage) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }
    if (tokenStore == null) {
      return _badRequest('Token store unavailable.');
    }

    final requestId = int.tryParse(id);
    if (requestId == null) return _badRequest('Invalid request id: $id');

    String tier = 'enterprise';
    DateTime? expiresAt;

    final bodyRaw = await req.readAsString();
    final body = bodyRaw.trim().isEmpty
        ? <String, dynamic>{}
        : (json.decode(bodyRaw) as Map<String, dynamic>);
    if (body.isNotEmpty) {
      if (body['tier'] is String &&
          (body['tier'] as String).trim().isNotEmpty) {
        tier = (body['tier'] as String).trim().toLowerCase();
      }
      if (body['duration_days'] is num) {
        final days = (body['duration_days'] as num).toInt();
        if (days > 0) {
          expiresAt = DateTime.now().toUtc().add(Duration(days: days));
        }
      } else if (body['expires_at'] is String) {
        expiresAt = DateTime.tryParse(body['expires_at'] as String)?.toUtc();
      }
    }
    expiresAt ??= DateTime.now().toUtc().add(const Duration(days: 365));

    final updated = await tokenStore!.resolveAccessRequest(
      id: requestId,
      status: 'approved',
      tier: tier,
      expiresAt: expiresAt,
    );

    if (updated == null) {
      return _badRequest(
        'Access request $id not found or already resolved.',
        status: HttpStatus.notFound,
      );
    }

    return _okWithJson({
      'data': {'status': 'approved', 'request': updated.toJson()},
    });
  }

  @Route.post('/admin/access-requests/<id>/decline')
  Future<shelf.Response> declineAccessRequest(
    shelf.Request req,
    String id,
  ) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManage = await _isOperatorAdmin(operator.ownerName);
    if (!canManage) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }
    if (tokenStore == null) {
      return _badRequest('Token store unavailable.');
    }

    final requestId = int.tryParse(id);
    if (requestId == null) return _badRequest('Invalid request id: $id');

    final updated = await tokenStore!.resolveAccessRequest(
      id: requestId,
      status: 'declined',
    );

    if (updated == null) {
      return _badRequest(
        'Access request $id not found or already resolved.',
        status: HttpStatus.notFound,
      );
    }

    return _okWithJson({
      'data': {'status': 'declined', 'request': updated.toJson()},
    });
  }

  @Route.get('/admin/stats')
  Future<shelf.Response> getAdminStats(shelf.Request req) async {
    final operator = await _authenticateOperator(req);
    if (operator == null) return _unauthorized();
    final canManage = await _isOperatorAdmin(operator.ownerName);
    if (!canManage) {
      return _badRequest('no permission', status: HttpStatus.forbidden);
    }
    if (tokenStore == null) {
      return _okWithJson({
        'data': {
          'pending_approvals': 0,
          'active_subscriptions': 0,
          'total_packages': 0,
        },
      });
    }

    final stats = await tokenStore!.getAdminStats();
    return _okWithJson({'data': stats});
  }

  @Route.get('/')
  @Route.get('/packages')
  @Route.get('/packages/<name>')
  @Route.get('/packages/<name>/versions/<version>')
  @Route.get('/admin')
  @Route.get('/tokens')
  @Route.get('/admin/tokens')
  @Route.get('/login')
  Future<shelf.Response> indexHtml(shelf.Request req) async {
    final webAsset = await _serveWebAsset('index.html');
    if (webAsset != null) return webAsset;
    return shelf.Response.ok(
      index_html.content,
      headers: {HttpHeaders.contentTypeHeader: ContentType.html.mimeType},
    );
  }

  @Route.get('/main.dart.js')
  Future<shelf.Response> mainDartJs(shelf.Request req) async {
    final webAsset = await _serveWebAsset('main.dart.js');
    if (webAsset != null) return webAsset;
    return shelf.Response.ok(
      main_dart_js.content,
      headers: {HttpHeaders.contentTypeHeader: 'text/javascript'},
    );
  }

  String _getBadgeUrl(
    String label,
    String message,
    String color,
    Map<String, String> queryParameters,
  ) {
    var badgeUri = Uri.parse('https://img.shields.io/static/v1');
    return Uri(
      scheme: badgeUri.scheme,
      host: badgeUri.host,
      path: badgeUri.path,
      queryParameters: {
        'label': label,
        'message': message,
        'color': color,
        ...queryParameters,
      },
    ).toString();
  }

  @Route.get('/badge/<type>/<name>')
  Future<shelf.Response> badge(
    shelf.Request req,
    String type,
    String name,
  ) async {
    var queryParameters = req.requestedUri.queryParameters;
    var package = await metaStore.queryPackage(name);
    if (package == null) {
      return shelf.Response.notFound('Not found');
    }

    switch (type) {
      case 'v':
        var latest = semver.Version.primary(
          package.versions
              .map((pv) => semver.Version.parse(pv.version))
              .toList(),
        );

        var color = latest.major == 0 ? 'orange' : 'blue';

        return shelf.Response.found(
          _getBadgeUrl('aviary', latest.toString(), color, queryParameters),
        );
      case 'd':
        return shelf.Response.found(
          _getBadgeUrl(
            'downloads',
            package.download.toString(),
            'blue',
            queryParameters,
          ),
        );
      default:
        return shelf.Response.notFound('Not found');
    }
  }
}

enum _ProtectedResourceKind { download, metadata }

class _ProtectedResource {
  final _ProtectedResourceKind kind;
  final String packageName;
  final String version;

  _ProtectedResource({
    required this.kind,
    required this.packageName,
    required this.version,
  });
}

class _OperatorIdentity {
  final String ownerName;
  final String? token;
  final String? role;
  final bool canPublish;
  final int? userId;

  _OperatorIdentity({
    required this.ownerName,
    required this.token,
    this.role,
    this.canPublish = false,
    this.userId,
  });
}

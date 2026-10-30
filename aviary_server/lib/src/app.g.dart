// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app.dart';

// **************************************************************************
// ShelfRouterGenerator
// **************************************************************************

Router _$AppRouter(App service) {
  final router = Router();
  router.add('GET', r'/api/packages/<name>', service.getVersions);
  router.add(
    'GET',
    r'/api/packages/<name>/versions/<version>',
    service.getVersion,
  );
  router.add(
    'GET',
    r'/packages/<name>/versions/<version>.tar.gz',
    service.download,
  );
  router.add('GET', r'/api/packages/versions/new', service.getUploadUrl);
  router.add('POST', r'/api/packages/versions/newUpload', service.upload);
  router.add(
    'GET',
    r'/api/packages/versions/newUploadFinish',
    service.uploadFinish,
  );
  router.add('POST', r'/api/packages/<name>/uploaders', service.addUploader);
  router.add(
    'DELETE',
    r'/api/packages/<name>/uploaders/<email>',
    service.removeUploader,
  );
  router.add('POST', r'/auth/login', service.login);
  router.add('GET', r'/auth/me', service.me);
  router.add('POST', r'/auth/logout', service.logout);
  router.add('POST', r'/admin/tokens', service.createToken);
  router.add('GET', r'/admin/tokens/me', service.listMyTokens);
  router.add('POST', r'/admin/tokens/<id>/revoke', service.revokeToken);
  router.add('GET', r'/admin/downloads', service.listDownloads);
  router.add('GET', r'/admin/users', service.listUsers);
  router.add('POST', r'/admin/users/<id>/disable', service.disableUser);
  router.add('POST', r'/admin/users/<id>/enable', service.enableUser);
  router.add('POST', r'/admin/users', service.createUser);
  router.add(
    'PATCH',
    r'/admin/packages/<name>/visibility',
    service.updatePackageVisibility,
  );
  router.add('GET', r'/webapi/packages', service.getPackages);
  router.add('GET', r'/packages/<name>.json', service.getPackageVersions);
  router.add(
    'GET',
    r'/webapi/package/<name>/<version>',
    service.getPackageDetail,
  );
  router.add('GET', r'/admin/subscriptions', service.listSubscriptions);
  router.add('POST', r'/admin/subscriptions', service.createSubscription);
  router.add(
    'DELETE',
    r'/admin/subscriptions/<package>',
    service.revokeSubscription,
  );
  router.add(
    'POST',
    r'/webapi/packages/<name>/request-access',
    service.requestPackageAccess,
  );
  router.add('GET', r'/admin/access-requests', service.listAccessRequests);
  router.add(
    'POST',
    r'/admin/access-requests/<id>/approve',
    service.approveAccessRequest,
  );
  router.add(
    'POST',
    r'/admin/access-requests/<id>/decline',
    service.declineAccessRequest,
  );
  router.add('GET', r'/admin/stats', service.getAdminStats);
  router.add('GET', r'/', service.indexHtml);
  router.add('GET', r'/packages', service.indexHtml);
  router.add('GET', r'/packages/<name>', service.indexHtml);
  router.add('GET', r'/packages/<name>/versions/<version>', service.indexHtml);
  router.add('GET', r'/admin', service.indexHtml);
  router.add('GET', r'/tokens', service.indexHtml);
  router.add('GET', r'/admin/tokens', service.indexHtml);
  router.add('GET', r'/login', service.indexHtml);
  router.add('GET', r'/main.dart.js', service.mainDartJs);
  router.add('GET', r'/badge/<type>/<name>', service.badge);
  return router;
}

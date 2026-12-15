// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Aviary';

  @override
  String get notFound => 'Not found';

  @override
  String get searchPackages => 'Search packages';

  @override
  String get admin => 'Admin';

  @override
  String get login => 'Login';

  @override
  String get switchToDark => 'Switch to dark mode';

  @override
  String get switchToLight => 'Switch to light mode';

  @override
  String get privatePackages => 'Private packages';

  @override
  String searchResultsFor(Object query) {
    return 'Search results for \"$query\"';
  }

  @override
  String packageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count packages',
      one: '1 package',
    );
    return '$_temp0';
  }

  @override
  String get noDescription => 'No description';

  @override
  String get versions => 'Versions';

  @override
  String get pasteBearerToken => 'Paste bearer token for admin APIs.';

  @override
  String get bearerToken => 'Bearer token';

  @override
  String get enterBearerToken => 'Enter bearer token';

  @override
  String get invalidTokenUnauthorized => 'Invalid token or unauthorized';

  @override
  String get validating => 'Validating...';

  @override
  String get adminDashboard => 'Admin Dashboard';

  @override
  String get logout => 'Sign out';

  @override
  String sessionToken(Object token) {
    return 'Session: $token';
  }

  @override
  String get includeAllAdminOnly => 'Include all (admin only)';

  @override
  String get refresh => 'Refresh';

  @override
  String get createToken => 'Create Token';

  @override
  String get ownerNameOptional => 'owner_name (optional)';

  @override
  String get expiresAtOptional => 'expires_at (ISO-8601, optional)';

  @override
  String get createTokenCta => 'Create token';

  @override
  String get revokeToken => 'Revoke Token';

  @override
  String get tokenId => 'Token id';

  @override
  String get revoke => 'Revoke';

  @override
  String tokensHeading(int count) {
    return 'Tokens ($count)';
  }

  @override
  String downloadLogsHeading(int count) {
    return 'Download Logs ($count)';
  }

  @override
  String tokenCreated(Object token) {
    return 'Token created: $token';
  }

  @override
  String tokenRevoked(Object tokenId) {
    return 'Token revoked: $tokenId';
  }

  @override
  String get enterTokenIdToRevoke => 'Enter token id to revoke';

  @override
  String get id => 'id';

  @override
  String get owner => 'owner';

  @override
  String get status => 'status';

  @override
  String get createdAt => 'created_at';

  @override
  String get expiresAt => 'expires_at';

  @override
  String get lastUsedAt => 'last_used_at';

  @override
  String get token => 'token';

  @override
  String get package => 'package';

  @override
  String get version => 'version';

  @override
  String get timestamp => 'timestamp';

  @override
  String get ip => 'ip';

  @override
  String get packagesNav => 'Packages';

  @override
  String get tokensNav => 'Tokens';

  @override
  String get openMenu => 'Open menu';

  @override
  String get closeMenu => 'Close menu';

  @override
  String get packagesSubtitle =>
      'Everything in this registry. Pull a package with dart pub once your access is active.';

  @override
  String filterAll(int count) {
    return 'All $count';
  }

  @override
  String filterMyAccess(int count) {
    return 'My access $count';
  }

  @override
  String filterCanRequest(int count) {
    return 'Can request $count';
  }

  @override
  String get sortedByLastUpdated => 'Sorted by last updated';

  @override
  String get columnPackage => 'Package';

  @override
  String get columnLatest => 'Latest';

  @override
  String get columnUpdated => 'Updated';

  @override
  String get columnYourAccess => 'Your access';

  @override
  String get accessActive => 'Active';

  @override
  String get accessRequested => 'Requested';

  @override
  String get requestAccess => 'Request access';

  @override
  String get allPackages => 'All packages';

  @override
  String get installHeading => 'Install';

  @override
  String get copyCommand => 'Copy command';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get copyFailed => 'Select and copy';

  @override
  String get tabReadme => 'Readme';

  @override
  String tabVersionsCount(int count) {
    return 'Versions $count';
  }

  @override
  String get tabChangelog => 'Changelog';

  @override
  String get dartSdkLabel => 'Dart SDK';

  @override
  String get licenceLabel => 'Licence';

  @override
  String get uploadedByLabel => 'Uploaded by';

  @override
  String requestsWaitingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests waiting',
      one: '1 request waiting',
    );
    return '$_temp0';
  }

  @override
  String activeSubscriptionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count active subscriptions',
      one: '1 active subscription',
    );
    return '$_temp0';
  }

  @override
  String get accessRequestsHeading => 'Access requests';

  @override
  String get approve => 'Approve';

  @override
  String get approving => 'Approving';

  @override
  String get decline => 'Decline';

  @override
  String get visibilityHeading => 'Who can see each package';

  @override
  String get visibilitySubtitle =>
      'Catalog packages are listed for customers. Dependency packages resolve for dart pub but stay unlisted. Internal packages are for your team\'s tokens only.';

  @override
  String get columnVisibility => 'Visibility';

  @override
  String get tierCatalog => 'Catalog';

  @override
  String get tierDependency => 'Dependency';

  @override
  String get tierInternal => 'Internal';

  @override
  String get tokensSubtitle =>
      'Tokens let dart pub and CI download packages. Each token has the access of the person it belongs to.';

  @override
  String get issueTokenHeading => 'Issue a token';

  @override
  String get tokenNameLabel => 'Name';

  @override
  String get belongsToLabel => 'Belongs to';

  @override
  String get expiresLabel => 'Expires';

  @override
  String get issueTokenCta => 'Issue token';

  @override
  String get issueAnother => 'Issue another';

  @override
  String get copyToken => 'Copy token';

  @override
  String get tokenShownOnceWarning =>
      'Copy this token now. It won\'t be shown again.';

  @override
  String get columnName => 'Name';

  @override
  String get columnLastUsed => 'Last used';

  @override
  String get columnExpires => 'Expires';

  @override
  String get never => 'Never';

  @override
  String get signInToAviary => 'Sign in to Aviary';

  @override
  String get signInSubtitle =>
      'Use the account your registry admin set up for you.';

  @override
  String get emailLabel => 'Email';

  @override
  String get passwordLabel => 'Password';

  @override
  String get signInCta => 'Sign in';

  @override
  String get signInHelp =>
      'Forgot your password or need an account? Ask your registry admin.';

  @override
  String requestWants(Object user, Object package) {
    return '$user wants $package';
  }

  @override
  String get planEnterprise => 'Enterprise';

  @override
  String get planGrowth => 'Growth';

  @override
  String get planStarter => 'Starter';

  @override
  String durationDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String durationMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months',
      one: '1 month',
    );
    return '$_temp0';
  }

  @override
  String get adminNoPendingRequests => 'No pending access requests.';

  @override
  String get adminNoPackages => 'No packages yet.';

  @override
  String get adminLoadFailed => 'Failed to load admin data';

  @override
  String get tryAgain => 'Try again';

  @override
  String get sortedByDownloads => 'Sorted by downloads';

  @override
  String get sortedByName => 'Sorted alphabetically';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get requestAccessSubtitle =>
      'Submit an access entitlement request to your workspace administrator.';

  @override
  String get notesOptionalLabel => 'Notes (optional)';

  @override
  String get notesOptionalHint => 'e.g., Required for client migration';

  @override
  String get submitRequest => 'Submit request';

  @override
  String requestSubmitted(Object package) {
    return 'Access request submitted for $package';
  }

  @override
  String get requestSubmitFailed => 'Failed to submit access request';

  @override
  String get packageLoadFailed => 'Failed to load package';

  @override
  String publishedRelative(Object when) {
    return 'Published $when';
  }

  @override
  String noReadme(Object package) {
    return 'No readme provided for $package.';
  }

  @override
  String noChangelog(Object package) {
    return 'No changelog provided for $package.';
  }

  @override
  String get platformTeam => 'Platform team';

  @override
  String firstTimeTokenHint(Object url) {
    return 'First time on this machine? Add your token once with dart pub token add $url';
  }

  @override
  String get tokenHelpPublish => 'Tokens can download and publish packages.';

  @override
  String get tokenHelpDownload =>
      'Download-only token. Requires an active subscription.';

  @override
  String get adminNoTokens => 'No tokens yet.';

  @override
  String userDisabled(Object id) {
    return '$id disabled';
  }

  @override
  String get approveFailed => 'Failed to approve access request.';

  @override
  String get declineFailed => 'Failed to decline access request.';

  @override
  String get visibilityUpdateFailed => 'Failed to update package visibility.';

  @override
  String revokeConfirmTitle(Object name) {
    return 'Revoke $name?';
  }

  @override
  String get revokeConfirmBody =>
      'Anything using this token stops working right away.';

  @override
  String get cancel => 'Cancel';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get accountRoleAdmin => 'Admin account';

  @override
  String get accountRoleDeveloper => 'Developer account';

  @override
  String get accountRoleCustomer => 'Customer account';

  @override
  String get footerName => 'Aviary private registry';

  @override
  String get timeJustNow => 'just now';

  @override
  String get timeYesterday => 'yesterday';

  @override
  String timeMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String timeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String timeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String timeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks ago',
      one: '1 week ago',
    );
    return '$_temp0';
  }

  @override
  String timeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months ago',
      one: '1 month ago',
    );
    return '$_temp0';
  }

  @override
  String timeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years ago',
      one: '1 year ago',
    );
    return '$_temp0';
  }

  @override
  String get loginErrorEmptyCredentials => 'Enter both email and password.';

  @override
  String get loginErrorInvalidCredentials => 'Invalid email or password.';

  @override
  String get loginErrorEmptyToken => 'Enter a token.';

  @override
  String get loginErrorInvalidToken => 'Invalid token.';
}

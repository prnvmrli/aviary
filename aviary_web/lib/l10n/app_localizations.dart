import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Aviary'**
  String get appTitle;

  /// No description provided for @notFound.
  ///
  /// In en, this message translates to:
  /// **'Not found'**
  String get notFound;

  /// No description provided for @searchPackages.
  ///
  /// In en, this message translates to:
  /// **'Search packages'**
  String get searchPackages;

  /// No description provided for @admin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get admin;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get login;

  /// No description provided for @switchToDark.
  ///
  /// In en, this message translates to:
  /// **'Switch to dark mode'**
  String get switchToDark;

  /// No description provided for @switchToLight.
  ///
  /// In en, this message translates to:
  /// **'Switch to light mode'**
  String get switchToLight;

  /// No description provided for @privatePackages.
  ///
  /// In en, this message translates to:
  /// **'Private packages'**
  String get privatePackages;

  /// No description provided for @searchResultsFor.
  ///
  /// In en, this message translates to:
  /// **'Search results for \"{query}\"'**
  String searchResultsFor(Object query);

  /// No description provided for @packageCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 package} other{{count} packages}}'**
  String packageCount(int count);

  /// No description provided for @noDescription.
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get noDescription;

  /// No description provided for @versions.
  ///
  /// In en, this message translates to:
  /// **'Versions'**
  String get versions;

  /// No description provided for @pasteBearerToken.
  ///
  /// In en, this message translates to:
  /// **'Paste bearer token for admin APIs.'**
  String get pasteBearerToken;

  /// No description provided for @bearerToken.
  ///
  /// In en, this message translates to:
  /// **'Bearer token'**
  String get bearerToken;

  /// No description provided for @enterBearerToken.
  ///
  /// In en, this message translates to:
  /// **'Enter bearer token'**
  String get enterBearerToken;

  /// No description provided for @invalidTokenUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Invalid token or unauthorized'**
  String get invalidTokenUnauthorized;

  /// No description provided for @validating.
  ///
  /// In en, this message translates to:
  /// **'Validating...'**
  String get validating;

  /// No description provided for @adminDashboard.
  ///
  /// In en, this message translates to:
  /// **'Admin Dashboard'**
  String get adminDashboard;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get logout;

  /// No description provided for @sessionToken.
  ///
  /// In en, this message translates to:
  /// **'Session: {token}'**
  String sessionToken(Object token);

  /// No description provided for @includeAllAdminOnly.
  ///
  /// In en, this message translates to:
  /// **'Include all (admin only)'**
  String get includeAllAdminOnly;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @createToken.
  ///
  /// In en, this message translates to:
  /// **'Create Token'**
  String get createToken;

  /// No description provided for @ownerNameOptional.
  ///
  /// In en, this message translates to:
  /// **'owner_name (optional)'**
  String get ownerNameOptional;

  /// No description provided for @expiresAtOptional.
  ///
  /// In en, this message translates to:
  /// **'expires_at (ISO-8601, optional)'**
  String get expiresAtOptional;

  /// No description provided for @createTokenCta.
  ///
  /// In en, this message translates to:
  /// **'Create token'**
  String get createTokenCta;

  /// No description provided for @revokeToken.
  ///
  /// In en, this message translates to:
  /// **'Revoke Token'**
  String get revokeToken;

  /// No description provided for @tokenId.
  ///
  /// In en, this message translates to:
  /// **'Token id'**
  String get tokenId;

  /// No description provided for @revoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get revoke;

  /// No description provided for @tokensHeading.
  ///
  /// In en, this message translates to:
  /// **'Tokens ({count})'**
  String tokensHeading(int count);

  /// No description provided for @downloadLogsHeading.
  ///
  /// In en, this message translates to:
  /// **'Download Logs ({count})'**
  String downloadLogsHeading(int count);

  /// No description provided for @tokenCreated.
  ///
  /// In en, this message translates to:
  /// **'Token created: {token}'**
  String tokenCreated(Object token);

  /// No description provided for @tokenRevoked.
  ///
  /// In en, this message translates to:
  /// **'Token revoked: {tokenId}'**
  String tokenRevoked(Object tokenId);

  /// No description provided for @enterTokenIdToRevoke.
  ///
  /// In en, this message translates to:
  /// **'Enter token id to revoke'**
  String get enterTokenIdToRevoke;

  /// No description provided for @id.
  ///
  /// In en, this message translates to:
  /// **'id'**
  String get id;

  /// No description provided for @owner.
  ///
  /// In en, this message translates to:
  /// **'owner'**
  String get owner;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'status'**
  String get status;

  /// No description provided for @createdAt.
  ///
  /// In en, this message translates to:
  /// **'created_at'**
  String get createdAt;

  /// No description provided for @expiresAt.
  ///
  /// In en, this message translates to:
  /// **'expires_at'**
  String get expiresAt;

  /// No description provided for @lastUsedAt.
  ///
  /// In en, this message translates to:
  /// **'last_used_at'**
  String get lastUsedAt;

  /// No description provided for @token.
  ///
  /// In en, this message translates to:
  /// **'token'**
  String get token;

  /// No description provided for @package.
  ///
  /// In en, this message translates to:
  /// **'package'**
  String get package;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'version'**
  String get version;

  /// No description provided for @timestamp.
  ///
  /// In en, this message translates to:
  /// **'timestamp'**
  String get timestamp;

  /// No description provided for @ip.
  ///
  /// In en, this message translates to:
  /// **'ip'**
  String get ip;

  /// No description provided for @packagesNav.
  ///
  /// In en, this message translates to:
  /// **'Packages'**
  String get packagesNav;

  /// No description provided for @tokensNav.
  ///
  /// In en, this message translates to:
  /// **'Tokens'**
  String get tokensNav;

  /// No description provided for @openMenu.
  ///
  /// In en, this message translates to:
  /// **'Open menu'**
  String get openMenu;

  /// No description provided for @closeMenu.
  ///
  /// In en, this message translates to:
  /// **'Close menu'**
  String get closeMenu;

  /// No description provided for @packagesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Everything in this registry. Pull a package with dart pub once your access is active.'**
  String get packagesSubtitle;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String filterAll(int count);

  /// No description provided for @filterMyAccess.
  ///
  /// In en, this message translates to:
  /// **'My access {count}'**
  String filterMyAccess(int count);

  /// No description provided for @filterCanRequest.
  ///
  /// In en, this message translates to:
  /// **'Can request {count}'**
  String filterCanRequest(int count);

  /// No description provided for @sortedByLastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Sorted by last updated'**
  String get sortedByLastUpdated;

  /// No description provided for @columnPackage.
  ///
  /// In en, this message translates to:
  /// **'Package'**
  String get columnPackage;

  /// No description provided for @columnLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get columnLatest;

  /// No description provided for @columnUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get columnUpdated;

  /// No description provided for @columnYourAccess.
  ///
  /// In en, this message translates to:
  /// **'Your access'**
  String get columnYourAccess;

  /// No description provided for @accessActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get accessActive;

  /// No description provided for @accessRequested.
  ///
  /// In en, this message translates to:
  /// **'Requested'**
  String get accessRequested;

  /// No description provided for @requestAccess.
  ///
  /// In en, this message translates to:
  /// **'Request access'**
  String get requestAccess;

  /// No description provided for @allPackages.
  ///
  /// In en, this message translates to:
  /// **'All packages'**
  String get allPackages;

  /// No description provided for @installHeading.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get installHeading;

  /// No description provided for @copyCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get copyCommand;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @copyFailed.
  ///
  /// In en, this message translates to:
  /// **'Select and copy'**
  String get copyFailed;

  /// No description provided for @tabReadme.
  ///
  /// In en, this message translates to:
  /// **'Readme'**
  String get tabReadme;

  /// No description provided for @tabVersionsCount.
  ///
  /// In en, this message translates to:
  /// **'Versions {count}'**
  String tabVersionsCount(int count);

  /// No description provided for @tabChangelog.
  ///
  /// In en, this message translates to:
  /// **'Changelog'**
  String get tabChangelog;

  /// No description provided for @dartSdkLabel.
  ///
  /// In en, this message translates to:
  /// **'Dart SDK'**
  String get dartSdkLabel;

  /// No description provided for @licenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Licence'**
  String get licenceLabel;

  /// No description provided for @uploadedByLabel.
  ///
  /// In en, this message translates to:
  /// **'Uploaded by'**
  String get uploadedByLabel;

  /// No description provided for @requestsWaitingCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 request waiting} other{{count} requests waiting}}'**
  String requestsWaitingCount(int count);

  /// No description provided for @activeSubscriptionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 active subscription} other{{count} active subscriptions}}'**
  String activeSubscriptionsCount(int count);

  /// No description provided for @accessRequestsHeading.
  ///
  /// In en, this message translates to:
  /// **'Access requests'**
  String get accessRequestsHeading;

  /// No description provided for @approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approve;

  /// No description provided for @approving.
  ///
  /// In en, this message translates to:
  /// **'Approving'**
  String get approving;

  /// No description provided for @decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get decline;

  /// No description provided for @visibilityHeading.
  ///
  /// In en, this message translates to:
  /// **'Who can see each package'**
  String get visibilityHeading;

  /// No description provided for @visibilitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Catalog packages are listed for customers. Dependency packages resolve for dart pub but stay unlisted. Internal packages are for your team\'s tokens only.'**
  String get visibilitySubtitle;

  /// No description provided for @columnVisibility.
  ///
  /// In en, this message translates to:
  /// **'Visibility'**
  String get columnVisibility;

  /// No description provided for @tierCatalog.
  ///
  /// In en, this message translates to:
  /// **'Catalog'**
  String get tierCatalog;

  /// No description provided for @tierDependency.
  ///
  /// In en, this message translates to:
  /// **'Dependency'**
  String get tierDependency;

  /// No description provided for @tierInternal.
  ///
  /// In en, this message translates to:
  /// **'Internal'**
  String get tierInternal;

  /// No description provided for @tokensSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tokens let dart pub and CI download packages. Each token has the access of the person it belongs to.'**
  String get tokensSubtitle;

  /// No description provided for @issueTokenHeading.
  ///
  /// In en, this message translates to:
  /// **'Issue a token'**
  String get issueTokenHeading;

  /// No description provided for @tokenNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get tokenNameLabel;

  /// No description provided for @belongsToLabel.
  ///
  /// In en, this message translates to:
  /// **'Belongs to'**
  String get belongsToLabel;

  /// No description provided for @expiresLabel.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get expiresLabel;

  /// No description provided for @issueTokenCta.
  ///
  /// In en, this message translates to:
  /// **'Issue token'**
  String get issueTokenCta;

  /// No description provided for @issueAnother.
  ///
  /// In en, this message translates to:
  /// **'Issue another'**
  String get issueAnother;

  /// No description provided for @copyToken.
  ///
  /// In en, this message translates to:
  /// **'Copy token'**
  String get copyToken;

  /// No description provided for @tokenShownOnceWarning.
  ///
  /// In en, this message translates to:
  /// **'Copy this token now. It won\'t be shown again.'**
  String get tokenShownOnceWarning;

  /// No description provided for @columnName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get columnName;

  /// No description provided for @columnLastUsed.
  ///
  /// In en, this message translates to:
  /// **'Last used'**
  String get columnLastUsed;

  /// No description provided for @columnExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get columnExpires;

  /// No description provided for @never.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get never;

  /// No description provided for @signInToAviary.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Aviary'**
  String get signInToAviary;

  /// No description provided for @signInSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use the account your registry admin set up for you.'**
  String get signInSubtitle;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @signInCta.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInCta;

  /// No description provided for @signInHelp.
  ///
  /// In en, this message translates to:
  /// **'Forgot your password or need an account? Ask your registry admin.'**
  String get signInHelp;

  /// No description provided for @requestWants.
  ///
  /// In en, this message translates to:
  /// **'{user} wants {package}'**
  String requestWants(Object user, Object package);

  /// No description provided for @planEnterprise.
  ///
  /// In en, this message translates to:
  /// **'Enterprise'**
  String get planEnterprise;

  /// No description provided for @planGrowth.
  ///
  /// In en, this message translates to:
  /// **'Growth'**
  String get planGrowth;

  /// No description provided for @planStarter.
  ///
  /// In en, this message translates to:
  /// **'Starter'**
  String get planStarter;

  /// No description provided for @durationDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String durationDays(int count);

  /// No description provided for @durationMonths.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 month} other{{count} months}}'**
  String durationMonths(int count);

  /// No description provided for @adminNoPendingRequests.
  ///
  /// In en, this message translates to:
  /// **'No pending access requests.'**
  String get adminNoPendingRequests;

  /// No description provided for @adminNoPackages.
  ///
  /// In en, this message translates to:
  /// **'No packages yet.'**
  String get adminNoPackages;

  /// No description provided for @adminLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load admin data'**
  String get adminLoadFailed;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @sortedByDownloads.
  ///
  /// In en, this message translates to:
  /// **'Sorted by downloads'**
  String get sortedByDownloads;

  /// No description provided for @sortedByName.
  ///
  /// In en, this message translates to:
  /// **'Sorted alphabetically'**
  String get sortedByName;

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get clearFilters;

  /// No description provided for @requestAccessSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Submit an access entitlement request to your workspace administrator.'**
  String get requestAccessSubtitle;

  /// No description provided for @notesOptionalLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes (optional)'**
  String get notesOptionalLabel;

  /// No description provided for @notesOptionalHint.
  ///
  /// In en, this message translates to:
  /// **'e.g., Required for client migration'**
  String get notesOptionalHint;

  /// No description provided for @submitRequest.
  ///
  /// In en, this message translates to:
  /// **'Submit request'**
  String get submitRequest;

  /// No description provided for @requestSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Access request submitted for {package}'**
  String requestSubmitted(Object package);

  /// No description provided for @requestSubmitFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to submit access request'**
  String get requestSubmitFailed;

  /// No description provided for @packageLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load package'**
  String get packageLoadFailed;

  /// No description provided for @publishedRelative.
  ///
  /// In en, this message translates to:
  /// **'Published {when}'**
  String publishedRelative(Object when);

  /// No description provided for @noReadme.
  ///
  /// In en, this message translates to:
  /// **'No readme provided for {package}.'**
  String noReadme(Object package);

  /// No description provided for @noChangelog.
  ///
  /// In en, this message translates to:
  /// **'No changelog provided for {package}.'**
  String noChangelog(Object package);

  /// No description provided for @platformTeam.
  ///
  /// In en, this message translates to:
  /// **'Platform team'**
  String get platformTeam;

  /// No description provided for @firstTimeTokenHint.
  ///
  /// In en, this message translates to:
  /// **'First time on this machine? Add your token once with dart pub token add {url}'**
  String firstTimeTokenHint(Object url);

  /// No description provided for @tokenHelpPublish.
  ///
  /// In en, this message translates to:
  /// **'Tokens can download and publish packages.'**
  String get tokenHelpPublish;

  /// No description provided for @tokenHelpDownload.
  ///
  /// In en, this message translates to:
  /// **'Download-only token. Requires an active subscription.'**
  String get tokenHelpDownload;

  /// No description provided for @adminNoTokens.
  ///
  /// In en, this message translates to:
  /// **'No tokens yet.'**
  String get adminNoTokens;

  /// No description provided for @userDisabled.
  ///
  /// In en, this message translates to:
  /// **'{id} disabled'**
  String userDisabled(Object id);

  /// No description provided for @approveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to approve access request.'**
  String get approveFailed;

  /// No description provided for @declineFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to decline access request.'**
  String get declineFailed;

  /// No description provided for @visibilityUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update package visibility.'**
  String get visibilityUpdateFailed;

  /// No description provided for @revokeConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Revoke {name}?'**
  String revokeConfirmTitle(Object name);

  /// No description provided for @revokeConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Anything using this token stops working right away.'**
  String get revokeConfirmBody;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @accountRoleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin account'**
  String get accountRoleAdmin;

  /// No description provided for @accountRoleDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Developer account'**
  String get accountRoleDeveloper;

  /// No description provided for @accountRoleCustomer.
  ///
  /// In en, this message translates to:
  /// **'Customer account'**
  String get accountRoleCustomer;

  /// No description provided for @footerName.
  ///
  /// In en, this message translates to:
  /// **'Aviary private registry'**
  String get footerName;

  /// No description provided for @timeJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get timeJustNow;

  /// No description provided for @timeYesterday.
  ///
  /// In en, this message translates to:
  /// **'yesterday'**
  String get timeYesterday;

  /// No description provided for @timeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute ago} other{{count} minutes ago}}'**
  String timeMinutesAgo(int count);

  /// No description provided for @timeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String timeHoursAgo(int count);

  /// No description provided for @timeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day ago} other{{count} days ago}}'**
  String timeDaysAgo(int count);

  /// No description provided for @timeWeeksAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 week ago} other{{count} weeks ago}}'**
  String timeWeeksAgo(int count);

  /// No description provided for @timeMonthsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 month ago} other{{count} months ago}}'**
  String timeMonthsAgo(int count);

  /// No description provided for @timeYearsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 year ago} other{{count} years ago}}'**
  String timeYearsAgo(int count);

  /// No description provided for @loginErrorEmptyCredentials.
  ///
  /// In en, this message translates to:
  /// **'Enter both email and password.'**
  String get loginErrorEmptyCredentials;

  /// No description provided for @loginErrorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password.'**
  String get loginErrorInvalidCredentials;

  /// No description provided for @loginErrorEmptyToken.
  ///
  /// In en, this message translates to:
  /// **'Enter a token.'**
  String get loginErrorEmptyToken;

  /// No description provided for @loginErrorInvalidToken.
  ///
  /// In en, this message translates to:
  /// **'Invalid token.'**
  String get loginErrorInvalidToken;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

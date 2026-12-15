import '../../../l10n/app_localizations.dart';

/// "3 days ago", "1 week ago": the one relative-time format every page uses,
/// worded like the mocks. A time in the future (clock skew) reads "just now".
String relativeTime(AppLocalizations l10n, DateTime then, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(then);
  if (diff.inMinutes < 1) return l10n.timeJustNow;
  if (diff.inHours < 1) return l10n.timeMinutesAgo(diff.inMinutes);
  if (diff.inDays < 1) return l10n.timeHoursAgo(diff.inHours);
  if (diff.inDays == 1) return l10n.timeYesterday;
  if (diff.inDays < 7) return l10n.timeDaysAgo(diff.inDays);
  if (diff.inDays < 30) return l10n.timeWeeksAgo(diff.inDays ~/ 7);
  if (diff.inDays < 365) return l10n.timeMonthsAgo(diff.inDays ~/ 30);
  return l10n.timeYearsAgo(diff.inDays ~/ 365);
}

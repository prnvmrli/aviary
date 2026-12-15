import 'package:aviary_web/l10n/app_localizations.dart';
import 'package:aviary_web/src/shared/format/relative_time.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  final now = DateTime.utc(2026, 12, 15, 12);

  String ago(Duration d) => relativeTime(l10n, now.subtract(d), now: now);

  test('relativeTime reads like the mocks', () {
    expect(ago(const Duration(seconds: 30)), 'just now');
    expect(ago(const Duration(minutes: 1)), '1 minute ago');
    expect(ago(const Duration(minutes: 5)), '5 minutes ago');
    expect(ago(const Duration(hours: 1)), '1 hour ago');
    expect(ago(const Duration(hours: 3)), '3 hours ago');
    expect(ago(const Duration(days: 1)), 'yesterday');
    expect(ago(const Duration(days: 3)), '3 days ago');
    expect(ago(const Duration(days: 7)), '1 week ago');
    expect(ago(const Duration(days: 21)), '3 weeks ago');
    expect(ago(const Duration(days: 45)), '1 month ago');
    expect(ago(const Duration(days: 400)), '1 year ago');
  });

  test('a time slightly in the future (clock skew) reads as just now', () {
    expect(ago(const Duration(minutes: -2)), 'just now');
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

Future<ProcessResult> _runBin(String scriptPath, List<String> args) async {
  final env = Map<String, String>.from(Platform.environment)
    ..remove('AVIARY_DATABASE_URL');
  final process = await Process.start(Platform.resolvedExecutable, [
    'run',
    scriptPath,
    ...args,
  ], environment: env);
  final stdoutFuture = process.stdout.transform(utf8.decoder).join();
  final stderrFuture = process.stderr.transform(utf8.decoder).join();
  final exitCode = await process.exitCode.timeout(
    const Duration(seconds: 10),
    onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      throw TimeoutException('$scriptPath timed out');
    },
  );
  return ProcessResult(
    process.pid,
    exitCode,
    await stdoutFuture,
    await stderrFuture,
  );
}

void main() {
  test(
    'bin/aviary.dart exits 64 with error and usage on stderr when no database is configured',
    () async {
      final result = await _runBin('bin/aviary.dart', []);

      expect(result.exitCode, 64);
      expect(result.stderr.toString(), contains('--database'));
      expect(result.stderr.toString(), contains('AVIARY_DATABASE_URL'));
      expect(result.stderr.toString(), contains('Usage:'));
    },
  );

  test(
    'bin/seed.dart exits 64 on stderr without connecting when host is remote',
    () async {
      final result = await _runBin('bin/seed.dart', [
        '--database',
        'postgresql://postgres:postgres@prod.example.com:5432/dart_pub',
      ]);

      expect(result.exitCode, 64);
      expect(result.stderr.toString(), contains('prod.example.com'));
      expect(
        result.stdout.toString(),
        isNot(contains('Connecting to database')),
      );
    },
  );
}

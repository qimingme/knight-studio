import 'dart:async';
import 'dart:io';

import 'package:chess_studio/library.dart';
import 'package:chess_studio/updates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pub_semver/pub_semver.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('App and release versions use the same numeric components', () async {
    final current = Version.parse(await appVersion());
    expect(current.build, isEmpty);
    expect(releaseVersion(Uri.parse('$releasesUrl/tag/v$current')), current);
    expect(releaseVersion(Uri.parse(releasesUrl)), isNull);
    for (final location in [
      '$releasesUrl/tag/v1.0.0-rc.1',
      '$releasesUrl/tag/v1.1.0?next=other',
      'https://example.org/tag/v2.0.0',
      '$releasesUrl/tag/broken',
    ]) {
      expect(() => releaseVersion(Uri.parse(location)), throwsFormatException);
    }
  });

  test('Offline by default, coalesces requests and remembers update across restarts', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final library = Library(dir);
    final request = Completer<Version?>();
    int calls = 0;
    final updates = UpdateChecker(
      library,
      '1.9.9',
      fetch: () {
        calls++;
        return request.future;
      },
    );
    await updates.check(automatic: true);
    expect(calls, 0);
    updates.setAutomatic(true);
    await updates.check();
    expect(calls, 1);
    request.complete(Version(1, 10, 0));
    await Future<void>.delayed(Duration.zero);
    expect(updates.available, isTrue);
    final restored = await Library.read(dir);
    expect(restored.autoCheckUpdates, isTrue);
    final restart = UpdateChecker(restored, '1.9.9', fetch: updates.fetch);
    await restart.check(automatic: true);
    expect(calls, 1);
    expect(restart.available, isTrue);
    expect(UpdateChecker(restored, '1.10.0').available, isFalse);
    restored.lastUpdateCheck = DateTime.now().subtract(
      const Duration(hours: 25),
    );
    await restart.check(automatic: true);
    expect(calls, 2);
  });

  test('Offline errors are silent on startup and allow manual retry', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final lib = Library(dir)..autoCheckUpdates = true;
    int calls = 0;
    final checker = UpdateChecker(
      lib,
      '2.0.0',
      fetch: () async {
        if (++calls < 3) throw const SocketException('offline');
        return Version(1, 9, 9);
      },
    );
    await checker.check(automatic: true);
    await checker.check(automatic: true);
    expect(calls, 1);
    expect(checker.failed, isFalse);
    await checker.check();
    expect(checker.failed, isTrue);
    await checker.check();
    expect(checker.message, '已是最新版本');
    expect(checker.available, isFalse);
  });
}

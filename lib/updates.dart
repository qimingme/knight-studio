import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import 'library.dart';

const releasesUrl = 'https://github.com/qimingme/knight-studio/releases';

Future<String> appVersion() async {
  final spec = loadYaml(await rootBundle.loadString('pubspec.yaml'));
  return (spec['version'] as String).split('+').first;
}

// GitHub's latest stable release redirects to a tag. Inspect the location
// without following it or downloading release notes and binaries.
Version? releaseVersion(Uri location) {
  if (location == Uri.parse(releasesUrl)) return null;
  final tag = location.pathSegments.lastOrNull ?? '';
  if (!RegExp(r'^v[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(tag) ||
      location != Uri.parse('$releasesUrl/tag/$tag')) {
    throw const FormatException('Invalid release location');
  }
  return Version.parse(tag.substring(1));
}

Future<Version?> fetchRelease() async {
  final client = HttpClient()..userAgent = 'KnightStudio';
  final uri = Uri.parse('$releasesUrl/latest');
  Future<Version?> read() async {
    final request = await client.headUrl(uri);
    request.followRedirects = false;
    final response = await request.close();
    final location = response.headers.value(HttpHeaders.locationHeader);
    if (!response.isRedirect || location == null) {
      throw HttpException('GitHub HTTP ${response.statusCode}');
    }
    return releaseVersion(uri.resolve(location));
  }

  try {
    return await read().timeout(const Duration(seconds: 8));
  } finally {
    client.close(force: true);
  }
}

class UpdateChecker extends ChangeNotifier {
  UpdateChecker(this.library, String version, {this.fetch = fetchRelease})
    : current = Version.parse(version) {
    final cached = library.lastRelease;
    if (cached != null) {
      try {
        latest = Version.parse(cached);
      } on FormatException {
        library.lastRelease = null;
      }
    }
  }

  final Library library;
  final Version current;
  final Future<Version?> Function() fetch;
  Version? latest;
  bool checking = false;
  bool failed = false;
  bool _disposed = false;
  bool get available => latest != null && latest! > current;

  String get message {
    if (checking) return '正在检查更新…';
    if (failed) return '无法连接 GitHub，请稍后重试';
    if (available) return '发现新版本 $latest';
    if (latest != null) return '已是最新版本';
    if (_empty) return '暂无正式版本';
    return '通过 GitHub 检查正式版本';
  }

  bool _empty = false;

  void setAutomatic(bool enabled) {
    library.autoCheckUpdates = enabled;
    library.savePreferences();
    notifyListeners();
    if (enabled) unawaited(check(automatic: true));
  }

  Future<void> check({bool automatic = false}) async {
    if (checking || _disposed) return;
    final now = DateTime.now().toUtc();
    final last = library.lastUpdateCheck;
    if (automatic) {
      if (!library.autoCheckUpdates) return;
      if (last != null &&
          !now.isBefore(last) &&
          now.difference(last) < const Duration(days: 1)) {
        return;
      }
    }
    checking = true;
    failed = false;
    library.lastUpdateCheck = now;
    library.savePreferences();
    notifyListeners();
    try {
      final version = await fetch();
      if (_disposed || (automatic && !library.autoCheckUpdates)) return;
      latest = version;
      _empty = version == null;
      library.lastRelease = version?.toString();
      library.savePreferences();
    } on Exception {
      failed = !automatic;
    } finally {
      checking = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

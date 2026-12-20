import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _updateChannel = MethodChannel('com.weboscope/updater');
const _latestReleaseApi =
    'https://api.github.com/repos/D1spell-tech/weboscope/releases/latest';
const _lastCheckKey = 'updater_last_successful_check_ms';
const _checkInterval = Duration(hours: 24);
const _maxApkBytes = 250 * 1024 * 1024;

class InstalledAppVersion {
  const InstalledAppVersion({
    required this.versionName,
    required this.versionCode,
  });

  final String versionName;
  final int versionCode;
}

class AppUpdate {
  const AppUpdate({
    required this.tagName,
    required this.name,
    required this.versionName,
    required this.buildNumber,
    required this.downloadUrl,
    required this.expectedSha256,
    required this.sizeBytes,
    required this.releaseUrl,
    required this.notes,
  });

  final String tagName;
  final String name;
  final String versionName;
  final int buildNumber;
  final String downloadUrl;
  final String expectedSha256;
  final int sizeBytes;
  final String releaseUrl;
  final String notes;

  factory AppUpdate.fromJson(Map<String, dynamic> json) {
    if (json['draft'] == true || json['prerelease'] == true) {
      throw const FormatException('The latest release is not a stable release.');
    }

    final tagName = json['tag_name']?.toString() ?? '';
    final releaseName = json['name']?.toString().trim() ?? '';
    final body = json['body']?.toString() ?? '';
    final assets = (json['assets'] as List? ?? const [])
        .whereType<Map>()
        .map((asset) => Map<String, dynamic>.from(asset))
        .toList();

    final apk = assets.where((asset) => asset['name'] == 'app-release.apk');
    if (apk.isEmpty) {
      throw const FormatException('The release does not contain app-release.apk.');
    }

    final apkAsset = apk.first;
    final url = Uri.tryParse(apkAsset['browser_download_url']?.toString() ?? '');
    if (url == null ||
        url.scheme != 'https' ||
        url.host.toLowerCase() != 'github.com' ||
        !url.path.contains('/releases/download/')) {
      throw const FormatException('The APK download URL is not a trusted GitHub release URL.');
    }

    final releaseUrl =
        Uri.tryParse(json['html_url']?.toString() ?? '');
    if (releaseUrl == null ||
        releaseUrl.scheme != 'https' ||
        releaseUrl.host.toLowerCase() != 'github.com') {
      throw const FormatException('The release page URL is invalid.');
    }

    final digest = apkAsset['digest']?.toString() ?? '';
    final digestMatch = RegExp(r'^sha256:([a-fA-F0-9]{64})$').firstMatch(digest);
    if (digestMatch == null) {
      throw const FormatException('GitHub did not provide a valid SHA-256 digest for the APK.');
    }

    final bodyBuild = RegExp(
      r'Build number:\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(body);
    final tagBuild = RegExp(r'\+(\d+)$').firstMatch(tagName);
    final buildNumber = int.tryParse(
      bodyBuild?.group(1) ?? tagBuild?.group(1) ?? '',
    );
    if (buildNumber == null || buildNumber <= 0) {
      throw const FormatException('The release does not contain a valid Android build number.');
    }

    final versionMatch = RegExp(r'v?(\d+\.\d+\.\d+)').firstMatch(tagName);
    final versionName = versionMatch?.group(1) ?? tagName;

    return AppUpdate(
      tagName: tagName,
      name: releaseName.isEmpty ? tagName : releaseName,
      versionName: versionName,
      buildNumber: buildNumber,
      downloadUrl: url.toString(),
      expectedSha256: digestMatch.group(1)!.toLowerCase(),
      sizeBytes: (apkAsset['size'] as num?)?.toInt() ?? 0,
      releaseUrl: releaseUrl.toString(),
      notes: body.trim(),
    );
  }
}

class UpdateService {
  Future<InstalledAppVersion> getInstalledVersion() async {
    final info = await _updateChannel.invokeMapMethod<String, dynamic>('getAppInfo');
    final versionName = info?['versionName']?.toString();
    final versionCode = (info?['versionCode'] as num?)?.toInt();
    if (versionName == null || versionCode == null || versionCode <= 0) {
      throw const FormatException('Could not read the installed app version.');
    }
    return InstalledAppVersion(
      versionName: versionName,
      versionCode: versionCode,
    );
  }

  Future<AppUpdate?> checkForUpdate({bool force = false}) async {
    final preferences = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final lastCheck = preferences.getInt(_lastCheckKey);
    if (!force && lastCheck != null) {
      final elapsed = now.difference(DateTime.fromMillisecondsSinceEpoch(lastCheck));
      if (elapsed < _checkInterval) return null;
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client
          .getUrl(Uri.parse(_latestReleaseApi))
          .timeout(const Duration(seconds: 20));
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'Weboscope-Android-Updater');
      final response = await request.close().timeout(const Duration(seconds: 30));
      final body = await utf8.decoder.bind(response).join().timeout(
            const Duration(seconds: 30),
          );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'GitHub release check failed (HTTP ' + response.statusCode.toString() + ').',
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('GitHub returned an invalid release response.');
      }
      final release = AppUpdate.fromJson(Map<String, dynamic>.from(decoded));
      final installed = await getInstalledVersion();
      await preferences.setInt(_lastCheckKey, now.millisecondsSinceEpoch);
      return release.buildNumber > installed.versionCode ? release : null;
    } finally {
      client.close(force: true);
    }
  }

  Future<File> downloadApk(
    AppUpdate update, {
    required void Function(double progress) onProgress,
  }) async {
    final uri = Uri.tryParse(update.downloadUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != 'github.com') {
      throw const FormatException('The APK URL is invalid.');
    }
    if (update.sizeBytes > _maxApkBytes) {
      throw const FormatException('The APK exceeds the allowed download size.');
    }

    final directory = await getTemporaryDirectory();
    final file = File(
      directory.path +
          Platform.pathSeparator +
          'weboscope-update-' +
          update.buildNumber.toString() +
          '.apk',
    );
    if (await file.exists()) await file.delete();

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.userAgentHeader, 'Weboscope-Android-Updater');
      final response = await request.close().timeout(const Duration(seconds: 60));
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'APK download failed (HTTP ' + response.statusCode.toString() + ').',
        );
      }
      final expectedLength = response.contentLength;
      if (expectedLength > _maxApkBytes) {
        throw const FormatException('The APK exceeds the allowed download size.');
      }

      final sink = file.openWrite();
      var received = 0;
      try {
        await for (final chunk in response) {
          received += chunk.length;
          if (received > _maxApkBytes) {
            throw const FormatException('The APK exceeds the allowed download size.');
          }
          sink.add(chunk);
          if (expectedLength > 0) {
            onProgress((received / expectedLength).clamp(0.0, 1.0).toDouble());
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (received == 0 ||
          (expectedLength > 0 && received != expectedLength) ||
          (update.sizeBytes > 0 && received != update.sizeBytes)) {
        throw const FormatException('The downloaded APK has an unexpected file size.');
      }

      final actualHash = (await sha256.bind(file.openRead()).first).toString();
      if (actualHash != update.expectedSha256) {
        throw const FormatException('APK SHA-256 verification failed.');
      }
      onProgress(1.0);
      return file;
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> installApk(File apk) async {
    if (!await apk.exists() || !apk.path.toLowerCase().endsWith('.apk')) {
      throw const FormatException('The downloaded APK file is missing or invalid.');
    }
    return await _updateChannel.invokeMethod<String>(
          'installApk',
          <String, dynamic>{'path': apk.path},
        ) ??
        'unknown';
  }
}

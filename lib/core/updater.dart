import 'dart:async';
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
    if (update.sizeBytes <= 0 || update.sizeBytes > _maxApkBytes) {
      throw const FormatException('The APK size is missing or exceeds the allowed limit.');
    }

    final directory = await getTemporaryDirectory();
    final suffix = update.buildNumber.toString();
    final file = File(directory.path + Platform.pathSeparator +
        'weboscope-update-' + suffix + '.apk');
    final partial = File(directory.path + Platform.pathSeparator +
        'weboscope-update-' + suffix + '.apk.part');

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 25)
      ..idleTimeout = const Duration(seconds: 45);
    const maxAttempts = 6;
    try {
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        var offset = await partial.exists() ? await partial.length() : 0;
        if (offset > update.sizeBytes || offset > _maxApkBytes) {
          await partial.delete();
          offset = 0;
        }

        if (offset == update.sizeBytes) {
          final digest = (await sha256.bind(partial.openRead()).first).toString();
          if (digest == update.expectedSha256) {
            if (await file.exists()) await file.delete();
            return await partial.rename(file.path);
          }
          await partial.delete();
          throw const FormatException('APK SHA-256 verification failed.');
        }

        try {
          final request = await client.getUrl(uri).timeout(
                const Duration(seconds: 25),
              );
          request.headers
            ..set(HttpHeaders.userAgentHeader, 'Weboscope-Android-Updater')
            ..set(HttpHeaders.acceptEncodingHeader, 'identity');
          if (offset > 0) {
            request.headers.set(HttpHeaders.rangeHeader, 'bytes=' + offset.toString() + '-');
          }

          final response = await request.close().timeout(
                const Duration(seconds: 45),
              );
          var append = false;
          if (response.statusCode == HttpStatus.partialContent) {
            final range = response.headers.value(HttpHeaders.contentRangeHeader);
            final match = range == null
                ? null
                : RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(range);
            if (match == null ||
                int.parse(match.group(1)!) != offset ||
                int.parse(match.group(3)!) != update.sizeBytes) {
              await response.drain<void>();
              throw const FormatException('The server returned an invalid resume range.');
            }
            append = true;
          } else if (response.statusCode == HttpStatus.ok) {
            offset = 0;
          } else if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable) {
            await response.drain<void>();
            if (await partial.exists() && await partial.length() == update.sizeBytes) {
              final digest = (await sha256.bind(partial.openRead()).first).toString();
              if (digest == update.expectedSha256) {
                if (await file.exists()) await file.delete();
                return await partial.rename(file.path);
              }
            }
            await partial.delete();
            throw HttpException('The server rejected the resume range; restarting download.');
          } else {
            await response.drain<void>();
            throw HttpException(
              'APK download failed (HTTP ' + response.statusCode.toString() + ').',
            );
          }

          final expectedRemaining = update.sizeBytes - offset;
          if (response.contentLength > expectedRemaining ||
              response.contentLength > _maxApkBytes) {
            await response.drain<void>();
            throw const FormatException('The APK response exceeds the expected size.');
          }

          final sink = partial.openWrite(
            mode: append ? FileMode.append : FileMode.write,
          );
          var received = offset;
          try {
            await for (final chunk in response.timeout(const Duration(seconds: 45))) {
              received += chunk.length;
              if (received > update.sizeBytes || received > _maxApkBytes) {
                throw const FormatException('The APK exceeds the expected size.');
              }
              sink.add(chunk);
              onProgress((received / update.sizeBytes).clamp(0.0, 1.0).toDouble());
            }
            await sink.flush();
          } finally {
            await sink.close();
          }

          final actualLength = await partial.length();
          if (actualLength < update.sizeBytes) {
            throw const SocketException('The connection ended before the APK finished downloading.');
          }
          if (actualLength != update.sizeBytes) {
            await partial.delete();
            throw const FormatException('The downloaded APK has an unexpected file size.');
          }

          final actualHash = (await sha256.bind(partial.openRead()).first).toString();
          if (actualHash != update.expectedSha256) {
            await partial.delete();
            throw const FormatException('APK SHA-256 verification failed.');
          }
          if (await file.exists()) await file.delete();
          final completed = await partial.rename(file.path);
          onProgress(1.0);
          return completed;
        } on FormatException {
          rethrow;
        } catch (error) {
          if (attempt == maxAttempts) {
            throw HttpException(
              'Download could not be completed after ' +
                  maxAttempts.toString() + ' attempts. Partial data is kept for resume. ' +
                  error.toString(),
            );
          }
          final delaySeconds = 1 << (attempt - 1);
          await Future<void>.delayed(Duration(seconds: delaySeconds.clamp(1, 16).toInt()));
        }
      }
      throw const HttpException('Download did not complete.');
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
).firstMatch(range);
            if (match == null ||
                int.parse(match.group(1)!) != offset ||
                int.parse(match.group(3)!) != update.sizeBytes) {
              await response.drain<void>();
              throw const FormatException('The server returned an invalid resume range.');
            }
            append = true;
          } else if (response.statusCode == HttpStatus.ok) {
            offset = 0;
          } else if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable) {
            await response.drain<void>();
            if (await partial.exists() && await partial.length() == update.sizeBytes) {
              final digest = (await sha256.bind(partial.openRead()).first).toString();
              if (digest == update.expectedSha256) {
                if (await file.exists()) await file.delete();
                return await partial.rename(file.path);
              }
            }
            await partial.delete();
            throw HttpException('The server rejected the resume range; restarting download.');
          } else {
            await response.drain<void>();
            throw HttpException(
              'APK download failed (HTTP ' + response.statusCode.toString() + ').',
            );
          }

          final expectedRemaining = update.sizeBytes - offset;
          if (response.contentLength > expectedRemaining ||
              response.contentLength > _maxApkBytes) {
            await response.drain<void>();
            throw const FormatException('The APK response exceeds the expected size.');
          }

          final sink = partial.openWrite(
            mode: append ? FileMode.append : FileMode.write,
          );
          var received = offset;
          try {
            await for (final chunk in response.timeout(const Duration(seconds: 45))) {
              received += chunk.length;
              if (received > update.sizeBytes || received > _maxApkBytes) {
                throw const FormatException('The APK exceeds the expected size.');
              }
              sink.add(chunk);
              onProgress((received / update.sizeBytes).clamp(0.0, 1.0).toDouble());
            }
            await sink.flush();
          } finally {
            await sink.close();
          }

          final actualLength = await partial.length();
          if (actualLength < update.sizeBytes) {
            throw const SocketException('The connection ended before the APK finished downloading.');
          }
          if (actualLength != update.sizeBytes) {
            await partial.delete();
            throw const FormatException('The downloaded APK has an unexpected file size.');
          }

          final actualHash = (await sha256.bind(partial.openRead()).first).toString();
          if (actualHash != update.expectedSha256) {
            await partial.delete();
            throw const FormatException('APK SHA-256 verification failed.');
          }
          if (await file.exists()) await file.delete();
          final completed = await partial.rename(file.path);
          onProgress(1.0);
          return completed;
        } on FormatException {
          rethrow;
        } catch (error) {
          if (attempt == maxAttempts) {
            throw HttpException(
              'Download could not be completed after ' +
                  maxAttempts.toString() + ' attempts. Partial data is kept for resume. ' +
                  error.toString(),
            );
          }
          final delaySeconds = 1 << (attempt - 1);
          await Future<void>.delayed(Duration(seconds: delaySeconds.clamp(1, 16).toInt()));
        }
      }
      throw const HttpException('Download did not complete.');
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

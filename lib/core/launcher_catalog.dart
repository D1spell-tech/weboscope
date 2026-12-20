import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';

import 'ipk.dart';
import 'models.dart';
import 'session.dart';

class WebOsLauncherDefinition {
  const WebOsLauncherDefinition({
    required this.id,
    required this.name,
    required this.repository,
    required this.packageId,
    required this.assetPrefix,
    required this.descriptionKey,
    required this.projectUrl,
  });

  final String id;
  final String name;
  final String repository;
  final String packageId;
  final String assetPrefix;
  final String descriptionKey;
  final String projectUrl;
}

const webOsLaunchers = <WebOsLauncherDefinition>[
  WebOsLauncherDefinition(
    id: 'launch-home',
    name: 'Launch Home',
    repository: 'gprot42/webos-launch-home',
    packageId: 'org.webosbrew.lounge.launcher',
    assetPrefix: 'org.webosbrew.lounge.launcher_',
    descriptionKey: 'launcher_launch_home_desc',
    projectUrl: 'https://github.com/gprot42/webos-launch-home',
  ),
  WebOsLauncherDefinition(
    id: 'home-chooser',
    name: 'Home Chooser',
    repository: 'webosbrew/home-chooser',
    packageId: 'org.webosbrew.homechooser',
    assetPrefix: 'org.webosbrew.homechooser_',
    descriptionKey: 'launcher_home_chooser_desc',
    projectUrl: 'https://github.com/webosbrew/home-chooser',
  ),
  WebOsLauncherDefinition(
    id: 'luma',
    name: 'Luma',
    repository: 'ecklf/lg-luma',
    packageId: 'com.ecklf.luma',
    assetPrefix: 'com.ecklf.luma_',
    descriptionKey: 'launcher_luma_desc',
    projectUrl: 'https://github.com/ecklf/lg-luma',
  ),
];

Future<void> installLatestWebOsLauncher(
  DeviceSession session,
  WebOsLauncherDefinition launcher,
  String Function(String) translate,
  void Function(String) onStatus,
) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..idleTimeout = const Duration(seconds: 30);

  try {
    await session.ensureSsh();
    onStatus(translate('launcher_status_lookup'));

    final metadataUri = Uri.https(
      'api.github.com',
      '/repos/${launcher.repository}/releases/latest',
    );
    final metadataRequest = await client
        .getUrl(metadataUri)
        .timeout(const Duration(seconds: 20));
    metadataRequest.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    metadataRequest.headers.set(HttpHeaders.userAgentHeader, 'Weboscope-Android');
    final metadataResponse = await metadataRequest
        .close()
        .timeout(const Duration(seconds: 30));
    final metadataBody = await utf8.decoder
        .bind(metadataResponse)
        .join()
        .timeout(const Duration(seconds: 30));

    if (metadataResponse.statusCode != HttpStatus.ok) {
      throw TvError(
        'GitHub release API returned HTTP ${metadataResponse.statusCode}',
      );
    }

    final decoded = jsonDecode(metadataBody);
    if (decoded is! Map) {
      throw const FormatException('GitHub release metadata is not an object');
    }
    if (decoded['draft'] == true || decoded['prerelease'] == true) {
      throw TvError('Latest GitHub release is not a stable release');
    }

    final assets = decoded['assets'];
    if (assets is! List) {
      throw const FormatException('GitHub release does not contain an assets list');
    }

    Map<String, dynamic>? selectedAsset;
    for (final rawAsset in assets) {
      if (rawAsset is! Map) continue;
      final name = rawAsset['name']?.toString() ?? '';
      if (name.startsWith(launcher.assetPrefix) && name.endsWith('.ipk')) {
        selectedAsset = rawAsset.cast<String, dynamic>();
        break;
      }
    }
    if (selectedAsset == null) {
      throw TvError(
        'No matching IPK asset found in ${launcher.repository} latest release',
      );
    }

    final fileName = selectedAsset['name']?.toString() ?? '';
    final downloadUrl = selectedAsset['browser_download_url']?.toString() ?? '';
    final expectedDigest = selectedAsset['digest']?.toString() ?? '';
    final expectedSize = (selectedAsset['size'] as num?)?.toInt();
    final downloadUri = Uri.tryParse(downloadUrl);

    if (downloadUri == null ||
        downloadUri.scheme != 'https' ||
        downloadUri.host != 'github.com' ||
        !downloadUri.path.startsWith(
          '/${launcher.repository}/releases/download/',
        )) {
      throw TvError('GitHub returned an unexpected launcher download URL');
    }
    if (!RegExp(r'^sha256:[0-9a-fA-F]{64}$').hasMatch(expectedDigest)) {
      throw TvError('GitHub release does not expose a valid SHA-256 asset digest');
    }
    const maxPackageSize = 250 * 1024 * 1024;
    if (expectedSize == null || expectedSize <= 0 || expectedSize > maxPackageSize) {
      throw TvError('Launcher IPK has an invalid or unsupported size');
    }

    onStatus('${translate('launcher_status_download')} (${(expectedSize / 1024 / 1024).toStringAsFixed(1)} MiB)');
    final downloadRequest = await client
        .getUrl(downloadUri)
        .timeout(const Duration(seconds: 30));
    downloadRequest.headers.set(HttpHeaders.userAgentHeader, 'Weboscope-Android');
    final downloadResponse = await downloadRequest
        .close()
        .timeout(const Duration(seconds: 60));
    if (downloadResponse.statusCode != HttpStatus.ok) {
      throw TvError(
        'Launcher download returned HTTP ${downloadResponse.statusCode}',
      );
    }

    final builder = BytesBuilder(copy: false);
    var received = 0;
    await for (final chunk in downloadResponse.timeout(
      const Duration(minutes: 3),
    )) {
      received += chunk.length;
      if (received > expectedSize || received > maxPackageSize) {
        throw TvError('Launcher download exceeded the expected file size');
      }
      builder.add(chunk);
    }
    final bytes = Uint8List.fromList(builder.takeBytes());
    if (bytes.length != expectedSize) {
      throw TvError(
        'Incomplete launcher download: received ${bytes.length}, expected $expectedSize bytes',
      );
    }

    onStatus(translate('launcher_status_verify'));
    final actualDigest = SHA256Digest()
        .process(bytes)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final expectedHex = expectedDigest.substring('sha256:'.length).toLowerCase();
    if (actualDigest != expectedHex) {
      throw TvError('Launcher SHA-256 does not match GitHub release metadata');
    }

    final actualPackageId = readIpkPackageId(bytes);
    if (actualPackageId != launcher.packageId) {
      throw TvError(
        'Unexpected IPK package ID: $actualPackageId (expected ${launcher.packageId})',
      );
    }

    onStatus(translate('launcher_status_install'));
    await session.installIpk(
      bytes,
      fileName,
      onStatus,
    );
  } finally {
    client.close(force: true);
  }
}

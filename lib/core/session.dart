import 'dart:async';
import 'dart:io';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'models.dart';
import 'net.dart';
import 'ssap.dart';
import 'ssh.dart';
import 'store.dart';
import 'security.dart';
import 'ipk.dart';
import 'firmware.dart';
import 'metrics.dart';

String _shellQuote(String value) => "'" + value.replaceAll("'", r"'\''") + "'";

const protectedIds = {
  'com.webos.app.livetv', 'com.webos.app.home', 'com.webos.app.launcher',
  'com.palm.app.settings', 'com.webos.app.settings', 'com.webos.app.quicksettings',
  'com.webos.app.firstuse', 'com.webos.app.eula', 'com.webos.app.webapphost',
  'com.webos.app.container', 'com.webos.app.inputcommon', 'com.webos.app.inputlist',
  'com.webos.app.notificationcenter', 'com.webos.app.browser', 'com.webos.app.mediaplayer',
  'com.webos.app.mvpd', 'com.webos.app.install', 'com.webos.app.screensaver',
  'com.webos.app.volume', 'com.webos.app.epg', 'com.webos.app.tvguide',
  'com.webos.app.hdmi1', 'com.webos.app.hdmi2', 'com.webos.app.hdmi3', 'com.webos.app.hdmi4',
  'org.webosbrew.hbchannel',
};

class DeviceSession extends ChangeNotifier {
  DeviceSession(this.device, this.vault, this.registry) {
    ssap = SsapClient(device, vault, _onSsapState);
    pointer = PointerClient(ssap);
    ssh = SshTransport(device, vault);
  }
  final TvDevice device;
  final Vault vault;
  final Registry registry;
  late final SsapClient ssap;
  late final PointerClient pointer;
  late final SshTransport ssh;
  int? volume;
  bool? muted;
  String? foreground;
  List<AppInfo> apps = [];
  bool sshOk = false, probed = false;
  String? pointerError;
  String? sshError;
  TvMetricsSnapshot? overviewMetrics;
  String? overviewMetricsError;
  TvMetricsSample? _previousMetricsSample;
  DateTime? _previousMetricsAt;

  void start() => ssap.start();
  void _onSsapState() {
    if (ssap.state == LinkState.ready) { registry.save(); _afterReady(); }
    notifyListeners();
  }
  Future<void> _afterReady() async {
    if (!probed) await probe();
    _subscribeStates();
    _trySsh();
  }
  Future<void> probe() async {
    final c = device.caps;
    c['powerState'] = await ssap.probe('com.webos.service.tvpower/power/getPowerState');
    c['launchPoints'] = await ssap.probe('com.webos.applicationManager/listLaunchPoints');
    c['listApps'] = await ssap.probe('com.webos.applicationManager/listApps');
    c['launcher'] = await ssap.probe('system.launcher/getAppState', {'id': 'com.webos.app.home'});
    c['pointer'] = await ssap.probe('com.webos.service.networkinput/getPointerInputSocket');
    await _refreshSystemInfoOverSsap();
    probed = true;
    await registry.save();
    notifyListeners();
  }
  void _subscribeStates() {
    ssap.subscribe('audio/getVolume', {}, (p) {
      final vs = (p['volumeStatus'] as Map?) ?? p;
      volume = (vs['volume'] as num?)?.toInt();
      muted = vs['mute'] == true || vs['muted'] == true;
      notifyListeners();
    }).catchError((Object _) {});
    ssap.subscribe('com.webos.applicationManager/getForegroundAppInfo', {}, (p) {
      foreground = p['appId']?.toString();
      notifyListeners();
    }).catchError((Object _) {});
  }
  Future<void> _trySsh() async {
    try {
      await ssh.run('echo ok', timeout: const Duration(seconds: 8));
      sshOk = true; sshError = null;
      if (device.mac == null) {
        final m = await ssh.run('cat /sys/class/net/eth0/address 2>/dev/null || cat /sys/class/net/wlan0/address 2>/dev/null', stderr: false);
        final t = m.trim();
        if (RegExp(r'^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$').hasMatch(t)) { device.mac = t; await registry.save(); }
      }
      await _refreshSystemInfoOverSsh();
    } catch (e) {
      sshOk = false; sshError = e.toString();
      Log.e('ssh', '${device.ip}: $e');
    }
    notifyListeners();
  }
  Future<void> _applyDeviceInfo({String? model, String? firmware, String? webOsVersion}) async {
    var changed = false;
    if (model != null && model.isNotEmpty && device.model != model) {
      device.model = model;
      changed = true;
    }
    if (firmware != null && firmware.isNotEmpty && device.firmware != firmware) {
      device.firmware = firmware;
      changed = true;
    } else if (firmware == null && (device.firmware?.startsWith('webOS ') ?? false)) {
      // Older builds stored sdkVersion under the firmware label. Clear that
      // misleading value when no real firmware version can be confirmed.
      device.firmware = null;
      changed = true;
    }
    if (webOsVersion != null && webOsVersion.isNotEmpty && device.webOsVersion != webOsVersion) {
      device.webOsVersion = webOsVersion;
      changed = true;
    }
    if (changed) {
      await registry.save();
      notifyListeners();
    }
  }

  Future<void> _refreshSystemInfoOverSsap() async {
    String? model;
    String? firmware;
    String? webOsVersion;
    try {
      final info = await ssap.request(
        'com.webos.service.tv.systemproperty/getSystemInfo',
        {'keys': ['modelName', 'firmwareVersion', 'sdkVersion']},
      );
      model = modelNameFromSystemInfo(info);
      firmware = firmwareVersionFromSystemInfo(info);
      webOsVersion = webOsVersionFromSystemInfo(info);
      Log.i('device-info', 'SSAP systemproperty for ' + device.ip +
          ': model=' + (model ?? '?') + ', firmware=' + (firmware ?? '?'));
    } catch (e) {
      Log.e('device-info', 'SSAP systemproperty failed for ' + device.ip + ': ' + e.toString());
    }

    if (firmware == null || model == null || webOsVersion == null) {
      try {
        final sw = await ssap.request('com.webos.service.update/getCurrentSWInformation');
        model ??= modelNameFromSystemInfo(sw);
        firmware ??= firmwareVersionFromSystemInfo(sw);
        webOsVersion ??= webOsVersionFromSystemInfo(sw);
        Log.i('device-info', 'SSAP update service for ' + device.ip +
            ': model=' + (model ?? '?') + ', firmware=' + (firmware ?? '?'));
      } catch (e) {
        Log.e('device-info', 'SSAP update service failed for ' + device.ip + ': ' + e.toString());
      }
    }
    await _applyDeviceInfo(model: model, firmware: firmware, webOsVersion: webOsVersion);
  }

  Future<void> _refreshSystemInfoOverSsh() async {
    String? model;
    String? firmware;
    String? webOsVersion;
    try {
      final info = await ssh.luna(
        'com.webos.service.tv.systemproperty/getSystemInfo',
        {'keys': ['modelName', 'firmwareVersion', 'sdkVersion']},
      );
      model = modelNameFromSystemInfo(info);
      firmware = firmwareVersionFromSystemInfo(info);
      webOsVersion = webOsVersionFromSystemInfo(info);
      Log.i('device-info', 'SSH systemproperty for ' + device.ip +
          ': model=' + (model ?? '?') + ', firmware=' + (firmware ?? '?'));
    } catch (e) {
      Log.e('device-info', 'SSH systemproperty failed for ' + device.ip + ': ' + e.toString());
    }

    if (firmware == null || model == null || webOsVersion == null) {
      try {
        final sw = await ssh.luna('com.webos.service.update/getCurrentSWInformation', {});
        model ??= modelNameFromSystemInfo(sw);
        firmware ??= firmwareVersionFromSystemInfo(sw);
        webOsVersion ??= webOsVersionFromSystemInfo(sw);
        Log.i('device-info', 'SSH update service for ' + device.ip +
            ': model=' + (model ?? '?') + ', firmware=' + (firmware ?? '?'));
      } catch (e) {
        Log.e('device-info', 'SSH update service failed for ' + device.ip + ': ' + e.toString());
      }
    }
    await _applyDeviceInfo(model: model, firmware: firmware, webOsVersion: webOsVersion);
  }

  Future<void> refreshDeviceInfo() async {
    await _refreshSystemInfoOverSsap();
    if (device.model == null ||
        device.firmware == null ||
        device.webOsVersion == null ||
        (device.firmware?.startsWith('webOS ') ?? false)) {
      try {
        await ensureSsh();
        await _refreshSystemInfoOverSsh();
      } catch (e) {
        Log.e('device-info', 'Manual device-info refresh failed for ' + device.ip + ': ' + e.toString());
      }
    }
    if (device.firmware == null || (device.firmware?.startsWith('webOS ') ?? false)) {
      throw TvError(
        'Телевизор не вернул firmwareVersion или major_ver/minor_ver. '
        'Проверьте Settings → General → TV Information и экспортируйте журнал Weboscope.',
      );
    }
  }

  Future<void> ensureSsh() async {
    if (sshOk) return;
    await _trySsh();
    if (!sshOk) throw TvError('SSH недоступен: ${sshError ?? "нет пароля/ root"}');
  }

  Future<void> button(String b) => _ptr(() => pointer.button(b));
  Future<void> _ptr(Future<void> Function() f) async { try { await f(); if (pointerError != null) { pointerError = null; notifyListeners(); } } catch (e) { pointerError = e.toString(); notifyListeners(); } }
  Future<void> move(num dx, num dy) => _ptr(() => pointer.move(dx, dy));
  Future<void> click() => _ptr(() => pointer.click());
  Future<void> scroll(num dx, num dy) => _ptr(() => pointer.scroll(dx, dy));
  Future<void> installSshKey() => ssh.generateAndInstallKey();
  Future<void> importSshKey(String pem, {String? passphrase}) =>
      ssh.importAndInstallKey(pem, passphrase: passphrase);
  Future<void> volumeUp() async {
    try { await ssap.request('audio/volumeUp'); } catch (_) { await pointer.button('VOLUMEUP'); }
  }
  Future<void> volumeDown() async {
    try { await ssap.request('audio/volumeDown'); } catch (_) { await pointer.button('VOLUMEDOWN'); }
  }
  Future<void> setMute(bool m) => ssap.request('audio/setMute', {'mute': m});
  Future<void> setVolume(int v) => ssap.request('audio/setVolume', {'volume': v});
  Future<void> channelUp() async {
    try { await ssap.request('tv/channelUp'); } catch (_) { await pointer.button('CHANNELUP'); }
  }
  Future<void> channelDown() async {
    try { await ssap.request('tv/channelDown'); } catch (_) { await pointer.button('CHANNELDOWN'); }
  }
  Future<void> insertText(String t) async {
    try { await ssap.request('com.webos.service.ime/insertText', {'text': t, 'replace': false}); }
    on ServiceMissing {
      device.caps['ime'] = false; notifyListeners();
      throw Unsupported('Ввод текста не поддерживается этой прошивкой');
    }
  }
  Future<void> enter() async {
    try { await ssap.request('com.webos.service.ime/sendEnterKey'); } catch (_) { await pointer.button('ENTER'); }
  }
  Future<void> powerOff() async {
    try { await ssap.request('system/turnOff', {}, const Duration(seconds: 3)); } catch (_) {}
    ssap.markStandby();
  }
  Future<void> wake() async {
    final mac = device.mac;
    if (mac == null) throw TvError('MAC не сохранён (подключите SSH или введите вручную)');
    await wakeOnLan(mac);
    ssap.retryNow();
  }

  Future<void> refreshOverviewMetrics() async {
    try {
      await ensureSsh();
      const command =
          "printf 'CPU|'; head -n 1 /proc/stat 2>/dev/null; " +
          "printf 'MEM|'; grep -E '^(MemTotal|MemAvailable|MemFree|Buffers|Cached):' " +
          "/proc/meminfo 2>/dev/null | tr '\\n' ' '; " +
          "printf '\\nNET|\\n'; cat /proc/net/dev 2>/dev/null; " +
          "d=/media/internal; [ -d \"\$d\" ] || d=/; " +
          "printf 'DISK|'; df -Pk \"\$d\" 2>/dev/null | tail -n 1";
      final output = await ssh.run(
        command,
        timeout: const Duration(seconds: 12),
        stderr: false,
      );
      final sample = TvMetricsSample.parse(output);
      final now = DateTime.now();
      final previous = _previousMetricsSample;
      final previousAt = _previousMetricsAt;
      overviewMetrics = TvMetricsSnapshot.fromSample(
        sample,
        previous: previous,
        elapsed: previousAt == null ? null : now.difference(previousAt),
      );
      _previousMetricsSample = sample;
      _previousMetricsAt = now;
      overviewMetricsError = null;
    } catch (error) {
      overviewMetricsError = error.toString();
      Log.e('metrics', device.ip + ': ' + error.toString());
    }
    notifyListeners();
  }

  Future<void> refreshApps() async {
    final byId = <String, AppInfo>{};

    bool? parseSamBool(dynamic value) {
      if (value is bool) return value;
      final normalized = value?.toString().toLowerCase().trim();
      if (normalized == 'true' || normalized == '1' || normalized == 'yes') return true;
      if (normalized == 'false' || normalized == '0' || normalized == 'no') return false;
      return null;
    }

    void addInstalledRows(dynamic value) {
      if (value is! List) return;
      for (final raw in value) {
        if (raw is! Map) continue;
        final row = raw.cast<String, dynamic>();
        final id = row['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final title = row['title']?.toString();
        byId[id] = AppInfo(
          id,
          title == null || title.isEmpty ? id : title,
          removable: parseSamBool(row['removable'] ?? row['isRemovable']) ?? byId[id]?.removable,
          systemApp: parseSamBool(row['systemApp'] ?? row['isSystem']) ?? byId[id]?.systemApp,
          folderPath: row['folderPath']?.toString() ?? byId[id]?.folderPath,
          version: row['version']?.toString() ?? byId[id]?.version,
        );
      }
    }

    try {
      final response = await ssap.request('com.webos.applicationManager/listApps');
      addInstalledRows(response['apps']);
    } catch (e) {
      Log.e('apps', 'SSAP listApps failed for ' + device.ip + ': ' + e.toString());
    }

    // Root Luna may expose richer SAM metadata than SSAP on legacy TVs.
    // Merge it when the initial response contains no removability metadata.
    final hasRemovabilityFlag = byId.values.any((app) => app.removable != null);
    if (sshOk && (byId.isEmpty || !hasRemovabilityFlag)) {
      try {
        final response = await ssh.luna('com.webos.applicationManager/listApps', {});
        final rows = response['apps'];
        if (rows is List && rows.isNotEmpty) {
          addInstalledRows(rows);
        }
      } catch (e) {
        Log.e('apps', 'SSH listApps failed for ' + device.ip + ': ' + e.toString());
      }
    }

    // listLaunchPoints is only the Home-screen list; merge friendly names
    // without losing removability/systemApp metadata from listApps.
    try {
      final response = await ssap.request('com.webos.applicationManager/listLaunchPoints');
      for (final raw in (response['launchPoints'] as List? ?? const [])) {
        if (raw is! Map) continue;
        final row = raw.cast<String, dynamic>();
        final id = row['id']?.toString();
        if (id == null || id.isEmpty) continue;
        final current = byId[id];
        final title = row['title']?.toString();
        byId[id] = AppInfo(
          id,
          title == null || title.isEmpty ? current?.title ?? id : title,
          removable: current?.removable,
          systemApp: current?.systemApp,
          folderPath: current?.folderPath,
          version: current?.version,
        );
      }
    } catch (e) {
      Log.e('apps', 'listLaunchPoints failed for ' + device.ip + ': ' + e.toString());
    }

    // Older firmware may not implement listApps. Keep a display-only scan;
    // without SAM metadata those entries are not safe uninstall candidates.
    if (byId.isEmpty && sshOk) {
      try {
        final out = await ssh.run(
          r'for d in /usr/palm/applications /mnt/otncabi/usr/palm/applications /media/cryptofs/apps/usr/palm/applications /media/developer/apps/usr/palm/applications; do ls "$d" 2>/dev/null; done',
          stderr: false,
        );
        for (final id in out.split('\n').map((e) => e.trim()).where((e) =>
            RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(e))) {
          byId.putIfAbsent(id, () => AppInfo(id, id));
        }
      } catch (e) {
        Log.e('apps', 'Filesystem app scan failed for ' + device.ip + ': ' + e.toString());
      }
    }

    apps = byId.values.toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    notifyListeners();
  }

  Future<void> launch(String id) async {
    if (device.caps['launcher'] != false) {
      try { await ssap.request('system.launcher/launch', {'id': id}); return; } catch (_) {}
    }
    try { await ssap.request('com.webos.applicationManager/launch', {'id': id}); return; } catch (_) {}
    if (sshOk) { await ssh.luna('com.webos.applicationManager/launch', {'id': id}); return; }
    await _alertLuna('com.webos.applicationManager/launch', {'id': id});
  }
  Future<void> closeApp(String id) async {
    if (sshOk) {
      try { await ssh.luna('com.webos.service.applicationmanager/closeByAppId', {'id': id}); return; } catch (_) {}
    }
    await ssap.request('system.launcher/close', {'id': id});
  }
  Future<void> uninstall(String id) async {
    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(id)) {
      throw TvError('Некорректный идентификатор приложения: ' + id);
    }
    if (protectedIds.contains(id) ||
        id.startsWith('com.webos.') ||
        id.startsWith('com.palm.') ||
        id.startsWith('com.lge.')) {
      throw TvError('Удаление системных приложений запрещено: ' + id);
    }

    AppInfo? target;
    for (final app in apps) {
      if (app.id == id) {
        target = app;
        break;
      }
    }
    if (target == null) {
      throw TvError('Приложение отсутствует в полном списке установленных приложений. Обновите список.');
    }
    if (!target.canUninstall) {
      throw TvError(
        'Телевизор не подтвердил, что ' + id + ' является удаляемым пользовательским приложением. '
        'Системные и неизвестные пакеты не удаляются.',
      );
    }

    await ensureSsh();
    var completed = false;
    try {
      final installPath = target.folderPath ?? '';
      final removeUri = installPath.startsWith('/media/developer/apps/usr/palm/applications/')
          ? 'com.webos.appInstallService/dev/remove'
          : 'com.webos.appInstallService/remove';
      await for (final message in ssh
          .lunaSubscribe(removeUri, {
            'id': id,
            'subscribe': true,
          })
          .timeout(const Duration(minutes: 2))) {
        if (message['returnValue'] == false) {
          final reason = message['errorText']?.toString() ??
              message['details']?.toString() ??
              'appInstallService отклонил удаление';
          throw TvError('Не удалось удалить ' + id + ': ' + reason);
        }
        final status = (message['statusValue'] as num?)?.toInt();
        final details = message['details'] is Map
            ? (message['details'] as Map).cast<String, dynamic>()
            : const <String, dynamic>{};
        if (status == 31) {
          completed = true;
          break;
        }
        if (status == 25) {
          final reason = details['reason']?.toString() ??
              details['errorText']?.toString() ??
              details['errorCode']?.toString() ??
              'ошибка appInstallService';
          throw TvError('Удаление ' + id + ' завершилось ошибкой: ' + reason);
        }
      }
    } on TimeoutException {
      throw TvError('Телевизор не подтвердил завершение удаления ' + id + ' за 2 минуты');
    }

    if (!completed) {
      throw TvError('Поток удаления ' + id + ' завершился без статуса успешного удаления (31)');
    }
    await refreshApps();
  }

  Future<void> _alertLuna(String uri, Map<String, dynamic> params) async {
    final luna = 'luna://$uri';
    final r = await ssap.request('system.notifications/createAlert', {
      'message': ' ',
      'buttons': [{'label': '', 'onClick': luna, 'params': params}],
      'onclose': {'uri': luna, 'params': params},
    });
    final alertId = r['alertId'];
    if (alertId != null) { await ssap.request('system.notifications/closeAlert', {'alertId': alertId}); }
  }

  Future<void> installIpk(
    Uint8List bytes,
    String originalName,
    void Function(String) onStatus,
  ) async {
    if (bytes.isEmpty) throw TvError('IPK-файл пустой');
    if (bytes.length > 250 * 1024 * 1024) {
      throw TvError('Размер IPK превышает допустимый лимит 250 МБ');
    }
    await ensureSsh();

    onStatus('Чтение метаданных IPK...');
    final packageId = readIpkPackageId(bytes);
    Log.i('ipk', 'Install requested: package=$packageId, size=${bytes.length}, file=$originalName');
    if (packageId.startsWith('com.webos.') ||
        packageId.startsWith('com.palm.') ||
        packageId.startsWith('com.lge.') ||
        protectedIds.contains(packageId)) {
      throw TvError('Установка поверх системного пакета запрещена: ' + packageId);
    }
    for (final app in apps) {
      if (app.id == packageId && app.systemApp == true) {
        throw TvError('Пакет ' + packageId + ' отмечен телевизором как системный. Обновление заблокировано.');
      }
    }

    final safeName = 'weboscope_' + DateTime.now().microsecondsSinceEpoch.toString() + '.ipk';
    final remotePath = '/tmp/' + safeName;
    final pidFile = '/tmp/weboscope-ipk-httpd.pid';
    try {
      onStatus('Загрузка ' + originalName + ' на телевизор...');
      final sftp = await ssh.sftp();
      final remoteFile = await sftp.open(
        remotePath,
        mode: SftpFileOpenMode.create |
            SftpFileOpenMode.write |
            SftpFileOpenMode.truncate,
      );
      await remoteFile.writeBytes(bytes);
      await remoteFile.close();
      Log.i('ipk', 'Uploaded $packageId to $remotePath');

      var hbcReady = false;
      const hbcServiceDir = '/media/developer/apps/usr/palm/services/org.webosbrew.hbchannel.service';
      try {
        await ssh.run(
          'test -x ' + _shellQuote(hbcServiceDir + '/elevate-service') +
          ' && ' + _shellQuote(hbcServiceDir + '/elevate-service'),
          timeout: const Duration(seconds: 15),
          stderr: false,
        );
        await Future.delayed(const Duration(milliseconds: 700));
        hbcReady = true;
      } catch (e) {
        Log.i('ipk', 'Homebrew Channel elevation unavailable; will try Developer Mode: ' + e.toString());
      }

      var installed = false;
      if (hbcReady) {
        onStatus('Homebrew Channel: запуск привилегированного установщика...');
        try {
          installed = await _installIpkViaHomebrew(
            remoteName: safeName,
            packageId: packageId,
            bytes: bytes,
            pidFile: pidFile,
            onStatus: onStatus,
          );
        } catch (error) {
          // Some HBC service builds terminate while installation is active.
          // Fall back to the documented local-path Developer Mode endpoint.
          Log.e('ipk', 'Homebrew install failed; falling back to Developer Mode: $error');
          onStatus('Homebrew Channel не завершил установку; пробуем локальный установщик...');
        }
      }

      if (!installed) {
        onStatus('Установка через webOS Developer Mode...');
        try {
          await _installIpkViaDeveloperMode(
            remotePath: remotePath,
            packageId: packageId,
            onStatus: onStatus,
          );
        } catch (error) {
          Log.e('ipk', 'Developer Mode install failed for $packageId: $error');
          rethrow;
        }
      }
    } finally {
      try {
        await ssh.run('rm -f ' + _shellQuote(remotePath), stderr: false);
      } catch (_) {}
      try {
        await ssh.run(
          r'pid=$(cat ' + _shellQuote(pidFile) + r' 2>/dev/null || true); ' +
          r'case "$pid" in ""|*[!0-9]*) ;; *) kill "$pid" 2>/dev/null || true ;; esac; ' +
          'rm -f ' + _shellQuote(pidFile),
          stderr: false,
        );
      } catch (_) {}
    }

    await refreshApps();
    onStatus('Установлено: ' + packageId);
  }

  Future<bool> _installIpkViaHomebrew({
    required String remoteName,
    required String packageId,
    required Uint8List bytes,
    required String pidFile,
    required void Function(String) onStatus,
  }) async {
    final port = 18000 + (DateTime.now().microsecondsSinceEpoch % 20000);
    try {
      await ssh.run(
        'busybox httpd -f -p 127.0.0.1:$port -h /tmp >/dev/null 2>&1 </dev/null & ' +
        'pid=\$!; echo "\$pid" > ' + _shellQuote(pidFile) +
        '; sleep 1; kill -0 "\$pid"',
        timeout: const Duration(seconds: 8),
        stderr: false,
      );
    } catch (e) {
      Log.e('ipk', 'Could not start local IPK server: ' + e.toString());
      return false;
    }

    final hash = SHA256Digest()
        .process(bytes)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final url = 'http://127.0.0.1:$port/' + remoteName;
    var accepted = false;
    var finished = false;
    try {
      await for (final message in ssh
          .lunaSubscribe('org.webosbrew.hbchannel.service/install', {
            'id': packageId,
            'ipkUrl': url,
            'ipkHash': hash,
            'subscribe': true,
          })
          .timeout(const Duration(minutes: 3))) {
        if (message['returnValue'] == false) {
          final reason = message['errorText']?.toString() ??
              'Homebrew Channel отклонил IPK';
          if (!accepted) {
            Log.i('ipk', 'HBC installer unavailable for ' + packageId + ': ' + reason);
            return false;
          }
          throw TvError('Homebrew Channel не установил ' + packageId + ': ' + reason);
        }
        if (message['subscribed'] == true || message['statusText'] != null) {
          accepted = true;
        }
        final status = message['statusText']?.toString();
        final progress = message['progress'];
        if (status != null && status.isNotEmpty) {
          onStatus(progress == null ? status : status + ' (' + progress.toString() + '%)');
        }
        if (message['finished'] == true) {
          finished = true;
          break;
        }
        if (message['errorText'] != null) {
          if (!accepted) return false;
          throw TvError(message['errorText'].toString());
        }
      }
    } on TimeoutException {
      if (!accepted) return false;
      throw TvError('Homebrew Channel не завершил установку ' + packageId + ' за 3 минуты');
    } catch (e) {
      if (!accepted) {
        Log.e('ipk', 'HBC installer endpoint unavailable: ' + e.toString());
        return false;
      }
      rethrow;
    }
    if (!finished && !accepted) return false;
    if (!finished) {
      throw TvError('Homebrew Channel завершил поток без подтверждения finished=true');
    }
    return true;
  }

  Future<void> _installIpkViaDeveloperMode({
    required String remotePath,
    required String packageId,
    required void Function(String) onStatus,
  }) async {
    var finished = false;
    try {
      await for (final message in ssh
          .lunaSubscribe('com.webos.appInstallService/dev/install', {
            'id': packageId,
            'ipkUrl': remotePath,
            'subscribe': true,
          })
          .timeout(const Duration(minutes: 3))) {
        if (message['returnValue'] == false) {
          final reason = message['errorText']?.toString() ??
              'webOS installer отклонил IPK';
          throw TvError(
            'Не удалось запустить установку: ' + reason +
            '. Если Developer Mode истёк, включите его снова.',
          );
        }
        final status = (message['statusValue'] as num?)?.toInt();
        final details = message['details'] is Map
            ? (message['details'] as Map).cast<String, dynamic>()
            : const <String, dynamic>{};
        final state = details['state']?.toString();
        final progress = details['progress'];
        onStatus(
          state == null
              ? 'webOS installer: статус ' + (status?.toString() ?? 'ожидание')
              : (progress == null ? state : state + ' (' + progress.toString() + '%)'),
        );
        if (status == 30) {
          finished = true;
          break;
        }
        if (status == 22 || status == 23 || status == 24) {
          final reason = details['reason']?.toString() ??
              details['errorText']?.toString() ??
              details['errorCode']?.toString() ??
              state ??
              'status ' + status.toString();
          throw TvError('Установка ' + packageId + ' завершилась ошибкой: ' + reason);
        }
      }
    } on TimeoutException {
      throw TvError('webOS installer не завершил установку ' + packageId + ' за 3 минуты');
    }
    if (!finished) {
      throw TvError('webOS installer закрыл поток без статуса успешной установки (30)');
    }
  }

  Future<Uint8List> screenshot() async {
    await ensureSsh();
    try {
      await ssh.luna('com.webos.service.capture/executeOneShot',
          {'path': '/tmp/weboscope_shot.png', 'method': 'DISPLAY', 'format': 'PNG'});
    } catch (e) {
      throw Unsupported('Скриншот недоступен на этой прошивке ($e)');
    }
    final sftp = await ssh.sftp();
    final f = await sftp.open('/tmp/weboscope_shot.png');
    final bytes = await f.readBytes();
    await f.close();
    return bytes;
  }

  Future<String> _guardRemotePath(String path) async {
    final normalized = SecurityPolicy.normalizeDevicePath(path);
    final resolved = (await ssh.run('readlink -f ' + _shellQuote(normalized), stderr: false)).trim();
    // Read the current mode after the awaited remote check. If safe mode was
    // enabled while the request was in flight, validate the canonical path.
    if (!registry.allowUnsafeMode) {
      if (resolved.isEmpty) throw TvError('Не удалось проверить реальный путь на телевизоре');
      return SecurityPolicy.validateDevicePath(resolved, allowUnsafeMode: false);
    }
    return resolved.isEmpty ? normalized : resolved;
  }

  Future<List<FsEntry>> listDir(String path) async {
    final requestedPath = SecurityPolicy.validateDevicePath(path, allowUnsafeMode: registry.allowUnsafeMode);
    await ensureSsh();
    var remotePath = await _guardRemotePath(requestedPath);
    final sftp = await ssh.sftp();
    remotePath = await _guardRemotePath(remotePath);
    final items = await sftp.listdir(remotePath);
    final out = <FsEntry>[];
    for (final it in items) {
      if (it.filename == '.' || it.filename == '..') continue;
      final isSymlink = it.longname.startsWith('l');
      final dir = it.longname.isNotEmpty && it.longname[0] == 'd';
      if (isSymlink) continue;
      if (!SecurityPolicy.isAllowedStorageEntry(
        remotePath, it.filename, isDirectory: dir,
        allowUnsafeMode: registry.allowUnsafeMode,
      )) continue;
      final childPath = remotePath == '/' ? '/' + it.filename : remotePath + '/' + it.filename;
      out.add(FsEntry(it.filename, childPath, dir, it.attr.size ?? 0));
    }
    out.sort((a, b) => a.dir != b.dir ? (a.dir ? -1 : 1) : a.name.compareTo(b.name));
    return out;
  }

  Future<String> downloadFile(String remote, void Function(int) onProgress) async {
    final requestedPath = SecurityPolicy.validateDevicePath(remote, allowUnsafeMode: registry.allowUnsafeMode);
    await ensureSsh();
    var remotePath = await _guardRemotePath(requestedPath);
    final name = remotePath.split('/').last;
    if (name.isEmpty || name == '.' || name == '..') throw TvError('Некорректное имя файла');
    final docs = await getApplicationSupportDirectory();
    final dir = Directory('${docs.path}/downloads');
    await dir.create(recursive: true);
    final local = '${dir.path}/$name';
    final sftp = await ssh.sftp();
    remotePath = await _guardRemotePath(remotePath);
    final sink = File(local).openWrite();
    await sftp.download(remotePath, sink, onProgress: onProgress, closeDestination: true);
    return local;
  }
  Future<void> uploadFile(File local, String remoteDir) async {
    final requestedPath = SecurityPolicy.validateDevicePath(remoteDir, allowUnsafeMode: registry.allowUnsafeMode);
    await ensureSsh();
    var destination = await _guardRemotePath(requestedPath);
    final name = local.uri.pathSegments.last;
    if (name.isEmpty || name == '.' || name == '..' || name.contains('/') ||
        name.contains(String.fromCharCode(92))) throw TvError('Некорректное имя локального файла');
    final sftp = await ssh.sftp();
    destination = await _guardRemotePath(destination);
    final remote = destination == '/' ? '/' + name : destination + '/' + name;
    final rf = await sftp.open(remote, mode: SftpFileOpenMode.create | SftpFileOpenMode.write | SftpFileOpenMode.truncate);
    await rf.writeBytes(await local.readAsBytes());
    await rf.close();
  }
  Future<void> deleteEntry(FsEntry e) async {
    final requestedPath = SecurityPolicy.normalizeDevicePath(e.path);
    await ensureSsh();
    final path = await _guardRemotePath(requestedPath);
    if (!registry.allowUnsafeMode && SecurityPolicy.isStorageRoot(path)) {
      throw TvError('Удаление корня хранилища запрещено в безопасном режиме');
    }
    if (!registry.allowUnsafeMode && e.dir) {
      throw TvError('Рекурсивное удаление папок доступно только в расширенном root-режиме');
    }
    if (e.dir) {
      await ssh.run('rm -rf ' + _shellQuote(path));
    } else {
      final sftp = await ssh.sftp();
      final verifiedPath = await _guardRemotePath(path);
      await sftp.remove(verifiedPath);
    }
  }

  Future<void> openMedia(String remotePath) async {
    final requestedPath = SecurityPolicy.validateDevicePath(remotePath, allowUnsafeMode: registry.allowUnsafeMode);
    await ensureSsh();
    remotePath = await _guardRemotePath(requestedPath);
    final i = remotePath.lastIndexOf('/');
    final dir = i <= 0 ? '/' : remotePath.substring(0, i);
    final name = remotePath.substring(i + 1);
    const pidFile = '/tmp/weboscope-httpd.pid';
    // BusyBox httpd supports -p [IP:]PORT and -f (foreground). The detached
    // process is bound to loopback and gets stopped after two minutes.
    await ssh.run(
      'if [ -f ${_shellQuote(pidFile)} ]; then ' +
      'kill "\$(cat ${_shellQuote(pidFile)})" 2>/dev/null || true; ' +
      'rm -f ${_shellQuote(pidFile)}; fi; ' +
      'busybox httpd -f -p 127.0.0.1:8099 -h ${_shellQuote(dir)} ' +
      '>/dev/null 2>&1 </dev/null & ' +
      'pid=\$!; echo "\$pid" > ${_shellQuote(pidFile)}; ' +
      '(sleep 120; kill "\$pid" 2>/dev/null; ' +
      'if [ "\$(cat ${_shellQuote(pidFile)} 2>/dev/null)" = "\$pid" ]; then ' +
      'rm -f ${_shellQuote(pidFile)}; fi) >/dev/null 2>&1 </dev/null &'
    );
    try {
      await ssap.request('system.launcher/open', {'target': 'http://127.0.0.1:8099/${Uri.encodeComponent(name)}'});
      return;
    } catch (_) {}
    await launch('com.webos.app.photovideo');
  }
  Future<String> exec(String cmd) async {
    await ensureSsh();
    SecurityPolicy.validateShellCommand(cmd, allowUnsafeMode: registry.allowUnsafeMode);
    final commandPaths = SecurityPolicy.shellPathArguments(cmd, allowUnsafeMode: registry.allowUnsafeMode);
    for (final path in commandPaths) {
      final resolved = (await ssh.run('readlink -f ' + _shellQuote(path), stderr: false)).trim();
      if (resolved.isEmpty) throw TvError('Не удалось проверить путь: ' + path);
      SecurityPolicy.validateDevicePath(resolved, allowUnsafeMode: false);
    }
    // Re-evaluate the mode after the awaited canonical-path checks.
    SecurityPolicy.validateShellCommand(cmd, allowUnsafeMode: registry.allowUnsafeMode);
    if (!registry.allowUnsafeMode) {
      final finalPaths = SecurityPolicy.shellPathArguments(cmd, allowUnsafeMode: false);
      for (final path in finalPaths) {
        final resolved = (await ssh.run('readlink -f ' + _shellQuote(path), stderr: false)).trim();
        if (resolved.isEmpty) throw TvError('Не удалось проверить путь: ' + path);
        SecurityPolicy.validateDevicePath(resolved, allowUnsafeMode: false);
      }
      SecurityPolicy.validateShellCommand(cmd, allowUnsafeMode: registry.allowUnsafeMode);
    }
    final out = await ssh.run(cmd, timeout: const Duration(seconds: 30));
    final h = registry.shellHistory(device.id);
    h.remove(cmd); h.insert(0, cmd);
    await registry.setShellHistory(device.id, h.take(100).toList());
    return out;
  }

  static const _promotionKeys = [
    ['general', 'homePromotion'],
    ['general', 'sportsAlarm'],
    ['option', 'livePromotion'],
    ['option', 'promotionStreamer'],
    ['option', 'webOSPromotionVideo'],
  ];

  static const _acrKeys = [
    ['option', 'livePlus'],
    ['other', 'contentRecommendation'],
  ];

  Future<void> _settingsOff(List<List<String>> keys) async {
    await ensureSsh();
    final journal = registry.journal(device.id);
    final settings = ((journal['settings'] as Map?) ?? {}).cast<String, String>();
    final failures = <String>[];
    final unsupported = <String>[];
    var alreadyOff = 0;
    var changed = 0;

    for (final item in keys) {
      final key = '${item[0]}/${item[1]}';
      try {
        final response = await ssh.luna(
          'com.webos.settingsservice/getSystemSettings',
          {'category': item[0], 'keys': [item[1]]},
        );
        final current = ((response['settings'] as Map?) ?? {})[item[1]]?.toString();
        if (current == null) {
          unsupported.add(key);
          continue;
        }
        final normalized = current.toLowerCase();
        if (normalized == 'off') {
          alreadyOff++;
          continue;
        }
        // Only change an explicitly enabled string setting. Do not guess
        // how to invert booleans or model-specific values.
        if (normalized != 'on') {
          unsupported.add('$key (неизвестное значение: $current)');
          continue;
        }

        // Persist the original value before the remote write, because a
        // timeout may happen after the TV has already applied the setting.
        settings.putIfAbsent(key, () => current);
        journal['settings'] = settings;
        await registry.setJournal(device.id, journal);

        await ssh.luna(
          'com.webos.settingsservice/setSystemSettings',
          {'category': item[0], 'settings': {item[1]: 'off'}},
        );
        final verify = await ssh.luna(
          'com.webos.settingsservice/getSystemSettings',
          {'category': item[0], 'keys': [item[1]]},
        );
        final actual = ((verify['settings'] as Map?) ?? {})[item[1]]?.toString();
        if (actual?.toLowerCase() != 'off') {
          throw TvError('Телевизор не подтвердил изменение $key');
        }
        changed++;
      } catch (error) {
        failures.add('$key ($error)');
      }
    }

    journal['settings'] = settings;
    await registry.setJournal(device.id, journal);
    if (failures.isNotEmpty) {
      throw TvError(
        'Не удалось изменить часть настроек: ${failures.join('; ')}. '
        'Оригинальные значения сохранены для отката.',
      );
    }
    if (changed == 0 && alreadyOff == 0) {
      throw TvError(
        'Телевизор не сообщил ни одной поддерживаемой настройки для этого твика'
        '${unsupported.isNotEmpty ? ': ${unsupported.join(', ')}' : ''}.',
      );
    }
    Log.i(
      'tweaks',
      'settings off: changed=$changed alreadyOff=$alreadyOff unsupported=${unsupported.length} on ${device.ip}',
    );
  }

  Future<void> promotionsOff() => _settingsOff(_promotionKeys);

  Future<void> acrOff() => _settingsOff(_acrKeys);

  Future<void> promosOff() => _settingsOff([
    ..._promotionKeys,
    ..._acrKeys,
  ]);

  Future<bool> getFirmwareUpdatesBlocked() async {
    await ensureSsh();
    final response = await ssh.luna(
      'org.webosbrew.hbchannel.service/getConfiguration',
      const {},
    );
    final value = response['blockUpdates'];
    if (value is! bool) {
      throw TvError('Homebrew Channel не вернул флаг blockUpdates');
    }
    return value;
  }

  Future<void> setFirmwareUpdatesBlocked(bool blocked) async {
    final current = await getFirmwareUpdatesBlocked();
    if (current == blocked) return;

    final journal = registry.journal(device.id);
    final tweaks = ((journal['tweaks'] as Map?) ?? {}).cast<String, dynamic>();
    // Save the previous Homebrew setting before attempting the write. A timeout
    // may happen after the TV has already changed it.
    tweaks.putIfAbsent('blockUpdates', () => current);
    journal['tweaks'] = tweaks;
    await registry.setJournal(device.id, journal);

    await ssh.luna(
      'org.webosbrew.hbchannel.service/setConfiguration',
      {'blockUpdates': blocked},
    );
    final verified = await getFirmwareUpdatesBlocked();
    if (verified != blocked) {
      throw TvError('Homebrew Channel не подтвердил новое значение blockUpdates');
    }

    if (tweaks['blockUpdates'] == blocked) {
      tweaks.remove('blockUpdates');
    }
    journal['tweaks'] = tweaks;
    await registry.setJournal(device.id, journal);
    Log.i('tweaks', 'blockUpdates=$blocked for ${device.ip}');
  }

  Future<void> restoreAllTweaks() async {
    await ensureSsh();
    final journal = registry.journal(device.id);
    final settings = ((journal['settings'] as Map?) ?? {}).cast<String, String>();
    final remainingSettings = <String, String>{};
    final failures = <String>[];

    for (final entry in settings.entries) {
      final parts = entry.key.split('/');
      if (parts.length != 2) {
        remainingSettings[entry.key] = entry.value;
        failures.add(entry.key + ' (invalid journal key)');
        continue;
      }
      try {
        final before = await ssh.luna(
          'com.webos.settingsservice/getSystemSettings',
          {'category': parts[0], 'keys': [parts[1]]},
        );
        final current = ((before['settings'] as Map?) ?? {})[parts[1]]?.toString();
        if (current == entry.value) {
          // The TV or the user already restored the original value.
          continue;
        }
        if (current != 'off') {
          // Do not overwrite a value that the user or another app changed
          // after Weboscope applied the tweak.
          remainingSettings[entry.key] = entry.value;
          failures.add(entry.key + ' (current value changed outside Weboscope)');
          continue;
        }
        await ssh.luna('com.webos.settingsservice/setSystemSettings', {
          'category': parts[0],
          'settings': {parts[1]: entry.value},
        });
        final after = await ssh.luna(
          'com.webos.settingsservice/getSystemSettings',
          {'category': parts[0], 'keys': [parts[1]]},
        );
        final restored = ((after['settings'] as Map?) ?? {})[parts[1]]?.toString();
        if (restored != entry.value) {
          remainingSettings[entry.key] = entry.value;
          failures.add(entry.key + ' (restore was not confirmed)');
        }
      } catch (error) {
        remainingSettings[entry.key] = entry.value;
        failures.add(entry.key + ' (' + error.toString() + ')');
      }
    }

    final tweaks = ((journal['tweaks'] as Map?) ?? {}).cast<String, dynamic>();
    final remainingTweaks = <String, dynamic>{};
    final previousBlockUpdates = tweaks['blockUpdates'];
    if (previousBlockUpdates is bool) {
      try {
        final current = await getFirmwareUpdatesBlocked();
        final weboscopeValue = !previousBlockUpdates;
        if (current == previousBlockUpdates) {
          // Already restored outside Weboscope; no write is needed.
        } else if (current != weboscopeValue) {
          remainingTweaks['blockUpdates'] = previousBlockUpdates;
          failures.add('blockUpdates (current value changed outside Weboscope)');
        } else {
          await ssh.luna(
            'org.webosbrew.hbchannel.service/setConfiguration',
            {'blockUpdates': previousBlockUpdates},
          );
          final actual = await getFirmwareUpdatesBlocked();
          if (actual != previousBlockUpdates) {
            remainingTweaks['blockUpdates'] = previousBlockUpdates;
            failures.add('blockUpdates (restore was not confirmed)');
          }
        }
      } catch (error) {
        remainingTweaks['blockUpdates'] = previousBlockUpdates;
        failures.add('blockUpdates (' + error.toString() + ')');
      }
    }
    for (final entry in tweaks.entries) {
      if (entry.key != 'blockUpdates') {
        remainingTweaks[entry.key] = entry.value;
      }
    }

    journal['settings'] = remainingSettings;
    journal['tweaks'] = remainingTweaks;
    await registry.setJournal(device.id, journal);
    if (failures.isNotEmpty) {
      throw TvError(
        'Не удалось восстановить все твики Weboscope: ${failures.join('; ')}. '
        'Оставшиеся исходные значения сохранены для повторной попытки.',
      );
    }
    Log.i('tweaks', 'all recorded tweaks restored for ${device.ip}');
  }

  Future<void> promosRestore() async {
    await restoreAllTweaks();
  }
  @override
  void dispose() { ssap.stop(); ssh.close(); super.dispose(); }
}

class SessionManager extends ChangeNotifier {
  SessionManager(this.registry, this.vault);
  final Registry registry;
  final Vault vault;
  final _sessions = <String, DeviceSession>{};
  DeviceSession? get active {
    final d = registry.active;
    return d == null ? null : _sessions[d.id];
  }
  Future<void> init() async {
    final d = registry.active;
    if (d != null) _ensure(d).start();
  }
  DeviceSession _ensure(TvDevice d) => _sessions.putIfAbsent(d.id, () => DeviceSession(d, vault, registry));
  Future<void> switchTo(String id) async {
    await registry.setActive(id);
    final d = registry.byId(id);
    if (d != null) _ensure(d).start();
    notifyListeners();
  }
  Future<void> addDevice(TvDevice d) async {
    // Create the session before Registry notifies its listeners. Otherwise
    // RootScreen can briefly observe a device without an active session and
    // rebuild the root AddDeviceScreen with its default popOnAdd=true.
    final session = _ensure(d);
    await registry.add(d);
    session.start();
    notifyListeners();
  }
  Future<void> forget(String id) async {
    _sessions.remove(id)?.dispose();
    await vault.forget(id);
    await registry.remove(id);
    final d = registry.active;
    if (d != null) _ensure(d).start();
    notifyListeners();
  }
  Future<void> repair(String id) async {
    await vault.clearClientKey(id);
    await vault.clearSsapCert(id);
    final session = _sessions[id];
    session?.pointer.reset();
    session?.ssap.retryNow();
  }
}
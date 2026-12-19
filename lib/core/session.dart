import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'models.dart';
import 'net.dart';
import 'ssap.dart';
import 'ssh.dart';
import 'store.dart';
import 'security.dart';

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
    try {
      final r = await ssap.request('system/getSystemInfo');
      final model = r['modelName']?.toString();
      if (model != null && model.isNotEmpty) device.model = model;
      final firmware = r['firmwareVersion']?.toString();
      if (firmware != null && firmware.isNotEmpty) device.firmware = firmware;
    } catch (_) {}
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
  Future<void> _refreshSystemInfoOverSsh() async {
    try {
      final info = await ssh.luna(
        'com.webos.service.tv.systemproperty/getSystemInfo',
        {'keys': ['modelName', 'firmwareVersion', 'sdkVersion']},
      );
      final model = info['modelName']?.toString();
      final firmware = info['firmwareVersion']?.toString();
      final sdk = info['sdkVersion']?.toString();
      var changed = false;
      if (model != null && model.isNotEmpty && device.model != model) {
        device.model = model;
        changed = true;
      }
      final version = firmware != null && firmware.isNotEmpty
          ? firmware
          : (sdk != null && sdk.isNotEmpty ? 'webOS ' + sdk : null);
      if (version != null && device.firmware != version) {
        device.firmware = version;
        changed = true;
      }
      if (changed) {
        await registry.save();
        notifyListeners();
      }
    } catch (e) {
      Log.e('device-info', 'Could not query webOS version for ' + device.ip + ': ' + e.toString());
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

  Future<void> refreshApps() async {
    final list = <AppInfo>[];
    try {
      if (device.caps['launchPoints'] != false) {
        final r = await ssap.request('com.webos.applicationManager/listLaunchPoints');
        for (final a in (r['launchPoints'] as List? ?? [])) {
          final m = (a as Map).cast<String, dynamic>();
          list.add(AppInfo(m['id'].toString(), m['title']?.toString() ?? m['id'].toString()));
        }
      } else if (device.caps['listApps'] == true) {
        final r = await ssap.request('com.webos.applicationManager/listApps');
        for (final a in (r['apps'] as List? ?? [])) {
          final m = (a as Map).cast<String, dynamic>();
          list.add(AppInfo(m['id'].toString(), m['title']?.toString() ?? m['id'].toString()));
        }
      }
    } catch (_) {}
    if (list.isEmpty && sshOk) {
      final out = await ssh.run(r'for d in /usr/palm/applications /media/cryptofs/apps/usr/palm/applications; do ls "$d" 2>/dev/null; done', stderr: false);
      for (final id in out.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty)) { list.add(AppInfo(id, id)); }
    }
    list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    apps = list; notifyListeners();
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
      throw TvError('Некорректный идентификатор приложения: $id');
    }
    final systemNamespace = id.startsWith('com.webos.') ||
        id.startsWith('com.palm.') ||
        id.startsWith('com.lge.');
    if (protectedIds.contains(id) || systemNamespace) {
      throw TvError('Удаление системных приложений запрещено: $id');
    }
    if (!apps.any((app) => app.id == id)) {
      throw TvError('Приложение отсутствует в текущем списке. Обновите список приложений.');
    }
    await ensureSsh();
    await ssh.luna('com.webos.appInstallService/remove', {'id': id});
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

  Future<void> installIpk(File file, void Function(String) onStatus) async {
    await ensureSsh();
    final base = file.uri.pathSegments.last;
    final id = base.replaceAll(RegExp(r'\.ipk$', caseSensitive: false), '').replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '.');
    final remote = '/tmp/weboscope_$base';
    onStatus('Загрузка $base на ТВ...');
    final sftp = await ssh.sftp();
    final rf = await sftp.open(remote, mode: SftpFileOpenMode.create | SftpFileOpenMode.write | SftpFileOpenMode.truncate);
    await rf.writeBytes(await file.readAsBytes());
    await rf.close();
    onStatus('Установка $id...');
    var confirmed = false;
    try {
      await for (final m in ssh.lunaSubscribe('com.webos.appInstallService/dev/install',
          {'id': id, 'ipkUrl': remote, 'subscribe': true})) {
        if (m['returnValue'] == false) throw TvError(m['errorText']?.toString() ?? 'install error');
        final state = m['state']?.toString() ?? '';
        final prog = m['progress'];
        onStatus('$state ${prog != null ? "$prog%" : ""}');
        if (state == 'installed' || state == 'Installed') { confirmed = true; onStatus('Установлено'); break; }
        if (state.contains('fail') || state.contains('Fail')) throw TvError('Установка не удалась: $state');
      }
    } finally {
      try { await ssh.run('rm -f ${_shellQuote(remote)}', stderr: false); } catch (_) {}
    }
    if (!confirmed) throw TvError('Установка завершилась без подтверждения от ТВ');
    await refreshApps();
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

  static const _blockDir = '/var/preferences/com.webos.applicationManager/blockedSystemAppList';
  Future<String> _blockFile() async {
    final out = await ssh.run('ls $_blockDir/*.json 2>/dev/null | head -n1', stderr: false);
    final t = out.trim();
    return t.isEmpty ? '$_blockDir/USA.json' : t;
  }
  Future<Set<String>> _readBlockList(String file) async {
    final out = await ssh.run('cat "$file" 2>/dev/null', stderr: false);
    try {
      final decoded = jsonDecode(out);
      if (decoded is Map && decoded['blocked_system_applist'] is List) {
        return (decoded['blocked_system_applist'] as List).map((v) => v.toString()).toSet();
      }
    } catch (_) {}
    return {};
  }
  Future<void> _writeBlockList(String file, Set<String> ids) async {
    await ssh.run('mkdir -p "$_blockDir" /var/lib/weboscope');
    await ssh.run('[ -f /var/lib/weboscope/blocklist.orig.json ] || cp "$file" /var/lib/weboscope/blocklist.orig.json 2>/dev/null; true');
    final currentText = await ssh.run('cat "$file" 2>/dev/null', stderr: false);
    final document = <String, dynamic>{};
    try {
      final decoded = jsonDecode(currentText);
      if (decoded is Map) document.addAll(decoded.cast<String, dynamic>());
    } catch (_) {}
    document['blocked_system_applist'] = ids.toList();
    final sftp = await ssh.sftp();
    final tmp = await sftp.open('$file.tmp', mode: SftpFileOpenMode.create | SftpFileOpenMode.write | SftpFileOpenMode.truncate);
    await tmp.writeBytes(Uint8List.fromList(utf8.encode(jsonEncode(document))));
    await tmp.close();
    await ssh.run('mv -f "$file.tmp" "$file"');
  }
  bool _isProtectedAppId(String id) =>
      protectedIds.contains(id) || id.startsWith('com.webos.') ||
      id.startsWith('com.palm.') || id.startsWith('com.lge.');

  Future<List<DebloatApp>> debloatApps() async {
    await ensureSsh();
    final out = await ssh.run(
      r'for d in /usr/palm/applications /media/system/apps/usr/palm/applications /media/cryptofs/apps/usr/palm/applications; do ls "$d" 2>/dev/null; done',
      stderr: false,
    );
    final ids = out.split('\n').map((e) => e.trim()).where((e) =>
      RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(e)).toSet();
    for (final app in apps) {
      if (RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(app.id)) ids.add(app.id);
    }
    final hidden = await _readBlockList(await _blockFile());
    final journal = registry.journal(device.id);
    final managed = ((journal['hidden'] as List?) ?? []).map((e) => e.toString()).toSet();
    final titles = {for (final app in apps) app.id: app.title};
    return ids.map((id) => DebloatApp(
      id, titles[id] ?? id, hidden.contains(id), _isProtectedAppId(id),
      managedByApp: managed.contains(id),
    )).toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }

  Future<void> hideApps(List<String> ids) async {
    await ensureSsh();
    final safeIds = ids.where((id) =>
      RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(id) && !_isProtectedAppId(id)).toSet();
    if (safeIds.isEmpty) return;
    final file = await _blockFile();
    final current = await _readBlockList(file)..addAll(safeIds);
    await _writeBlockList(file, current);
    final journal = registry.journal(device.id);
    final managed = ((journal['hidden'] as List?) ?? []).map((e) => e.toString()).toSet()..addAll(safeIds);
    journal['hidden'] = managed.toList();
    await registry.setJournal(device.id, journal);
  }

  Future<void> showApps(List<String> ids) async {
    await ensureSsh();
    final journal = registry.journal(device.id);
    final managed = ((journal['hidden'] as List?) ?? []).map((e) => e.toString()).toSet();
    final selected = ids.toSet().intersection(managed);
    if (selected.isEmpty) return;
    final file = await _blockFile();
    final current = await _readBlockList(file)..removeAll(selected);
    await _writeBlockList(file, current);
    managed.removeAll(selected);
    journal['hidden'] = managed.toList();
    await registry.setJournal(device.id, journal);
  }

  Future<void> restoreAll() async {
    await ensureSsh();
    final journal = registry.journal(device.id);
    final managed = ((journal['hidden'] as List?) ?? []).map((e) => e.toString()).toSet();
    if (managed.isEmpty) return;
    final file = await _blockFile();
    final current = await _readBlockList(file)..removeAll(managed);
    await _writeBlockList(file, current);
    journal['hidden'] = <String>[];
    await registry.setJournal(device.id, journal);
  }
  static const _promoKeys = [
    ['general', 'homePromotion'], ['option', 'livePlus'], ['other', 'contentRecommendation'],
  ];
  Future<void> promosOff() async {
    await ensureSsh();
    final j = registry.journal(device.id);
    final settings = ((j['settings'] as Map?) ?? {}).cast<String, String>();
    final failures = <String>[];
    final unsupported = <String>[];
    var alreadyOff = 0;
    for (final ck in _promoKeys) {
      final key = '${ck[0]}/${ck[1]}';
      try {
        final r = await ssh.luna(
          'com.webos.settingsservice/getSystemSettings',
          {'category': ck[0], 'keys': [ck[1]]},
        );
        final cur = ((r['settings'] as Map?) ?? {})[ck[1]]?.toString();
        if (cur == null) {
          unsupported.add(key);
          continue;
        }
        if (cur.toLowerCase() == 'off') {
          alreadyOff++;
          continue;
        }
        // Persist the original value before attempting the write: a timeout or
        // transport error can happen after the TV has applied the setting.
        settings.putIfAbsent(key, () => cur);
        await ssh.luna(
          'com.webos.settingsservice/setSystemSettings',
          {'category': ck[0], 'settings': {ck[1]: 'off'}},
        );
      } catch (e) {
        failures.add('$key ($e)');
      }
    }
    j['settings'] = settings;
    await registry.setJournal(device.id, j);
    final issues = <String>[
      ...failures,
      ...unsupported.map((key) => '$key (не поддерживается телевизором)'),
    ];
    if (issues.isNotEmpty) {
      throw TvError(
        'Не удалось отключить все параметры: ${issues.join('; ')}. '
        'Исходные значения сохранены в журнале, где они были получены.',
      );
    }
    if (settings.isEmpty && alreadyOff == 0) {
      throw TvError(
        'Телевизор не вернул поддерживаемые параметры для отключения'
        '${unsupported.isNotEmpty ? ': ${unsupported.join(', ')}' : ''}.',
      );
    }
  }
  Future<void> promosRestore() async {
    await ensureSsh();
    final j = registry.journal(device.id);
    final settings = ((j['settings'] as Map?) ?? {}).cast<String, String>();
    final remaining = <String, String>{};
    for (final e in settings.entries) {
      final parts = e.key.split('/');
      if (parts.length != 2) {
        remaining[e.key] = e.value;
        continue;
      }
      try {
        await ssh.luna('com.webos.settingsservice/setSystemSettings', {
          'category': parts[0],
          'settings': {parts[1]: e.value},
        });
      } catch (_) {
        remaining[e.key] = e.value;
      }
    }
    j['settings'] = remaining;
    await registry.setJournal(device.id, j);
    if (remaining.isNotEmpty) {
      throw TvError('Не удалось восстановить настройки: ${remaining.keys.join(', ')}. Исходные значения сохранены для повторной попытки.');
    }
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
enum LinkState { offline, connecting, pairing, ready, standby }

class TvError implements Exception {
  final String msg;
  TvError(this.msg);
  @override
  String toString() => msg;
}

class PairError extends TvError { PairError(super.msg); }
class ServiceMissing extends TvError { ServiceMissing(super.msg); }
class Unsupported extends TvError { Unsupported(super.msg); }

class TvDevice {
  String id, name, ip;
  String? mac, model, firmware, webOsVersion;
  int? wsPort;
  bool? wsSecure;
  bool allowInsecureWs;
  Map<String, bool> caps;
  TvDevice({required this.id, required this.name, required this.ip,
      this.mac, this.model, this.firmware, this.webOsVersion, this.wsPort, this.wsSecure,
      this.allowInsecureWs = false, Map<String, bool>? caps}) : caps = caps ?? {};
  bool get legacy {
    final m = RegExp(r'^(\d+)').firstMatch(firmware ?? '');
    return m != null && int.parse(m.group(1)!) < 4;
  }
  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'ip': ip, 'mac': mac, 'model': model,
        'firmware': firmware, 'webOsVersion': webOsVersion,
        'wsPort': wsPort, 'wsSecure': wsSecure,
        'allowInsecureWs': allowInsecureWs, 'caps': caps,
      };
  factory TvDevice.fromJson(Map<String, dynamic> j) => TvDevice(
        id: j['id'], name: j['name'], ip: j['ip'], mac: j['mac'],
        model: j['model'], firmware: j['firmware'],
        webOsVersion: j['webOsVersion']?.toString(), wsPort: j['wsPort'],
        wsSecure: j['wsSecure'], allowInsecureWs: j['allowInsecureWs'] == true,
        caps: ((j['caps'] as Map?) ?? {}).map((k, v) => MapEntry(k.toString(), v == true)),
      );
}

class AppInfo {
  final String id;
  final String title;
  final bool? removable;
  final bool? systemApp;
  final String? folderPath;
  final String? version;

  AppInfo(
    this.id,
    this.title, {
    this.removable,
    this.systemApp,
    this.folderPath,
    this.version,
  });

  bool get isSystemApp {
    final packageId = id.toLowerCase();
    if (systemApp == true ||
        removable == false ||
        packageId.startsWith('com.webos.') ||
        packageId.startsWith('com.palm.') ||
        packageId.startsWith('com.lge.')) {
      return true;
    }

    // These are firmware-owned locations. cryptofs is deliberately excluded:
    // it can contain both preloaded and user-installed applications.
    final path = folderPath?.toLowerCase();
    return path != null &&
        (path.startsWith('/usr/palm/applications/') ||
            path.startsWith('/mnt/otncabi/usr/palm/applications/'));
  }

  bool get canUninstall => !isSystemApp && removable == true;
}
class FsEntry {
  final String name, path; final bool dir; final int size;
  FsEntry(this.name, this.path, this.dir, this.size);
}
class Discovered { final String ip; String? name, model, location; Discovered(this.ip); }
class DebloatApp {
  final String id, title;
  final bool hidden, protected, managedByApp;
  DebloatApp(
    this.id,
    this.title,
    this.hidden,
    this.protected, {
    this.managedByApp = false,
  });
}
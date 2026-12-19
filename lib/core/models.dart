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
  String? mac, model, firmware;
  int? wsPort;
  bool? wsSecure;
  bool allowInsecureWs;
  Map<String, bool> caps;
  TvDevice({required this.id, required this.name, required this.ip,
      this.mac, this.model, this.firmware, this.wsPort, this.wsSecure,
      this.allowInsecureWs = false, Map<String, bool>? caps}) : caps = caps ?? {};
  bool get legacy {
    final m = RegExp(r'^(\d+)').firstMatch(firmware ?? '');
    return m != null && int.parse(m.group(1)!) < 4;
  }
  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'ip': ip, 'mac': mac, 'model': model,
        'firmware': firmware, 'wsPort': wsPort, 'wsSecure': wsSecure,
        'allowInsecureWs': allowInsecureWs, 'caps': caps,
      };
  factory TvDevice.fromJson(Map<String, dynamic> j) => TvDevice(
        id: j['id'], name: j['name'], ip: j['ip'], mac: j['mac'],
        model: j['model'], firmware: j['firmware'], wsPort: j['wsPort'],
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

  bool get canUninstall {
    if (systemApp == true ||
        removable == false ||
        id.startsWith('com.webos.') ||
        id.startsWith('com.palm.') ||
        id.startsWith('com.lge.')) {
      return false;
    }
    // Never infer removability from an install path: cryptofs can also
    // contain preloaded/system apps. Require the TV's explicit SAM flag.
    return removable == true;
  }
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
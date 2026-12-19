import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'i18n.dart';
import 'models.dart';

class Vault {
  final _s = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
  Future<String?> getClientKey(String id) => _s.read(key: 'tv/$id/clientKey');
  Future<void> setClientKey(String id, String v) => _s.write(key: 'tv/$id/clientKey', value: v);
  Future<void> clearClientKey(String id) => _s.delete(key: 'tv/$id/clientKey');
  Future<String?> getSshPass(String id) => _s.read(key: 'tv/$id/sshPass');
  Future<void> setSshPass(String id, String v) => _s.write(key: 'tv/$id/sshPass', value: v);
  Future<String?> getSshKey(String id) => _s.read(key: 'tv/$id/sshKey');
  Future<void> setSshKey(String id, String v) => _s.write(key: 'tv/$id/sshKey', value: v);
  Future<void> clearSshKey(String id) => _s.delete(key: 'tv/$id/sshKey');
  Future<String?> getHostFp(String id) => _s.read(key: 'tv/$id/hostFp');
  Future<void> setHostFp(String id, String v) => _s.write(key: 'tv/$id/hostFp', value: v);
  Future<String?> getSsapCert(String id) => _s.read(key: 'tv/$id/ssapCert');
  Future<void> setSsapCert(String id, String v) => _s.write(key: 'tv/$id/ssapCert', value: v);
  Future<void> clearSsapCert(String id) => _s.delete(key: 'tv/$id/ssapCert');
  Future<void> forget(String id) async {
    for (final k in ['clientKey', 'sshPass', 'sshKey', 'hostFp', 'ssapCert']) { await _s.delete(key: 'tv/$id/$k'); }
  }
}

class Registry extends ChangeNotifier {
  final List<TvDevice> devices = [];
  String? activeId;
  String locale = 'ru';
  SharedPreferences? _p;
  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final raw = _p!.getString('devices');
    if (raw != null) {
      for (final j in jsonDecode(raw) as List) { devices.add(TvDevice.fromJson((j as Map).cast<String, dynamic>())); }
    }
    activeId = _p!.getString('activeId');
    if (activeId == null && devices.isNotEmpty) activeId = devices.first.id;
    locale = _p!.getString('locale') ?? 'ru';
    gLocale = locale;
  }
  Future<void> setLocale(String l) async { locale = l; gLocale = l; await _p?.setString('locale', l); notifyListeners(); }
  Future<void> save() async {
    await _p?.setString('devices', jsonEncode(devices.map((d) => d.toJson()).toList()));
    if (activeId != null) await _p?.setString('activeId', activeId!);
    notifyListeners();
  }
  TvDevice? get active => devices.where((d) => d.id == activeId).firstOrNull;
  TvDevice? byId(String id) => devices.where((d) => d.id == id).firstOrNull;
  Future<void> add(TvDevice d) async { devices.add(d); activeId = d.id; await save(); }
  Future<void> remove(String id) async {
    devices.removeWhere((d) => d.id == id);
    if (activeId == id) activeId = devices.firstOrNull?.id;
    await save();
  }
  Future<void> setActive(String id) async { activeId = id; await save(); }
  Map<String, dynamic> journal(String id) {
    final raw = _p?.getString('journal_$id');
    return raw == null ? {'hidden': <String>[], 'settings': <String, String>{}} : (jsonDecode(raw) as Map).cast<String, dynamic>();
  }
  Future<void> setJournal(String id, Map<String, dynamic> j) async => _p?.setString('journal_$id', jsonEncode(j));
  List<String> shellHistory(String id) => _p?.getStringList('shell_$id') ?? [];
  Future<void> setShellHistory(String id, List<String> h) async => _p?.setStringList('shell_$id', h);
}

class Log {
  static File? _f;
  static Future<void> init() async {
    try {
      final d = await getApplicationSupportDirectory();
      _f = File('${d.path}/weboscope.log');
      if (_f!.existsSync() && _f!.lengthSync() > 1000000) await _f!.writeAsString('');
    } catch (_) {}
  }
  static void i(String tag, String msg) => _w('I', tag, msg);
  static void e(String tag, String msg) => _w('E', tag, msg);
  static void _w(String lvl, String tag, String msg) {
    final line = '${DateTime.now().toIso8601String()} $lvl/$tag: $msg';
    debugPrint(line);
    try { _f?.writeAsStringSync('$line\n', mode: FileMode.append, flush: false); } catch (_) {}
  }
  static String? get path => _f?.path;
}
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'debloat_catalog.dart';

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
  String localePreference = 'system';
  bool allowUnsafeMode = false;
  bool allowPotentiallyUnsafeTweaks = false;
  bool showSystemApps = false;
  String themeModePreference = 'dark';
  String themeColorPreference = 'teal';
  List<DebloatCatalogEntry> customDebloatEntries = [];

  Future<void> setCustomDebloatEntries(List<DebloatCatalogEntry> entries) async {
    if (entries.length > 500) {
      throw TvError('A custom Debloat list may contain at most 500 entries');
    }
    final ids = <String>{};
    for (final entry in entries) {
      validateCustomDebloatEntry(entry);
      final lowerId = entry.id.toLowerCase();
      if (debloatCatalog.any((item) => item.id.toLowerCase() == lowerId)) {
        throw TvError('This package ID is already in the built-in Debloat catalogue');
      }
      if (!ids.add(lowerId)) {
        throw TvError('Duplicate package ID in the custom Debloat list: ${entry.id}');
      }
    }
    customDebloatEntries = List.unmodifiable(
      entries.map((entry) => DebloatCatalogEntry(
        entry.id,
        entry.category,
        custom: true,
      )),
    );
    await _p?.setString(
      'customDebloatEntries',
      encodeCustomDebloatList(customDebloatEntries),
    );
    notifyListeners();
  }

  Future<void> addCustomDebloatEntry(DebloatCatalogEntry entry) async {
    validateCustomDebloatEntry(entry);
    final lowerId = entry.id.toLowerCase();
    if (debloatCatalog.any((item) => item.id.toLowerCase() == lowerId) ||
        customDebloatEntries.any((item) => item.id.toLowerCase() == lowerId)) {
      throw TvError('This package ID is already in a Debloat list');
    }
    await setCustomDebloatEntries([
      ...customDebloatEntries,
      DebloatCatalogEntry(entry.id, entry.category, custom: true),
    ]);
  }

  Future<void> removeCustomDebloatEntry(String id) async {
    await setCustomDebloatEntries(
      customDebloatEntries.where((entry) => entry.id != id).toList(),
    );
  }

  Future<void> setShowSystemApps(bool value) async {
    showSystemApps = value;
    await _p?.setBool('showSystemApps', value);
    notifyListeners();
  }

  Future<void> setThemeModePreference(String value) async {
    if (!{'system', 'light', 'dark'}.contains(value)) return;
    themeModePreference = value;
    await _p?.setString('themeModePreference', value);
    notifyListeners();
  }

  Future<void> setThemeColorPreference(String value) async {
    if (!{'dynamic', 'teal', 'blue', 'indigo', 'green', 'orange', 'rose'}.contains(value)) return;
    themeColorPreference = value;
    await _p?.setString('themeColorPreference', value);
    notifyListeners();
  }

  Future<void> setAllowUnsafeMode(bool value) async {
    allowUnsafeMode = value;
    await _p?.setBool('allowUnsafeMode', value);
    notifyListeners();
  }
  Future<void> setAllowPotentiallyUnsafeTweaks(bool value) async {
    allowPotentiallyUnsafeTweaks = value;
    await _p?.setBool('allowPotentiallyUnsafeTweaks', value);
    notifyListeners();
  }
  SharedPreferences? _p;
  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final raw = _p!.getString('devices');
    if (raw != null) {
      for (final j in jsonDecode(raw) as List) { devices.add(TvDevice.fromJson((j as Map).cast<String, dynamic>())); }
    }
    activeId = _p!.getString('activeId');
    allowUnsafeMode = _p!.getBool('allowUnsafeMode') ?? false;
    allowPotentiallyUnsafeTweaks = _p!.getBool('allowPotentiallyUnsafeTweaks') ?? false;
    showSystemApps = _p!.getBool('showSystemApps') ?? false;
    final savedThemeMode = _p!.getString('themeModePreference');
    themeModePreference = {'system', 'light', 'dark'}.contains(savedThemeMode)
        ? savedThemeMode!
        : 'dark';
    final savedThemeColor = _p!.getString('themeColorPreference');
    themeColorPreference = {
      'dynamic', 'teal', 'blue', 'indigo', 'green', 'orange', 'rose'
    }.contains(savedThemeColor) ? savedThemeColor! : 'teal';
    final customList = _p!.getString('customDebloatEntries');
    if (customList != null && customList.isNotEmpty) {
      try {
        customDebloatEntries = parseCustomDebloatList(customList);
      } catch (error) {
        Log.e('debloat', 'Ignoring invalid saved custom list: $error');
      }
    }
    if (activeId == null && devices.isNotEmpty) activeId = devices.first.id;
    final savedPreference = _p!.getString('localePreference');
    if (savedPreference == 'system' || savedPreference == 'ru' || savedPreference == 'en') {
      localePreference = savedPreference!;
    } else {
      // Migrate an explicit language choice from older app versions.
      final legacyLocale = _p!.getString('locale');
      localePreference = legacyLocale == 'ru' || legacyLocale == 'en' ? legacyLocale! : 'system';
      if (localePreference != 'system') {
        await _p!.setString('localePreference', localePreference);
      }
    }
  }
  Future<void> setLocalePreference(String value) async {
    if (value != 'system' && value != 'ru' && value != 'en') return;
    localePreference = value;
    await _p?.setString('localePreference', value);
    notifyListeners();
  }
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
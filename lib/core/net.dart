import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:network_info_plus/network_info_plus.dart';
import 'models.dart';
import 'store.dart';

Future<List<Discovered>> ssdpDiscover({Duration timeout = const Duration(seconds: 4)}) async {
  final found = <String, Discovered>{};
  final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  sock.broadcastEnabled = true;
  const sts = [
    'urn:lge-com:service:webos-second-screen:1',
    'urn:schemas-upnp-org:device:MediaRenderer:1',
  ];
  for (final st in sts) {
    final req = 'M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 3\r\nST: $st\r\n\r\n';
    sock.send(utf8.encode(req), InternetAddress('239.255.255.250'), 1900);
  }
  final deadline = DateTime.now().add(timeout);
  try {
    await for (final ev in sock.timeout(timeout, onTimeout: (s) => s.close())) {
      if (DateTime.now().isAfter(deadline)) break;
      if (ev != RawSocketEvent.read) continue;
      final d = sock.receive();
      if (d == null) continue;
      final txt = utf8.decode(d.data, allowMalformed: true);
      if (!txt.startsWith('HTTP/1.1 200')) continue;
      final ip = d.address.address;
      final loc = RegExp(r'LOCATION:\s*(.+)', caseSensitive: false).firstMatch(txt)?.group(1)?.trim();
      final disc = Discovered(ip);
      disc.location = loc;
      found.putIfAbsent(ip, () => disc);
    }
  } catch (_) {}
  sock.close();
  for (final r in found.values) {
    if (r.location == null) continue;
    try {
      final hc = HttpClient()..connectionTimeout = const Duration(seconds: 3);
      final rq = await hc.getUrl(Uri.parse(r.location!)).timeout(const Duration(seconds: 3));
      final rs = await rq.close().timeout(const Duration(seconds: 3));
      final xml = await utf8.decoder.bind(rs).join().timeout(const Duration(seconds: 3));
      r.name = RegExp(r'<friendlyName>([^<]+)').firstMatch(xml)?.group(1);
      r.model = RegExp(r'<modelName>([^<]+)').firstMatch(xml)?.group(1);
      hc.close(force: true);
    } catch (_) {}
  }
  Log.i('ssdp', 'found ${found.length} TV(s)');
  return found.values.toList();
}

Future<void> wakeOnLan(String mac) async {
  final hex = mac.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  if (hex.length != 12) throw TvError('Некорректный MAC: $mac');
  final m = <int>[];
  for (var i = 0; i < 12; i += 2) { m.add(int.parse(hex.substring(i, i + 2), radix: 16)); }
  final pkt = <int>[...List.filled(6, 0xFF), for (var i = 0; i < 16; i++) ...m];
  final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  sock.broadcastEnabled = true;
  final targets = <InternetAddress>[InternetAddress('255.255.255.255')];
  try {
    final b = await NetworkInfo().getWifiBroadcast();
    if (b != null) targets.add(InternetAddress(b));
  } catch (_) {}
  for (var i = 0; i < 3; i++) {
    for (final t in targets) { sock.send(pkt, t, 9); }
    await Future.delayed(const Duration(milliseconds: 120));
  }
  sock.close();
  Log.i('wol', 'magic packet -> $mac');
}
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:pointycastle/export.dart' show SHA256Digest;
import 'models.dart';
import 'store.dart';

const _manifest = {
  'manifestVersion': 1,
  'appVersion': '1.0',
  'permissions': [
    'LAUNCH', 'LAUNCH_WEBAPP', 'APP_TO_APP', 'CLOSE', 'CONTROL_AUDIO',
    'CONTROL_DISPLAY', 'CONTROL_INPUT_MEDIA_PLAYBACK', 'CONTROL_INPUT_TV',
    'CONTROL_POWER', 'READ_APP_STATUS', 'READ_CURRENT_CHANNEL',
    'READ_INPUT_DEVICE_LIST', 'READ_NETWORK_STATE', 'READ_RUNNING_APPS',
    'READ_TV_CHANNEL_LIST', 'WRITE_NOTIFICATION_TOAST', 'READ_POWER_STATE',
    'READ_SETTINGS', 'CONTROL_TV_SCREEN', 'READ_INSTALLED_APPS',
    'WRITE_NOTIFICATION_ALERT', 'CONTROL_INPUT_TEXT', 'CONTROL_MOUSE_AND_KEYBOARD',
  ],
};

class SsapTlsPinMismatch implements Exception {
  @override
  String toString() => 'TLS-сертификат телевизора изменился. Проверьте устройство и выполните повторное сопряжение.';
}

String _certificateSha256(X509Certificate cert) => SHA256Digest()
    .process(cert.der)
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

class SsapClient {
  SsapClient(this.device, this.vault, this.onState);
  final TvDevice device;
  final Vault vault;
  final void Function() onState;
  LinkState state = LinkState.offline;
  String? status;
  WebSocket? _ws;
  StreamSubscription? _sub;
  Timer? _retry;
  int _seq = 0, _backoff = 500;
  bool _stopped = true;
  String? _key;
  Completer<void>? _reg;
  final _waiters = <String, Completer<Map<String, dynamic>>>{};
  final _subs = <String, void Function(Map<String, dynamic>)>{};

  /// Uses platform trust for valid certificates and TOFU pinning for
  /// self-signed webOS certificates. A changed pin is rejected.
  Future<WebSocket> connectSocket(String url, {Duration timeout = const Duration(seconds: 5)}) async {
    final secure = Uri.tryParse(url)?.scheme.toLowerCase() == 'wss';
    final known = secure ? await vault.getSsapCert(device.id) : null;
    String? firstSeen;
    var pinMismatch = false;

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..badCertificateCallback = (cert, host, port) {
        if (!secure) return false;
        final actual = _certificateSha256(cert);
        if (known == '@trusted') {
          pinMismatch = true;
          return false;
        }
        if (known != null) {
          final expected = known.startsWith('sha256:') ? known.substring(7) : known;
          final matches = actual == expected;
          if (!matches) pinMismatch = true;
          return matches;
        }
        firstSeen = actual;
        return true;
      };

    try {
      final socket = await WebSocket.connect(url, customClient: client).timeout(timeout);
      if (secure && known == null) {
        // First connection: remember a self-signed pin, or that platform
        // certificate validation succeeded.
        await vault.setSsapCert(device.id, firstSeen == null ? '@trusted' : 'sha256:$firstSeen');
      }
      return socket;
    } catch (e) {
      if (pinMismatch) throw SsapTlsPinMismatch();
      rethrow;
    } finally {
      client.close();
    }
  }

  void start() { if (!_stopped) return; _stopped = false; _connect(); }
  void stop() {
    _stopped = true; _retry?.cancel(); _closeSocket(); _failWaiters('stopped');
    state = LinkState.offline; onState();
  }
  void retryNow() {
    _retry?.cancel();
    _closeSocket();
    _failWaiters('retry');
    _subs.clear();
    _backoff = 500;
    if (!_stopped) _connect();
  }
  void markStandby() { state = LinkState.standby; status = 'ТВ в режиме ожидания'; onState(); }

  Future<void> _connect() async {
    if (_stopped) return;
    state = LinkState.connecting; status = null; onState();
    // Prefer TLS regardless of the previously successful endpoint. Keep WS
    // only as a compatibility fallback for older webOS releases.
    final eps = <List<Object>>[[3001, true]];
    if (device.wsPort != null && device.wsPort != 3001 && device.wsSecure == true) {
      eps.add([device.wsPort!, true]);
    }
    if (device.allowInsecureWs) eps.add([3000, false]);
    Object? err;
    for (final e in eps) {
      try { await _open(e[0] as int, e[1] as bool); return; }
      catch (x) {
        err = x;
        _closeSocket();
        if (x is PairError || x is SsapTlsPinMismatch) break;
      }
    }
    if (_stopped) return;
    if (err is SsapTlsPinMismatch) {
      state = LinkState.offline;
      status = err.toString();
      onState();
      _retry = Timer(const Duration(seconds: 30), _connect);
      return;
    }
    if (err is PairError) {
      state = LinkState.offline; status = 'Сопряжение отклонено на ТВ'; onState();
      _retry = Timer(const Duration(seconds: 15), _connect); return;
    }
    state = LinkState.offline; status = 'ТВ недоступен'; onState();
    Log.e('ssap', '${device.ip}: $err');
    _retry = Timer(Duration(milliseconds: _backoff), _connect);
    _backoff = (_backoff * 2).clamp(500, 30000);
  }

  Future<void> _open(int port, bool secure) async {
    final url = '${secure ? 'wss' : 'ws'}://${device.ip}:$port';
    final ws = await connectSocket(url);
    ws.pingInterval = const Duration(seconds: 5);
    _ws = ws;
    _sub = ws.listen(_onMsg, onDone: _onDone, onError: (Object _) {}, cancelOnError: true);
    _key = await vault.getClientKey(device.id);
    _reg = Completer<void>();
    ws.add(jsonEncode({
      'type': 'register', 'id': 'register_0',
      'payload': {
        if (_key != null) 'client-key': _key,
        'forcePairing': false, 'pairingType': 'PROMPT', 'manifest': _manifest,
      },
    }));
    await _reg!.future.timeout(Duration(seconds: _key == null ? 60 : 10));
    device.wsPort = port; device.wsSecure = secure;
    state = LinkState.ready; status = null; _backoff = 500;
    Log.i('ssap', '${device.ip} ready via $url');
    onState();
  }

  void _onMsg(dynamic raw) {
    Map<String, dynamic> m;
    try { m = (jsonDecode(raw as String) as Map).cast<String, dynamic>(); } catch (_) { return; }
    final type = m['type']; final id = m['id']?.toString();
    final payload = ((m['payload'] as Map?) ?? {}).cast<String, dynamic>();
    if (type == 'registered') {
      final k = payload['client-key'] as String?;
      if (k != null) { _key = k; vault.setClientKey(device.id, k); }
      if (_reg != null && !_reg!.isCompleted) _reg!.complete();
      return;
    }
    if (id == 'register_0') {
      if (type == 'response') {
        state = LinkState.pairing; status = 'Подтвердите подключение на экране ТВ'; onState();
      } else if (type == 'error') {
        final e = PairError(m['error']?.toString() ?? 'pair error');
        if (_reg != null && !_reg!.isCompleted) _reg!.completeError(e);
      }
      return;
    }
    if (id == null) return;
    final w = _waiters.remove(id);
    if (w != null && !w.isCompleted) { w.complete(m); return; }
    final s = _subs[id];
    if (s != null && payload.isNotEmpty) s(payload);
  }

  void _onDone() {
    final code = _ws?.closeCode;
    _ws = null; _sub?.cancel(); _sub = null;
    _failWaiters('connection closed'); _subs.clear();
    final pairing = _reg != null && !_reg!.isCompleted;
    if (pairing) { _reg!.completeError(TvError('closed during pairing')); return; }
    if (_stopped) return;
    if (code == 1008) {
      markStandby(); _retry = Timer(const Duration(seconds: 30), _connect);
    } else {
      state = LinkState.offline; status = 'Соединение потеряно'; onState();
      _retry = Timer(Duration(milliseconds: _backoff), _connect);
      _backoff = (_backoff * 2).clamp(500, 30000);
    }
  }

  void _closeSocket() { try { _ws?.close(); } catch (_) {} _ws = null; _sub?.cancel(); _sub = null; }
  void _failWaiters(String why) {
    for (final w in _waiters.values) { if (!w.isCompleted) w.completeError(TvError(why)); }
    _waiters.clear();
  }

  Map<String, dynamic> _check(Map<String, dynamic> m) {
    final p = ((m['payload'] as Map?) ?? {}).cast<String, dynamic>();
    if (m['type'] == 'error') {
      final e = m['error']?.toString() ?? 'error';
      if (e.contains('404')) throw ServiceMissing(e);
      throw TvError(e);
    }
    if (p['returnValue'] == false) throw TvError(p['errorText']?.toString() ?? 'returnValue=false');
    return p;
  }

  Future<Map<String, dynamic>> request(String uri,
      [Map<String, dynamic> payload = const {}, Duration timeout = const Duration(seconds: 8)]) async {
    final ws = _ws;
    if (state != LinkState.ready || ws == null) throw TvError('SSAP не подключён');
    final id = 'r${_seq++}';
    final c = Completer<Map<String, dynamic>>();
    _waiters[id] = c;
    ws.add(jsonEncode({'id': id, 'type': 'request', 'uri': 'ssap://$uri', 'payload': payload}));
    try { return _check(await c.future.timeout(timeout)); }
    finally { _waiters.remove(id); }
  }

  Future<void> subscribe(String uri, Map<String, dynamic> payload,
      void Function(Map<String, dynamic>) cb) async {
    final ws = _ws;
    if (state != LinkState.ready || ws == null) throw TvError('SSAP не подключён');
    final id = 'r${_seq++}';
    final c = Completer<Map<String, dynamic>>();
    _waiters[id] = c;
    ws.add(jsonEncode({'id': id, 'type': 'subscribe', 'uri': 'ssap://$uri', 'payload': payload}));
    try { _check(await c.future.timeout(const Duration(seconds: 8))); _subs[id] = cb; }
    finally { _waiters.remove(id); }
  }

  Future<bool> probe(String uri, [Map<String, dynamic> p = const {}]) async {
    try { await request(uri, p); return true; } catch (_) { return false; }
  }
}

class PointerClient {
  PointerClient(this.ssap);
  final SsapClient ssap;
  WebSocket? _ws;
  Future<void> _ensure() async {
    if (_ws != null) return;
    final r = await ssap.request('com.webos.service.networkinput/getPointerInputSocket');
    final path = r['socketPath'] as String;
    final ws = await ssap.connectSocket(path);
    ws.listen((_) {}, onDone: () { _ws = null; }, onError: (Object _) { _ws = null; });
    _ws = ws;
  }
  Future<void> _send(String s) async {
    for (var a = 0; a < 2; a++) {
      try { await _ensure(); _ws!.add(s); return; } catch (e) { reset(); if (a == 1) rethrow; }
    }
  }
  Future<void> button(String name) => _send('type:button\nname:$name\n\n');
  Future<void> move(num dx, num dy, {int down = 0}) =>
      _send('type:move\ndx:${dx.round()}\ndy:${dy.round()}\ndown:$down\n\n');
  Future<void> click() => _send('type:click\n\n');
  Future<void> scroll(num dx, num dy) => _send('type:scroll\ndx:${dx.round()}\ndy:${dy.round()}\n\n');
  void reset() { try { _ws?.close(); } catch (_) {} _ws = null; }
}
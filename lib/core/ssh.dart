import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:dartssh2/dartssh2.dart';
import 'package:pointycastle/export.dart';
import 'models.dart';
import 'store.dart';

const _algo = SSHAlgorithms(
  kex: [SSHKexType.x25519, SSHKexType.nistp256, SSHKexType.dh14Sha256, SSHKexType.dh14Sha1, SSHKexType.dh1Sha1],
  hostkey: [SSHHostkeyType.ed25519, SSHHostkeyType.rsaSha512, SSHHostkeyType.rsaSha256, SSHHostkeyType.rsaSha1, SSHHostkeyType.ecdsa256],
  cipher: [SSHCipherType.aes128ctr, SSHCipherType.aes256ctr, SSHCipherType.aes128cbc, SSHCipherType.aes256cbc],
  mac: [SSHMacType.hmacSha256, SSHMacType.hmacSha512, SSHMacType.hmacSha1],
);

Uint8List _lenPref(List<int> b) {
  final n = b.length;
  return Uint8List.fromList([(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255, ...b]);
}
Uint8List _derInt(BigInt v) {
  var h = v.toRadixString(16); if (h.length.isOdd) h = '0$h';
  final bytes = <int>[];
  for (var i = 0; i < h.length; i += 2) { bytes.add(int.parse(h.substring(i, i + 2), radix: 16)); }
  if (bytes.isEmpty) bytes.add(0);
  if (bytes[0] & 0x80 != 0) bytes.insert(0, 0);
  return Uint8List.fromList([0x02, ..._derLen(bytes.length), ...bytes]);
}
List<int> _derLen(int n) {
  if (n < 128) return [n];
  final t = <int>[]; var x = n;
  while (x > 0) { t.insert(0, x & 255); x >>= 8; }
  return [0x80 | t.length, ...t];
}
Uint8List _mpint(BigInt v) {
  var h = v.toRadixString(16); if (h.length.isOdd) h = '0$h';
  final bytes = <int>[];
  for (var i = 0; i < h.length; i += 2) { bytes.add(int.parse(h.substring(i, i + 2), radix: 16)); }
  if (bytes.isEmpty) bytes.add(0);
  if (bytes[0] & 0x80 != 0) bytes.insert(0, 0);
  return _lenPref(bytes);
}

class SshTransport {
  SshTransport(this.device, this.vault);
  final TvDevice device;
  final Vault vault;
  SSHClient? _c;
  SftpClient? _sftp;
  Future<void> _queue = Future.value();

  Future<SSHClient> _client() async {
    final c = _c;
    if (c != null && !c.isClosed) return c;
    final pass = await vault.getSshPass(device.id) ?? 'alpine';
    final pem = await vault.getSshKey(device.id);
    final ids = (pem != null && pem.isNotEmpty) ? SSHKeyPair.fromPem(pem) : null;
    final sock = await SSHSocket.connect(device.ip, 22, timeout: const Duration(seconds: 6));
    final cl = SSHClient(sock, username: 'root',
      identities: ids,
      onPasswordRequest: () => pass,
      algorithms: _algo,
      handshakeTimeout: const Duration(seconds: 15),
      authTimeout: const Duration(seconds: 15),
      onVerifyHostKey: (type, fp) async {
        final f = utf8.decode(fp);
        final known = await vault.getHostFp(device.id);
        if (known == null) { await vault.setHostFp(device.id, f); return true; }
        return known == f;
      });
    await cl.authenticated;
    _c = cl; _sftp = null;
    cl.done.then((_) { if (_c == cl) { _c = null; _sftp = null; } })
        .catchError((Object _) { if (_c == cl) { _c = null; _sftp = null; } });
    Log.i('ssh', '${device.ip} authenticated (key=${ids != null})');
    return cl;
  }

  Future<String> run(String cmd, {Duration timeout = const Duration(seconds: 20), bool stderr = true}) async {
    final c = await _client();
    final out = await c.run(cmd, stderr: stderr).timeout(timeout);
    return utf8.decode(out, allowMalformed: true);
  }
  Future<SftpClient> sftp() async { final c = await _client(); return _sftp ??= await c.sftp(); }
  Future<T> _locked<T>(Future<T> Function() f) {
    final run = _queue.then((_) => f());
    _queue = run.then((_) {}, onError: (Object _) {});
    return run;
  }
  String _q(Map<String, dynamic> p) => jsonEncode(p).replaceAll("'", r"'\''");
  Map<String, dynamic> _parse(String out) {
    for (final line in out.split('\n').reversed) {
      final t = line.trim();
      if (!t.startsWith('{')) continue;
      try {
        final m = (jsonDecode(t) as Map).cast<String, dynamic>();
        if (m.containsKey('returnValue')) {
          if (m['returnValue'] == false) throw TvError(m['errorText']?.toString() ?? 'luna error');
          return m;
        }
      } on TvError { rethrow; } catch (_) {}
    }
    throw TvError('luna: no JSON: ${out.trim()}');
  }
  Future<Map<String, dynamic>> luna(String uri, Map<String, dynamic> payload, {Duration timeout = const Duration(seconds: 15)}) {
    return _locked(() async {
      final out = await run("luna-send -n 1 -f luna://$uri '${_q(payload)}'", timeout: timeout, stderr: false);
      return _parse(out);
    });
  }
  Stream<Map<String, dynamic>> lunaSubscribe(String uri, Map<String, dynamic> payload) async* {
    final c = await _client();
    final s = await c.execute("luna-send -i -f luna://$uri '${_q(payload)}'");
    var buf = '';
    try {
      await for (final chunk in s.stdout) {
        buf += utf8.decode(chunk, allowMalformed: true);
        while (buf.contains('\n')) {
          final i = buf.indexOf('\n');
          final line = buf.substring(0, i).trim();
          buf = buf.substring(i + 1);
          if (!line.startsWith('{')) continue;
          try { yield (jsonDecode(line) as Map).cast<String, dynamic>(); } catch (_) {}
        }
      }
    } finally { try { s.kill(SSHSignal.KILL); } catch (_) {} }
  }

  Future<void> generateAndInstallKey() async {
    final rnd = FortunaRandom();
    rnd.seed(KeyParameter(Uint8List.fromList(List<int>.generate(32, (_) => Random.secure().nextInt(256)))));
    final gen = RSAKeyGenerator()
      ..init(ParametersWithRandom(RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64), rnd));
    final pair = gen.generateKeyPair();
    final priv = pair.privateKey;
    final e = BigInt.parse('65537');
    final n = priv.modulus!, d = priv.privateExponent!, p = priv.p!, q = priv.q!;
    final body = <int>[
      ..._derInt(BigInt.zero), ..._derInt(n), ..._derInt(e), ..._derInt(d),
      ..._derInt(p), ..._derInt(q), ..._derInt(d % (p - BigInt.one)),
      ..._derInt(d % (q - BigInt.one)), ..._derInt(q.modInverse(p)),
    ];
    final der = Uint8List.fromList([0x30, ..._derLen(body.length), ...body]);
    final b64 = base64.encode(der);
    final lines = <String>[];
    for (var i = 0; i < b64.length; i += 64) { lines.add(b64.substring(i, i + 64 > b64.length ? b64.length : i + 64)); }
    final pem = '-----BEGIN RSA PRIVATE KEY-----\n${lines.join('\n')}\n-----END RSA PRIVATE KEY-----\n';
    SSHKeyPair.fromPem(pem); // self-check parse
    final blob = <int>[..._lenPref(utf8.encode('ssh-rsa')), ..._mpint(e), ..._mpint(n)];
    final pubLine = 'ssh-rsa ${base64.encode(blob)} weboscope';
    // If an existing key was imported, use it to authorize this key rotation.
    // Password authentication remains available as a fallback for fresh devices.
    final previousPem = await vault.getSshKey(device.id);
    final previousIds = (previousPem != null && previousPem.isNotEmpty)
        ? SSHKeyPair.fromPem(previousPem)
        : null;
    final pass = await vault.getSshPass(device.id) ?? 'alpine';
    final sock = await SSHSocket.connect(device.ip, 22, timeout: const Duration(seconds: 6));
    final cl = SSHClient(sock, username: 'root', identities: previousIds,
      onPasswordRequest: () => pass, algorithms: _algo,
      handshakeTimeout: const Duration(seconds: 15), authTimeout: const Duration(seconds: 15),
      onVerifyHostKey: (type, fp) async {
        final f = utf8.decode(fp);
        final known = await vault.getHostFp(device.id);
        if (known == null) { await vault.setHostFp(device.id, f); return true; }
        return known == f;
      });
    await cl.authenticated;
    await cl.run("mkdir -p /home/root/.ssh; chmod 700 /home/root/.ssh; touch /home/root/.ssh/authorized_keys; "
        "grep -qF '$pubLine' /home/root/.ssh/authorized_keys || echo '$pubLine' >> /home/root/.ssh/authorized_keys; "
        "chmod 600 /home/root/.ssh/authorized_keys");
    await cl.close();
    await vault.setSshKey(device.id, pem);
    await close();
    Log.i('ssh', 'key installed for ${device.ip}');
  }

  Future<void> close() async { try { await _c?.close(); } catch (_) {} _c = null; _sftp = null; }
}
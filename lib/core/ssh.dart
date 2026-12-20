import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:pointycastle/export.dart';
import 'models.dart';
import 'luna_json.dart';
import 'store.dart';

const _algo = SSHAlgorithms(
  kex: [SSHKexType.x25519, SSHKexType.nistp256, SSHKexType.dh14Sha256, SSHKexType.dh14Sha1, SSHKexType.dh1Sha1],
  hostkey: [SSHHostkeyType.ed25519, SSHHostkeyType.rsaSha512, SSHHostkeyType.rsaSha256, SSHHostkeyType.rsaSha1, SSHHostkeyType.ecdsa256],
  cipher: [SSHCipherType.aes128ctr, SSHCipherType.aes256ctr, SSHCipherType.aes128cbc, SSHCipherType.aes256cbc],
  mac: [SSHMacType.hmacSha256, SSHMacType.hmacSha512, SSHMacType.hmacSha1],
);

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

String _normalizePrivateKeyPem(Map<String, String?> args) {
  final pem = args['pem'];
  if (pem == null || pem.trim().isEmpty) {
    throw const FormatException('Private key file is empty');
  }
  final keyPairs = SSHKeyPair.fromPem(pem, args['passphrase']);
  if (keyPairs.isEmpty) throw const FormatException('No supported SSH private key found');
  return keyPairs.map((key) => key.toPem()).join('\n');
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
    final messages = extractLunaJsonObjects(out).messages;
    for (final message in messages.reversed) {
      if (!message.containsKey('returnValue')) continue;
      if (message['returnValue'] == false) {
        throw TvError(
          message['errorText']?.toString() ??
              message['errorCode']?.toString() ??
              'luna error',
        );
      }
      return message;
    }
    final diagnostic = out.trim();
    final preview = diagnostic.length > 240
        ? diagnostic.substring(0, 240) + '…'
        : diagnostic;
    throw TvError('luna: no valid JSON response: $preview');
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
      // luna-send may emit pretty-printed JSON; do not assume one object per line.
      await for (final chunk in utf8.decoder.bind(s.stdout)) {
        buf += chunk;
        final batch = extractLunaJsonObjects(buf);
        buf = batch.remainder;
        for (final message in batch.messages) {
          yield message;
        }
      }
    } finally {
      try { s.kill(SSHSignal.KILL); } catch (_) {}
    }
  }

  Future<void> generateAndInstallKey() async {
    final rnd = FortunaRandom();
    rnd.seed(KeyParameter(Uint8List.fromList(
      List<int>.generate(32, (_) => Random.secure().nextInt(256)),
    )));
    final gen = RSAKeyGenerator()
      ..init(ParametersWithRandom(
        RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64),
        rnd,
      ));
    final pair = gen.generateKeyPair();
    final priv = pair.privateKey;
    final n = priv.modulus!;
    final d = priv.privateExponent!;
    final p = priv.p!;
    final q = priv.q!;
    final body = <int>[
      ..._derInt(BigInt.zero), ..._derInt(n), ..._derInt(BigInt.parse('65537')),
      ..._derInt(d), ..._derInt(p), ..._derInt(q),
      ..._derInt(d % (p - BigInt.one)),
      ..._derInt(d % (q - BigInt.one)),
      ..._derInt(q.modInverse(p)),
    ];
    final der = Uint8List.fromList([0x30, ..._derLen(body.length), ...body]);
    final b64 = base64.encode(der);
    final lines = <String>[];
    for (var i = 0; i < b64.length; i += 64) {
      lines.add(b64.substring(i, i + 64 > b64.length ? b64.length : i + 64));
    }
    final pem = '-----BEGIN RSA PRIVATE KEY-----\n${lines.join('\n')}\n-----END RSA PRIVATE KEY-----\n';
    final parsed = SSHKeyPair.fromPem(pem);
    await _installKeyPairs(parsed, storedPem: pem);
  }

  /// Imports PEM/OpenSSH private keys, installs their public counterparts on
  /// the TV, and stores normalized private keys in the app's secure storage.
  Future<void> importAndInstallKey(String privateKeyPem, {String? passphrase}) async {
    final normalizedPem = await compute(
      _normalizePrivateKeyPem,
      <String, String?>{'pem': privateKeyPem, 'passphrase': passphrase},
    );
    final keyPairs = SSHKeyPair.fromPem(normalizedPem);
    await _installKeyPairs(keyPairs, storedPem: normalizedPem);
  }

  Future<void> _installKeyPairs(
    List<SSHKeyPair> keyPairs, {
    required String storedPem,
  }) async {
    if (keyPairs.isEmpty) throw TvError('Файл не содержит поддерживаемых SSH-ключей');

    final publicLines = <String>{};
    for (final keyPair in keyPairs) {
      final blob = keyPair.toPublicKey().encode();
      final type = SSHHostKey.getType(blob);
      if (!RegExp(r'^[A-Za-z0-9@._+-]+$').hasMatch(type)) {
        throw TvError('Недопустимый тип публичного SSH-ключа');
      }
      publicLines.add('$type ${base64.encode(blob)} weboscope');
    }
    if (publicLines.isEmpty) throw TvError('Не удалось получить публичную часть SSH-ключа');

    final pass = await vault.getSshPass(device.id) ?? 'alpine';
    final existingPem = await vault.getSshKey(device.id);
    final existingIdentities = existingPem == null || existingPem.isEmpty
        ? <SSHKeyPair>[]
        : SSHKeyPair.fromPem(existingPem);
    // Include the imported keys for authentication as well. This allows
    // importing a key that is already authorized on the TV but not yet stored
    // in this app; password authentication remains available as a fallback.
    final identities = <SSHKeyPair>[
      ...existingIdentities,
      ...keyPairs,
    ];
    final sock = await SSHSocket.connect(
      device.ip,
      22,
      timeout: const Duration(seconds: 6),
    );
    SSHClient? client;
    try {
      client = SSHClient(
        sock,
        username: 'root',
        identities: identities,
        onPasswordRequest: () => pass,
        algorithms: _algo,
        handshakeTimeout: const Duration(seconds: 15),
        authTimeout: const Duration(seconds: 15),
        onVerifyHostKey: (type, fp) async {
          final fingerprint = utf8.decode(fp);
          final known = await vault.getHostFp(device.id);
          if (known == null) {
            await vault.setHostFp(device.id, fingerprint);
            return true;
          }
          return known == fingerprint;
        },
      );
      await client.authenticated;

      const authFile = '/home/root/.ssh/authorized_keys';
      final commands = <String>[
        'mkdir -p /home/root/.ssh',
        'chmod 700 /home/root/.ssh',
        'touch $authFile',
        'chmod 600 $authFile',
        for (final line in publicLines)
          "grep -qxF '$line' $authFile || printf '%s\\n' '$line' >> $authFile",
        'chmod 600 $authFile',
        'echo WEBO_KEY_INSTALL_OK',
      ];
      final script = commands.join(' && ');
      final output = utf8.decode(
        await client.run(script).timeout(const Duration(seconds: 30)),
        allowMalformed: true,
      );
      if (!output.contains('WEBO_KEY_INSTALL_OK')) {
        throw TvError('Не удалось записать публичный ключ на ТВ: ${output.trim()}');
      }

      await vault.setSshKey(device.id, storedPem);
      await close();
      Log.i('ssh', 'key installed for ${device.ip} (count=${publicLines.length})');
    } finally {
      try {
        await client?.close();
      } catch (_) {}
    }
  }

  Future<void> close() async { try { await _c?.close(); } catch (_) {} _c = null; _sftp = null; }
}
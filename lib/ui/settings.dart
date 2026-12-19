import 'dart:convert';
import 'package:dartssh2/dartssh2.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/net.dart';
import '../core/session.dart';
import '../core/store.dart';
import 'common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen(this.s, {super.key});
  final DeviceSession s;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _name = TextEditingController(text: widget.s.device.name);
  late final _ip = TextEditingController(text: widget.s.device.ip);
  late final _mac = TextEditingController(text: widget.s.device.mac ?? '');
  final _pass = TextEditingController();
  bool _keyBusy = false;

  Future<void> _copySupportAddress(String address) async {
    await Clipboard.setData(ClipboardData(text: address));
    if (mounted) snack(context, tr('copied'));
  }

  Future<void> _importSshKey(DeviceSession s) async {
    setState(() => _keyBusy = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null) return;

      final bytes = result.files.single.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception(tr('key_read_error'));
      }
      final pem = utf8.decode(bytes, allowMalformed: false).trim();
      if (pem.isEmpty) throw Exception(tr('key_read_error'));
      if (SSHKeyPair.isEncryptedPem(pem)) {
        throw Exception(tr('key_encrypted'));
      }
      final identities = SSHKeyPair.fromPem(pem);
      if (identities.isEmpty) throw Exception(tr('key_invalid'));

      final previousKey = await s.vault.getSshKey(s.device.id);
      await s.vault.setSshKey(s.device.id, pem);
      await s.ssh.close();
      s.sshOk = false;
      s.notifyListeners();

      try {
        await s.ensureSsh();
      } catch (e) {
        if (previousKey == null || previousKey.isEmpty) {
          await s.vault.clearSshKey(s.device.id);
        } else {
          await s.vault.setSshKey(s.device.id, previousKey);
        }
        await s.ssh.close();
        s.sshOk = false;
        s.notifyListeners();
        throw Exception('${tr('key_auth_failed')}: $e');
      }

      if (mounted) snack(context, tr('key_import_done'));
    } catch (e) {
      if (mounted) snack(context, e.toString());
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  @override
  void dispose() { _name.dispose(); _ip.dispose(); _mac.dispose(); _pass.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final mgr = context.watch<SessionManager>();
    final reg = context.watch<Registry>();
    return ListenableBuilder(listenable: s, builder: (context, _) => ListView(padding: const EdgeInsets.all(12), children: [
      StatusBanner(s),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('language')),
        DropdownButton<String>(
          isExpanded: true,
          value: reg.localePreference,
          items: [
            DropdownMenuItem(value: 'system', child: Text(tr('language_system'))),
            const DropdownMenuItem(value: 'en', child: Text('English')),
            const DropdownMenuItem(value: 'ru', child: Text('Русский')),
          ],
          onChanged: (value) {
            if (value != null) reg.setLocalePreference(value);
          },
        ),
      ]))),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
        TextField(controller: _name, decoration: InputDecoration(labelText: tr('name'))),
        TextField(controller: _ip, decoration: InputDecoration(labelText: tr('ip'))),
        TextField(controller: _mac, decoration: InputDecoration(labelText: tr('mac'))),
        TextField(controller: _pass, obscureText: true, decoration: InputDecoration(labelText: tr('ssh_pass'))),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          FilledButton(onPressed: () async {
            s.device.name = _name.text.trim(); s.device.ip = _ip.text.trim();
            s.device.mac = _mac.text.trim().isEmpty ? null : _mac.text.trim();
            if (_pass.text.isNotEmpty) await s.vault.setSshPass(s.device.id, _pass.text);
            await s.registry.save(); s.ssap.retryNow(); if (mounted) snack(context, tr('saved'));
          }, child: Text(tr('save'))),
          OutlinedButton(onPressed: () => guard(context, s.wake), child: Text(tr('wol'))),
          OutlinedButton(onPressed: () async {
            await mgr.repair(s.device.id);
            if (context.mounted) snack(context, tr('repair_done'));
          }, child: Text(tr('repair'))),
        ]),
      ]))),
      Card(child: SwitchListTile(
        title: Text(tr('allow_insecure_ws')),
        subtitle: Text(tr('allow_insecure_ws_desc')),
        value: s.device.allowInsecureWs,
        onChanged: (value) async {
          s.device.allowInsecureWs = value;
          await s.registry.save();
          s.ssap.retryNow();
        },
      )),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('support_project'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(tr('support_project_desc')),
        const SizedBox(height: 8),
        const Divider(),
        Text('Bitcoin (BTC)', style: Theme.of(context).textTheme.titleSmall),
        SelectableText('bc1q9snxw3sxntxcvzyetstmd57tyjcnllf20zunv5'),
        Align(alignment: Alignment.centerRight, child: TextButton.icon(
          onPressed: () => _copySupportAddress('bc1q9snxw3sxntxcvzyetstmd57tyjcnllf20zunv5'),
          icon: const Icon(Icons.copy),
          label: Text(tr('support_copy_address')),
        )),
        Text('Ethereum (ETH)', style: Theme.of(context).textTheme.titleSmall),
        SelectableText('0x9F325f199409d2f36Af00919E6388eCf930de558'),
        Align(alignment: Alignment.centerRight, child: TextButton.icon(
          onPressed: () => _copySupportAddress('0x9F325f199409d2f36Af00919E6388eCf930de558'),
          icon: const Icon(Icons.copy),
          label: Text(tr('support_copy_address')),
        )),
        Text('TON', style: Theme.of(context).textTheme.titleSmall),
        SelectableText('UQA6cjJLkmeCVCFvm57Qg2w6LQI3IxlZ37okZhmNryMZzgAp'),
        Align(alignment: Alignment.centerRight, child: TextButton.icon(
          onPressed: () => _copySupportAddress('UQA6cjJLkmeCVCFvm57Qg2w6LQI3IxlZ37okZhmNryMZzgAp'),
          icon: const Icon(Icons.copy),
          label: Text(tr('support_copy_address')),
        )),
        const SizedBox(height: 4),
        Text(tr('support_crypto_note'), style: Theme.of(context).textTheme.bodySmall),
      ]))),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('ssh_key'), style: const TextStyle(fontWeight: FontWeight.bold)),
        FutureBuilder<String?>(future: s.vault.getSshKey(s.device.id), builder: (_, snap) => Text(snap.data != null ? tr('key_present') : tr('key_absent'))),
        const SizedBox(height: 8),
        FilledButton.tonal(onPressed: _keyBusy ? null : () async {
          setState(() => _keyBusy = true);
          try { await s.installSshKey(); if (mounted) snack(context, tr('key_done')); }
          catch (e) { if (mounted) snack(context, e.toString()); }
          finally { if (mounted) setState(() => _keyBusy = false); }
        }, child: Text(_keyBusy ? '...' : tr('gen_key'))),
        OutlinedButton.icon(
          onPressed: _keyBusy ? null : () => _importSshKey(s),
          icon: const Icon(Icons.file_open),
          label: Text(tr('import_key')),
        ),
      ]))),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${tr('model')}: ${s.device.model ?? "?"}  ${tr('firmware')}: ${s.device.firmware ?? "?"}'),
        Text('${tr('ssh')}: ${s.sshOk ? tr('connected') : "${tr('no')} (${s.sshError ?? ""})"}'),
        const SizedBox(height: 8),
        Text(tr('caps')),
        ...s.device.caps.entries.map((e) => Text('${e.key}: ${e.value ? tr('yes') : tr('no')}')),
      ]))),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddDeviceScreen())), icon: const Icon(Icons.add), label: Text(tr('add_tv')))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton.icon(onPressed: () async { if (await confirm(context, tr('forget_q'), tr('forget_body'))) await mgr.forget(s.device.id); }, icon: const Icon(Icons.delete_forever), label: Text(tr('forget')))),
      ]),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: () { final p = Log.path; if (p != null) Share.shareXFiles([XFile(p)]); }, icon: const Icon(Icons.bug_report), label: Text(tr('export_log'))),
      const SizedBox(height: 12),
      Text(tr('disclaimer'), style: const TextStyle(fontSize: 12)),
    ]));
  }
}

class AddDeviceScreen extends StatefulWidget {
  const AddDeviceScreen({super.key});
  @override
  State<AddDeviceScreen> createState() => _AddDeviceScreenState();
}

class _AddDeviceScreenState extends State<AddDeviceScreen> {
  final _name = TextEditingController();
  final _ip = TextEditingController();
  Future<List<Discovered>>? _scan;
  @override
  void dispose() { _name.dispose(); _ip.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final mgr = context.read<SessionManager>();
    return Scaffold(
      appBar: AppBar(title: Text(tr('add_tv_title'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        TextField(controller: _name, decoration: InputDecoration(labelText: tr('name_hint'))),
        TextField(controller: _ip, decoration: InputDecoration(labelText: tr('ip_hint'))),
        const SizedBox(height: 8),
        Row(children: [
          FilledButton(onPressed: () async {
            if (_ip.text.trim().isEmpty) { snack(context, tr('enter_ip')); return; }
            final d = TvDevice(id: DateTime.now().millisecondsSinceEpoch.toString(), name: _name.text.trim().isEmpty ? _ip.text.trim() : _name.text.trim(), ip: _ip.text.trim());
            await mgr.addDevice(d); if (mounted) Navigator.pop(context);
          }, child: Text(tr('add'))),
          const SizedBox(width: 8),
          OutlinedButton.icon(onPressed: () => setState(() => _scan = ssdpDiscover()), icon: const Icon(Icons.search), label: Text(tr('scan_ssdp'))),
        ]),
        if (_scan != null) FutureBuilder<List<Discovered>>(future: _scan, builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
          final list = snap.data ?? [];
          if (list.isEmpty) return Padding(padding: const EdgeInsets.all(16), child: Text(tr('no_tv_found')));
          return Column(children: list.map((d) => ListTile(leading: const Icon(Icons.tv), title: Text(d.name ?? d.ip), subtitle: Text('${d.ip} ${d.model ?? ""}'), onTap: () { setState(() { _ip.text = d.ip; _name.text = d.name ?? d.ip; }); })).toList());
        }),
      ]),
    );
  }
}
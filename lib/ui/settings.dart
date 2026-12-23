import 'dart:convert';
import 'dart:io';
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
import '../core/updater.dart';
import 'common.dart';
import 'support.dart';
import 'tweaks.dart';
import 'update_dialog.dart';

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
  bool _updateCheckBusy = false;
  late final Future<InstalledAppVersion> _installedVersion =
      UpdateService().getInstalledVersion();

  Future<void> _checkForUpdates() async {
    if (_updateCheckBusy) return;
    setState(() => _updateCheckBusy = true);
    try {
      await checkAndPromptForUpdates(
        context,
        force: true,
        notifyIfUpToDate: true,
      );
    } finally {
      if (mounted) setState(() => _updateCheckBusy = false);
    }
  }

  Future<void> _showAbout() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Weboscope'),
        content: SingleChildScrollView(
          child: SelectableText(tr('about_legalese')),
        ),
        actions: [
          TextButton.icon(
            onPressed: _showLicense,
            icon: const Icon(Icons.description_outlined),
            label: Text(tr('view_license')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr('dismiss')),
          ),
        ],
      ),
    );
  }

  Future<void> _showLicense() async {
    try {
      final licenseText = await rootBundle.loadString('LICENSE');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr('license_title')),
          content: SizedBox(
            width: double.maxFinite,
            height: MediaQuery.of(dialogContext).size.height * 0.65,
            child: SingleChildScrollView(
              child: SelectableText(
                licenseText,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('dismiss')),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) snack(context, tr('license_load_error'));
    }
  }

  Future<String?> _askKeyPassphrase() async {
    final controller = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr('key_passphrase')),
          content: TextField(
            controller: controller,
            autofocus: true,
            obscureText: true,
            decoration: InputDecoration(labelText: tr('key_passphrase')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: Text(tr('confirm')),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _generateSshKey() async {
    setState(() => _keyBusy = true);
    try {
      await widget.s.installSshKey();
      if (mounted) snack(context, tr('key_done'));
    } catch (e) {
      if (mounted) snack(context, e.toString());
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  Future<void> _importSshKey() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.single;
      if (picked.size <= 0 || picked.size > 1024 * 1024) {
        if (mounted) snack(context, tr('key_file_too_large'));
        return;
      }
      final bytes = picked.bytes ??
          (picked.path == null ? null : await File(picked.path!).readAsBytes());
      if (bytes == null || bytes.isEmpty || bytes.length > 1024 * 1024) {
        if (mounted) snack(context, tr('key_file_unreadable'));
        return;
      }
      final pem = utf8.decode(bytes, allowMalformed: false);
      if (!pem.contains('PRIVATE KEY')) {
        if (mounted) snack(context, tr('key_private_file_required'));
        return;
      }

      final encrypted = SSHKeyPair.isEncryptedPem(pem);
      final passphrase = encrypted ? await _askKeyPassphrase() : null;
      if (encrypted && passphrase == null) return;

      if (mounted) setState(() => _keyBusy = true);
      await widget.s.importSshKey(pem, passphrase: passphrase);
      if (mounted) snack(context, tr('key_done'));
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
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('appearance'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(tr('theme_mode')),
              DropdownButton<String>(
                isExpanded: true,
                value: reg.themeModePreference,
                items: [
                  DropdownMenuItem(value: 'system', child: Text(tr('theme_system'))),
                  DropdownMenuItem(value: 'light', child: Text(tr('theme_light'))),
                  DropdownMenuItem(value: 'dark', child: Text(tr('theme_dark'))),
                ],
                onChanged: (value) {
                  if (value != null) reg.setThemeModePreference(value);
                },
              ),
              const SizedBox(height: 4),
              Text(tr('theme_color')),
              DropdownButton<String>(
                isExpanded: true,
                value: reg.themeColorPreference,
                items: [
                  DropdownMenuItem(value: 'dynamic', child: Text(tr('theme_dynamic'))),
                  DropdownMenuItem(value: 'teal', child: Text(tr('theme_teal'))),
                  DropdownMenuItem(value: 'blue', child: Text(tr('theme_blue'))),
                  DropdownMenuItem(value: 'indigo', child: Text(tr('theme_indigo'))),
                  DropdownMenuItem(value: 'green', child: Text(tr('theme_green'))),
                  DropdownMenuItem(value: 'orange', child: Text(tr('theme_orange'))),
                  DropdownMenuItem(value: 'rose', child: Text(tr('theme_rose'))),
                ],
                onChanged: (value) {
                  if (value != null) reg.setThemeColorPreference(value);
                },
              ),
              Text(
                tr('theme_dynamic_desc'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      Card(
        child: SwitchListTile(
          title: Text(tr('show_system_apps')),
          subtitle: Text(tr('show_system_apps_desc')),
          value: reg.showSystemApps,
          onChanged: reg.setShowSystemApps,
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.tune),
          title: Text(tr('tweaks')),
          subtitle: Text(tr('tweaks_settings_desc')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TweaksScreen(s)),
          ),
        ),
      ),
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
      Card(
        child: ListTile(
          leading: const Icon(Icons.system_update_alt),
          title: Text(tr('app_updates')),
          subtitle: FutureBuilder<InstalledAppVersion>(
            future: _installedVersion,
            builder: (_, snapshot) {
              if (snapshot.hasData) {
                final version = snapshot.data!;
                return Text(
                  tr('app_current_version') + ': ' +
                      version.versionName + ' (' + tr('build_number') + ' ' +
                      version.versionCode.toString() + ')',
                );
              }
              return Text(
                snapshot.hasError
                    ? tr('update_version_unavailable')
                    : tr('checking_updates'),
              );
            },
          ),
          trailing: _updateCheckBusy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh),
          onTap: _updateCheckBusy ? null : _checkForUpdates,
        ),
      ),
      Card(child: ListTile(
        leading: const Icon(Icons.favorite_outline),
        title: Text(tr('support_project')),
        subtitle: Text(tr('support_open_desc')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportScreen())),
      )),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('ssh_key'), style: const TextStyle(fontWeight: FontWeight.bold)),
        FutureBuilder<String?>(future: s.vault.getSshKey(s.device.id), builder: (_, snap) => Text(snap.data != null ? tr('key_present') : tr('key_absent'))),
        const SizedBox(height: 8),
        Text(tr('key_import_note'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonal(
            onPressed: _keyBusy ? null : _generateSshKey,
            child: Text(_keyBusy ? '...' : tr('gen_key')),
          ),
          OutlinedButton.icon(
            onPressed: _keyBusy ? null : _importSshKey,
            icon: const Icon(Icons.key),
            label: Text(tr('key_import')),
          ),
        ]),
      ]))),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${tr('model')}: ${s.device.model ?? "?"}'),
        Text('${tr('firmware')}: ${s.device.firmware ?? "?"}'),
        Text('${tr('webos_version')}: ${s.device.webOsVersion ?? "?"}'),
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
      OutlinedButton.icon(
        onPressed: () async {
          try {
            await s.refreshDeviceInfo();
            if (context.mounted) snack(context, tr('device_info_refreshed'));
          } catch (error) {
            if (context.mounted) snack(context, error.toString());
          }
        },
        icon: const Icon(Icons.refresh, size: 17),
        label: Text(tr('refresh_device_info')),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: () { final p = Log.path; if (p != null) Share.shareXFiles([XFile(p)]); }, icon: const Icon(Icons.bug_report), label: Text(tr('export_log'))),
      const SizedBox(height: 12),
      Card(
        child: ExpansionTile(
          leading: const Icon(Icons.tune),
          title: Text(tr('advanced_settings')),
          subtitle: Text(reg.allowUnsafeMode ? tr('unsafe_mode_enabled') : tr('safe_mode_active')),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(tr('unsafe_mode_warning'), style: Theme.of(context).textTheme.bodySmall),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('allow_unsafe_tweaks')),
              subtitle: Text(tr('allow_unsafe_tweaks_desc')),
              value: reg.allowPotentiallyUnsafeTweaks,
              onChanged: (value) async {
                if (value && !await confirm(
                  context,
                  tr('unsafe_tweaks_confirm_title'),
                  tr('unsafe_tweaks_confirm_body'),
                )) return;
                await reg.setAllowPotentiallyUnsafeTweaks(value);
              },
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('allow_unsafe_root')),
              subtitle: Text(tr('allow_unsafe_root_desc')),
              value: reg.allowUnsafeMode,
              onChanged: (value) async {
                if (value && !await confirm(context, tr('unsafe_mode_confirm_title'), tr('unsafe_mode_warning'))) return;
                await reg.setAllowUnsafeMode(value);
              },
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('allow_insecure_ws')),
              subtitle: Text(tr('allow_insecure_ws_desc')),
              value: s.device.allowInsecureWs,
              onChanged: (value) async {
                if (value && !await confirm(context, tr('allow_insecure_ws'), tr('allow_insecure_ws_desc'))) return;
                s.device.allowInsecureWs = value;
                await s.registry.save();
                s.ssap.retryNow();
              },
            ),
          ],
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(tr('about')),
          subtitle: const Text('GNU GPL-3.0-only · Copyright (C) 2026 D1spell-tech'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _showAbout,
        ),
      ),
      Text(tr('disclaimer'), style: const TextStyle(fontSize: 12)),
    ]));
  }
}

class AddDeviceScreen extends StatefulWidget {
  const AddDeviceScreen({super.key, this.popOnAdd = true});
  final bool popOnAdd;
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
            await mgr.addDevice(d);
            if (mounted && widget.popOnAdd) Navigator.of(context).pop();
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
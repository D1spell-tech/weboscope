import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/session.dart';
import 'common.dart';
import 'debloat.dart';

class AppsScreen extends StatefulWidget {
  const AppsScreen(this.s, {super.key});
  final DeviceSession s;
  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  String _q = ''; bool _loading = false;
  @override
  void initState() { super.initState(); WidgetsBinding.instance.addPostFrameCallback((_) => _refresh()); }
  Future<void> _refresh() async { setState(() => _loading = true); await guard(context, widget.s.refreshApps); if (mounted) setState(() => _loading = false); }
  bool _installing = false;

  Future<void> _install() async {
    if (_installing) return;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['ipk'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final picked = result.files.single;
    if (picked.size <= 0 || picked.size > 250 * 1024 * 1024) {
      if (mounted) snack(context, tr('ipk_invalid_size'));
      return;
    }

    Uint8List? bytes = picked.bytes;
    try {
      if (bytes == null && picked.path != null) {
        bytes = await File(picked.path!).readAsBytes();
      }
    } catch (error) {
      if (mounted) snack(context, tr('ipk_file_read_error') + ': ' + error.toString());
      return;
    }
    if (bytes == null || bytes.isEmpty) {
      if (mounted) snack(context, tr('ipk_file_unreadable'));
      return;
    }

    final status = ValueNotifier<String>(tr('ipk_reading'));
    setState(() => _installing = true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text(tr('installing')),
        content: ValueListenableBuilder<String>(
          valueListenable: status,
          builder: (_, value, __) => Text(value),
        ),
      ),
    );
    try {
      await widget.s.installIpk(bytes, picked.name, (value) => status.value = value);
      if (mounted) snack(context, tr('installed'));
    } catch (error) {
      if (mounted) snack(context, error.toString());
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      status.dispose();
      if (mounted) setState(() => _installing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return ListenableBuilder(listenable: s, builder: (context, _) {
      final apps = s.apps.where((a) => a.title.toLowerCase().contains(_q.toLowerCase()) || a.id.toLowerCase().contains(_q.toLowerCase())).toList();
      return Column(children: [
        StatusBanner(s),
        Padding(padding: const EdgeInsets.all(8), child: Row(children: [
          Expanded(child: TextField(decoration: InputDecoration(hintText: tr('search_app'), border: const OutlineInputBorder()), onChanged: (v) => setState(() => _q = v))),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
          Tooltip(
            message: tr('install_ipk_desc'),
            child: OutlinedButton.icon(
              onPressed: _installing ? null : _install,
              icon: const Icon(Icons.archive_outlined, size: 18),
              label: Text(_installing ? '…' : 'IPK'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 40),
              ),
            ),
          ),
          IconButton(tooltip: tr('debloat'), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DebloatScreen(s))), icon: const Icon(Icons.cleaning_services)),
        ])),
        if (_loading) const LinearProgressIndicator(),
        Expanded(child: ListView.builder(itemCount: apps.length, itemBuilder: (_, i) {
          final a = apps[i];
          return ListTile(
            leading: CircleAvatar(child: Text(a.title.isNotEmpty ? a.title[0].toUpperCase() : '?')),
            title: Text(a.title), subtitle: Text(a.id),
            onTap: () => guard(context, () => s.launch(a.id)),
            trailing: PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'launch') guard(context, () => s.launch(a.id));
                if (v == 'close') guard(context, () => s.closeApp(a.id));
                if (v == 'uninstall') { if (await confirm(context, tr('uninstall_q'), tr('uninstall_body'))) guard(context, () => s.uninstall(a.id)); }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'launch', child: Text(tr('launch'))),
                PopupMenuItem(value: 'close', child: Text(tr('close'))),
                PopupMenuItem(value: 'uninstall', enabled: a.canUninstall, child: Text(tr('uninstall'))),
              ],
            ),
          );
        })),
      ]);
    });
  }
}
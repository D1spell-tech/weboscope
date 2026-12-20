import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/store.dart';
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void didUpdateWidget(covariant AppsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.s != widget.s) {
      _q = '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refresh();
      });
    }
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _loading = true);
    await guard(context, widget.s.refreshApps);
    if (mounted) setState(() => _loading = false);
  }

  bool _installing = false;

  Future<void> _install() async {
    if (_installing) return;
    setState(() => _installing = true);

    final status = ValueNotifier<String>(tr('ipk_reading'));
    var dialogShown = false;
    var installed = false;
    String? failure;

    try {
      Log.i('ipk', 'Opening Android document picker');
      // FileType.custom may hide .ipk when Android document providers report
      // generic MIME types. Select any document and validate it as an IPK.
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.single;
      Log.i('ipk', 'Selected file: name=${picked.name}, size=${picked.size}, pathAvailable=${picked.path != null}');
      if (picked.size <= 0 || picked.size > 250 * 1024 * 1024) {
        throw TvError(tr('ipk_invalid_size'));
      }

      Uint8List? bytes = picked.bytes;
      if ((bytes == null || bytes.isEmpty) && picked.path != null) {
        bytes = await File(picked.path!).readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        throw TvError(tr('ipk_file_unreadable'));
      }
      if (bytes.length > 250 * 1024 * 1024) {
        throw TvError(tr('ipk_invalid_size'));
      }

      if (!mounted) return;
      unawaited(showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: Text(tr('installing')),
          content: ValueListenableBuilder<String>(
            valueListenable: status,
            builder: (_, value, __) => Text(value),
          ),
        ),
      ));
      dialogShown = true;

      await widget.s.installIpk(
        bytes,
        picked.name,
        (value) => status.value = value,
      );
      installed = true;
    } catch (error, stack) {
      failure = error.toString();
      Log.e('ipk', 'Install flow failed: $failure\n$stack');
    } finally {
      if (dialogShown && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      status.dispose();
      if (mounted) {
        setState(() => _installing = false);
        if (installed) {
          snack(context, tr('installed'));
        } else if (failure != null) {
          snack(context, failure);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final showSystemApps = context.watch<Registry>().showSystemApps;
    return ListenableBuilder(listenable: s, builder: (context, _) {
      final apps = s.apps.where((a) =>
        (showSystemApps || !a.isSystemApp) &&
        (a.title.toLowerCase().contains(_q.toLowerCase()) ||
            a.id.toLowerCase().contains(_q.toLowerCase()))
      ).toList();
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
        Expanded(child: apps.isEmpty
            ? Center(child: Text(tr('no_apps')))
            : ListView.builder(itemCount: apps.length, itemBuilder: (_, i) {
          final a = apps[i];
          return ListTile(
            leading: CircleAvatar(child: Text(a.title.isNotEmpty ? a.title[0].toUpperCase() : '?')),
            title: Text(a.title),
            subtitle: Text(a.isSystemApp ? tr('system_app') + ' · ' + a.id : a.id),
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
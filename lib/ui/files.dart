import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/session.dart';
import 'common.dart';

class FilesScreen extends StatefulWidget {
  const FilesScreen(this.s, {super.key});
  final DeviceSession s;
  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  String _path = '/';
  late Future<List<FsEntry>> _fut;
  @override
  void initState() { super.initState(); _fut = widget.s.listDir(_path); }
  void _go(String p) { setState(() { _path = p; _fut = widget.s.listDir(p); }); }
  Future<void> _upload() async {
    final r = await FilePicker.platform.pickFiles();
    if (r == null || r.files.single.path == null) return;
    await guard(context, () => widget.s.uploadFile(File(r.files.single.path!), _path));
    _go(_path);
  }
  void _fileSheet(FsEntry e) {
    showModalBottomSheet(context: context, builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(leading: const Icon(Icons.download), title: Text(tr('download')), onTap: () async {
        Navigator.pop(context);
        try { final local = await widget.s.downloadFile(e.path, (_) {}); await Share.shareXFiles([XFile(local)], text: e.name); }
        catch (err) { if (mounted) snack(context, err.toString()); }
      }),
      ListTile(leading: const Icon(Icons.play_circle), title: Text(tr('open_on_tv')), onTap: () { Navigator.pop(context); guard(context, () => widget.s.openMedia(e.path)); }),
      ListTile(leading: const Icon(Icons.delete), title: Text(tr('delete')), onTap: () async {
        Navigator.pop(context);
        if (await confirm(context, tr('delete_q'), e.dir ? tr('delete_dir') : '')) { await guard(context, () => widget.s.deleteEntry(e)); _go(_path); }
      }),
    ])));
  }
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return ListenableBuilder(listenable: s, builder: (context, _) => Column(children: [
      StatusBanner(s),
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        IconButton(onPressed: _path == '/' ? null : () { final p = _path.substring(0, _path.lastIndexOf('/')); _go(p.isEmpty ? '/' : p); }, icon: const Icon(Icons.arrow_upward)),
        Expanded(child: Text(_path, overflow: TextOverflow.ellipsis)),
        IconButton(onPressed: _upload, icon: const Icon(Icons.upload_file)),
        IconButton(onPressed: () => _go(_path), icon: const Icon(Icons.refresh)),
      ])),
      if (!s.sshOk) Padding(padding: const EdgeInsets.all(16), child: Text('${tr('ssh_not_connected')}: ${s.sshError ?? tr('check_pass')}')),
      Expanded(child: FutureBuilder<List<FsEntry>>(future: _fut, builder: (_, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text(snap.error.toString()));
        final items = snap.data!;
        return ListView.builder(itemCount: items.length, itemBuilder: (_, i) {
          final e = items[i];
          return ListTile(leading: Icon(e.dir ? Icons.folder : Icons.insert_drive_file), title: Text(e.name), subtitle: e.dir ? null : Text('${e.size} ${tr('bytes')}'), onTap: () => e.dir ? _go(e.path) : _fileSheet(e));
        });
      })),
    ]));
  }
}
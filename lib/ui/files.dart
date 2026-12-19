import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/security.dart';
import '../core/session.dart';
import 'common.dart';

class FilesScreen extends StatefulWidget {
  const FilesScreen(this.s, {super.key});
  final DeviceSession s;
  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  String _path = '/media';
  late Future<List<FsEntry>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.s.listDir(_path);
    widget.s.registry.addListener(_onSecurityChanged);
  }

  @override
  void dispose() {
    widget.s.registry.removeListener(_onSecurityChanged);
    super.dispose();
  }

  void _onSecurityChanged() {
    if (!widget.s.registry.allowUnsafeMode && !SecurityPolicy.isSafeStoragePath(_path)) {
      setState(() {
        _path = '/media';
        _future = widget.s.listDir(_path);
      });
    } else {
      setState(() => _future = widget.s.listDir(_path));
    }
  }

  void _go(String path) {
    try {
      final normalized = SecurityPolicy.validateDevicePath(
        path,
        allowUnsafeMode: widget.s.registry.allowUnsafeMode,
      );
      setState(() {
        _path = normalized;
        _future = widget.s.listDir(normalized);
      });
    } catch (error) {
      snack(context, error.toString());
    }
  }

  void _goParent() {
    if (_path == '/') return;
    final index = _path.lastIndexOf('/');
    _go(index <= 0 ? '/' : _path.substring(0, index));
  }

  Future<void> _upload() async {
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.single.path == null) return;
    await guard(context, () => widget.s.uploadFile(File(result.files.single.path!), _path));
    _go(_path);
  }

  void _fileSheet(FsEntry entry) {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.download),
              title: Text(tr('download')),
              onTap: () async {
                Navigator.pop(sheetContext);
                try {
                  final local = await widget.s.downloadFile(entry.path, (_) {});
                  if (!mounted) return;
                  await Share.shareXFiles([XFile(local)], text: entry.name);
                } catch (error) {
                  if (mounted) snack(context, error.toString());
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.play_circle),
              title: Text(tr('open_on_tv')),
              onTap: () {
                Navigator.pop(sheetContext);
                guard(context, () => widget.s.openMedia(entry.path));
              },
            ),
            if (!entry.dir || widget.s.registry.allowUnsafeMode)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(tr('delete')),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final body = entry.dir ? tr('delete_dir') : tr('delete_q');
                  if (await confirm(context, tr('delete_q'), body)) {
                    await guard(context, () => widget.s.deleteEntry(entry));
                    if (mounted) _go(_path);
                  }
                },
              ),
            if (entry.dir && !widget.s.registry.allowUnsafeMode)
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: Text(tr('directory_delete_disabled')),
                enabled: false,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Column(
        children: [
          StatusBanner(s),
          if (!s.registry.allowUnsafeMode)
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.secondaryContainer.withOpacity(.35),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(tr('files_safe_root_note'), style: Theme.of(context).textTheme.bodySmall),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(
              children: [
                IconButton(
                  tooltip: tr('parent_folder'),
                  onPressed: _path == '/' || (!s.registry.allowUnsafeMode && _path == '/media')
                      ? null
                      : _goParent,
                  icon: const Icon(Icons.arrow_upward),
                ),
                if (s.registry.allowUnsafeMode)
                  IconButton(
                    tooltip: tr('filesystem_root'),
                    onPressed: () => _go('/'),
                    icon: const Icon(Icons.home_work_outlined),
                  ),
                Expanded(child: Text(_path, maxLines: 1, overflow: TextOverflow.ellipsis)),
                IconButton(
                  tooltip: tr('upload'),
                  onPressed: _upload,
                  icon: const Icon(Icons.upload_file),
                ),
                IconButton(
                  tooltip: tr('refresh'),
                  onPressed: () => _go(_path),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          if (!s.sshOk)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(tr('ssh_not_connected') + ': ' + (s.sshError ?? tr('check_pass'))),
            ),
          Expanded(
            child: FutureBuilder<List<FsEntry>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(snapshot.error.toString(), textAlign: TextAlign.center),
                    ),
                  );
                }
                final entries = snapshot.data ?? <FsEntry>[];
                if (entries.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(tr('files_empty'), textAlign: TextAlign.center),
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return ListTile(
                      dense: true,
                      leading: Icon(entry.dir ? Icons.folder_outlined : Icons.insert_drive_file_outlined),
                      title: Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: entry.dir ? null : Text(entry.size.toString() + ' ' + tr('bytes')),
                      onTap: () => entry.dir ? _go(entry.path) : _fileSheet(entry),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

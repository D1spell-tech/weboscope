import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../core/debloat_catalog.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/store.dart';
import 'common.dart';

class DebloatScreen extends StatefulWidget {
  const DebloatScreen(this.s, {super.key});
  final DeviceSession s;
  @override
  State<DebloatScreen> createState() => _DebloatScreenState();
}

class _DebloatScreenState extends State<DebloatScreen> {
  late Future<void> _load;
  final _search = TextEditingController();
  final _selected = <String>{};
  String _query = '';
  String _category = 'all';
  bool _busy = false;
  String? _progress;

  @override
  void initState() {
    super.initState();
    _load = widget.s.refreshApps();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _load = widget.s.refreshApps();
    });
  }

  void _openCustomList() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CustomDebloatListScreen()),
    );
  }

  String _categoryName(DebloatCategory category) {
    return switch (category) {
      DebloatCategory.video => tr('debloat_video'),
      DebloatCategory.music => tr('debloat_music'),
      DebloatCategory.iptv => tr('debloat_iptv'),
      DebloatCategory.tools => tr('debloat_tools'),
    };
  }

  Future<void> _removeSelected(List<AppInfo> visible) async {
    final targets = visible
        .where((app) => _selected.contains(app.id) && app.canUninstall)
        .toList();
    if (targets.isEmpty || _busy) return;

    final names = targets.map((app) => app.title + '  (' + app.id + ')').join('\n');
    if (!await confirm(
      context,
      tr('debloat_remove_title'),
      tr('debloat_remove_warning') + '\n\n' + names,
    )) {
      return;
    }

    setState(() {
      _busy = true;
      _progress = '';
    });
    final removed = <String>[];
    final failed = <String>[];
    try {
      for (var i = 0; i < targets.length; i++) {
        final app = targets[i];
        if (!mounted) return;
        setState(() => _progress =
            tr('debloat_removing') + ' ' + (i + 1).toString() + '/' +
            targets.length.toString() + ': ' + app.title);
        try {
          await widget.s.uninstall(app.id);
          removed.add(app.title);
        } catch (error) {
          failed.add(app.title + ': ' + error.toString());
        }
      }
      await widget.s.refreshApps();
      if (!mounted) return;
      setState(() {
        _selected.clear();
        _progress = null;
      });
      if (failed.isEmpty) {
        snack(context, tr('debloat_removed') + ' ' + removed.length.toString());
      } else {
        snack(context, tr('debloat_remove_failed') + ': ' + failed.join(' • '));
      }
    } finally {
      if (mounted) setState(() {
        _busy = false;
        _progress = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('debloat')),
        actions: [
          IconButton(
            tooltip: tr('manage_custom_list'),
            onPressed: _busy ? null : _openCustomList,
            icon: const Icon(Icons.playlist_add),
          ),
          IconButton(
            tooltip: tr('refresh'),
            onPressed: _busy ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<void>(
        future: _load,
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

          final installed = <String, AppInfo>{
            for (final app in s.apps) app.id: app,
          };
          final customEntries = context.watch<Registry>().customDebloatEntries;
          final allEntries = <DebloatCatalogEntry>[
            ...debloatCatalog,
            ...customEntries,
          ];
          final seenIds = <String>{};
          final catalogEntries = <MapEntry<DebloatCatalogEntry, AppInfo>>[];
          for (final entry in allEntries) {
            if (!seenIds.add(entry.id)) continue;
            final app = installed[entry.id];
            if (app == null) continue;
            if (_category != 'all' && _category != entry.category.name) continue;
            if (!app.title.toLowerCase().contains(_query.toLowerCase()) &&
                !app.id.toLowerCase().contains(_query.toLowerCase())) {
              continue;
            }
            catalogEntries.add(MapEntry(entry, app));
          }

          final visibleApps = catalogEntries.map((entry) => entry.value).toList();
          final removableCount = visibleApps.where((app) => app.canUninstall).length;
          final selectedCount = visibleApps
              .where((app) => app.canUninstall && _selected.contains(app.id))
              .length;
          final lockedCount = visibleApps.where((app) => !app.canUninstall).length;

          return Column(
            children: [
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.secondaryContainer.withOpacity(.55),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Text(
                  tr('debloat_catalog_note') + '\n' +
                      tr('debloat_custom_count') + ': ' +
                      customEntries.length.toString() + '. ' +
                      tr('manage_custom_list_hint'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                child: TextField(
                  controller: _search,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: tr('search_app'),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  children: [
                    ('all', tr('debloat_all')),
                    ('video', tr('debloat_video')),
                    ('music', tr('debloat_music')),
                    ('iptv', tr('debloat_iptv')),
                    ('tools', tr('debloat_tools')),
                  ].map((item) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _category == item.$1,
                      onSelected: _busy ? null : (_) => setState(() {
                        _category = item.$1;
                        _selected.clear();
                      }),
                    ),
                  )).toList(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr('debloat_removable_count') + ': $removableCount',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    if (lockedCount > 0)
                      Text(
                        tr('debloat_locked_count') + ': $lockedCount',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (_progress != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_progress!, style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 4),
                      const LinearProgressIndicator(),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: selectedCount == 0 || _busy
                        ? null
                        : () => _removeSelected(visibleApps),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(tr('debloat_remove_selected') + ' ($selectedCount)'),
                  ),
                ),
              ),
              Expanded(
                child: catalogEntries.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            tr('debloat_no_catalog_apps'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: catalogEntries.length,
                        itemBuilder: (context, index) {
                          final entry = catalogEntries[index];
                          final category = entry.key.category;
                          final app = entry.value;
                          final canRemove = app.canUninstall;
                          return CheckboxListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            value: canRemove && _selected.contains(app.id),
                            onChanged: !canRemove || _busy
                                ? null
                                : (value) => setState(() {
                                      if (value == true) {
                                        _selected.add(app.id);
                                      } else {
                                        _selected.remove(app.id);
                                      }
                                    }),
                            title: Text(
                              app.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              app.id + ' • ' + _categoryName(category) +
                                  (entry.key.custom ? ' • ' + tr('custom_list_entry') : '') +
                                  ' • ' +
                                  (canRemove ? tr('app_removable') : tr('app_not_removable')),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            secondary: Icon(
                              canRemove ? Icons.delete_outline : Icons.lock_outline,
                              color: canRemove ? null : Colors.grey,
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}


class CustomDebloatListScreen extends StatefulWidget {
  const CustomDebloatListScreen({super.key});

  @override
  State<CustomDebloatListScreen> createState() => _CustomDebloatListScreenState();
}

class _CustomDebloatListScreenState extends State<CustomDebloatListScreen> {
  bool _busy = false;

  String _categoryName(DebloatCategory category) => switch (category) {
    DebloatCategory.video => tr('debloat_video'),
    DebloatCategory.music => tr('debloat_music'),
    DebloatCategory.iptv => tr('debloat_iptv'),
    DebloatCategory.tools => tr('debloat_tools'),
  };

  Future<DebloatCatalogEntry?> _entryDialog() async {
    final id = TextEditingController();
    var category = DebloatCategory.video;
    final result = await showDialog<DebloatCatalogEntry>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(tr('add_custom_debloat_entry')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: id,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: tr('package_id'),
                  hintText: 'org.example.app',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButton<DebloatCategory>(
                isExpanded: true,
                value: category,
                items: DebloatCategory.values.map((item) =>
                  DropdownMenuItem(
                    value: item,
                    child: Text(_categoryName(item)),
                  ),
                ).toList(),
                onChanged: (value) {
                  if (value != null) update(() => category = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('cancel')),
            ),
            FilledButton(
              onPressed: () {
                final value = id.text.trim();
                if (value.isEmpty) return;
                Navigator.pop(
                  dialogContext,
                  DebloatCatalogEntry(value, category, custom: true),
                );
              },
              child: Text(tr('add')),
            ),
          ],
        ),
      ),
    );
    id.dispose();
    return result;
  }

  Future<void> _addEntry() async {
    final entry = await _entryDialog();
    if (entry == null || !mounted) return;
    try {
      await context.read<Registry>().addCustomDebloatEntry(entry);
      if (mounted) snack(context, tr('custom_list_saved'));
    } catch (error) {
      if (mounted) snack(context, error.toString());
    }
  }

  Future<void> _importList() async {
    if (_busy) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      if (file.size <= 0 || file.size > 1024 * 1024) {
        throw const FormatException('JSON list must be between 1 byte and 1 MB');
      }
      var bytes = file.bytes;
      if ((bytes == null || bytes.isEmpty) && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        throw const FormatException('Could not read the selected JSON file');
      }
      final entries = parseCustomDebloatList(utf8.decode(bytes));
      final registry = context.read<Registry>();
      if (!mounted) return;
      final replace = await confirm(
        context,
        tr('import_custom_list'),
        tr('import_custom_list_warning') + '\n\n' +
            tr('custom_entries_count') + ': ' + entries.length.toString(),
      );
      if (!replace) return;
      setState(() => _busy = true);
      await registry.setCustomDebloatEntries(entries);
      if (mounted) snack(context, tr('custom_list_imported'));
    } catch (error) {
      if (mounted) snack(context, error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyList() async {
    final entries = context.read<Registry>().customDebloatEntries;
    await Clipboard.setData(
      ClipboardData(text: encodeCustomDebloatList(entries)),
    );
    if (mounted) snack(context, tr('custom_list_copied'));
  }

  @override
  Widget build(BuildContext context) {
    final registry = context.watch<Registry>();
    final entries = registry.customDebloatEntries;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('manage_custom_list')),
        actions: [
          IconButton(
            tooltip: tr('import_custom_list'),
            onPressed: _busy ? null : _importList,
            icon: const Icon(Icons.file_open),
          ),
          IconButton(
            tooltip: tr('copy_custom_list'),
            onPressed: _busy ? null : _copyList,
            icon: const Icon(Icons.copy),
          ),
          IconButton(
            tooltip: tr('add_custom_debloat_entry'),
            onPressed: _busy ? null : _addEntry,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              tr('custom_list_help') + '\n\n' + tr('custom_list_json_format'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? Center(child: Text(tr('custom_list_empty')))
                : ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (_, index) {
                      final entry = entries[index];
                      return ListTile(
                        leading: const Icon(Icons.list_alt),
                        title: Text(entry.id),
                        subtitle: Text(_categoryName(entry.category)),
                        trailing: IconButton(
                          tooltip: tr('delete'),
                          onPressed: _busy
                              ? null
                              : () => registry.removeCustomDebloatEntry(entry.id),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _importList,
                    icon: const Icon(Icons.file_download_outlined),
                    label: Text(tr('import_custom_list')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _addEntry,
                    icon: const Icon(Icons.add),
                    label: Text(tr('add')),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../core/debloat_catalog.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/session.dart';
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
          final catalogEntries = <MapEntry<DebloatCatalogEntry, AppInfo>>[];
          for (final entry in debloatCatalog) {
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
                  tr('debloat_catalog_note'),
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
                              app.id + ' • ' + _categoryName(category) + ' • ' +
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
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () async {
                          try {
                            await s.promosOff();
                            if (context.mounted) snack(context, tr('promo_done'));
                          } catch (error) {
                            if (context.mounted) snack(context, error.toString());
                          }
                        },
                        icon: const Icon(Icons.remove_circle_outline, size: 17),
                        label: Text(tr('promo_off')),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => guard(context, s.promosRestore),
                        icon: const Icon(Icons.undo, size: 17),
                        label: Text(tr('promo_restore')),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

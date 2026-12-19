import 'package:flutter/material.dart';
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
  late Future<List<DebloatApp>> _future;
  final _search = TextEditingController();
  final _selected = <String>{};
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = widget.s.debloatApps();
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
      _future = widget.s.debloatApps();
    });
  }

  Future<void> _hideSelected(List<DebloatApp> apps) async {
    final ids = apps.where((app) =>
      _selected.contains(app.id) && !app.hidden && !app.protected).map((app) => app.id).toList();
    if (ids.isEmpty) return;
    final body = tr('debloat_hide_confirm') + '\n\n' + ids.join('\n');
    if (!await confirm(context, tr('hide_from_launcher'), body)) return;
    await guard(context, () => widget.s.hideApps(ids));
    _reload();
  }

  Future<void> _showSelected(List<DebloatApp> apps) async {
    final ids = apps.where((app) =>
      _selected.contains(app.id) && app.hidden && app.managedByApp && !app.protected)
      .map((app) => app.id).toList();
    if (ids.isEmpty) return;
    final body = tr('debloat_show_confirm') + '\n\n' + ids.join('\n');
    if (!await confirm(context, tr('show_in_launcher'), body)) return;
    await guard(context, () => widget.s.showApps(ids));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('debloat')),
        actions: [
          IconButton(
            tooltip: tr('restore'),
            onPressed: () async {
              if (await confirm(context, tr('restore_q'), tr('restore_body'))) {
                await guard(context, s.restoreAll);
                _reload();
              }
            },
            icon: const Icon(Icons.restore),
          ),
        ],
      ),
      body: FutureBuilder<List<DebloatApp>>(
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
          final all = snapshot.data ?? <DebloatApp>[];
          final apps = all.where((app) =>
            app.title.toLowerCase().contains(_query.toLowerCase()) ||
            app.id.toLowerCase().contains(_query.toLowerCase())).toList();
          final hidden = all.where((app) => app.hidden).length;
          final protected = all.where((app) => app.protected).length;
          final hideCount = apps.where((app) =>
            _selected.contains(app.id) && !app.hidden && !app.protected).length;
          final showCount = apps.where((app) =>
            _selected.contains(app.id) && app.hidden && app.managedByApp && !app.protected).length;

          return Column(
            children: [
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.secondaryContainer.withOpacity(.55),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Text(tr('debloat_explainer'), style: Theme.of(context).textTheme.bodySmall),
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Chip(visualDensity: VisualDensity.compact, label: Text(tr('visible') + ': ' + (all.length - hidden).toString())),
                    Chip(visualDensity: VisualDensity.compact, label: Text(tr('hidden') + ': ' + hidden.toString())),
                    Chip(visualDensity: VisualDensity.compact, label: Text(tr('protected') + ': ' + protected.toString())),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: hideCount == 0 ? null : () => _hideSelected(apps),
                        icon: const Icon(Icons.visibility_off, size: 17),
                        label: Text(tr('hide_selected') + ' ($hideCount)'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: showCount == 0 ? null : () => _showSelected(apps),
                        icon: const Icon(Icons.visibility, size: 17),
                        label: Text(tr('show_selected') + ' ($showCount)'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: apps.isEmpty
                    ? Center(child: Text(tr('no_apps')))
                    : ListView.builder(
                        itemCount: apps.length,
                        itemBuilder: (context, index) {
                          final app = apps[index];
                          final selectable = !app.protected && (!app.hidden || app.managedByApp);
                          final state = app.protected
                              ? tr('protected_app')
                              : app.hidden
                                  ? (app.managedByApp ? tr('hidden_by_weboscope') : tr('hidden_external'))
                                  : tr('visible_app');
                          return CheckboxListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            value: _selected.contains(app.id),
                            onChanged: selectable
                                ? (value) => setState(() {
                                      if (value == true) {
                                        _selected.add(app.id);
                                      } else {
                                        _selected.remove(app.id);
                                      }
                                    })
                                : null,
                            title: Text(app.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              app.id + ' • ' + state,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            secondary: Icon(
                              app.protected
                                  ? Icons.lock_outline
                                  : app.hidden
                                      ? Icons.visibility_off_outlined
                                      : Icons.tv,
                              color: app.protected ? Colors.grey : null,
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
                        onPressed: () async {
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
                        onPressed: () => guard(context, s.promosRestore),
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

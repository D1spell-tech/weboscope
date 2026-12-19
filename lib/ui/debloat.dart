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
  late Future<List<DebloatApp>> _fut;
  final _sel = <String>{};
  @override
  void initState() { super.initState(); _fut = widget.s.debloatApps(); }
  void _reload() => setState(() { _sel.clear(); _fut = widget.s.debloatApps(); });
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      appBar: AppBar(title: Text(tr('debloat')), actions: [
        TextButton(onPressed: () async { if (await confirm(context, tr('restore_q'), tr('restore_body'))) { await guard(context, s.restoreAll); _reload(); } }, child: Text(tr('restore'))),
      ]),
      body: FutureBuilder<List<DebloatApp>>(future: _fut, builder: (_, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text(snap.error.toString()));
        final apps = snap.data!;
        return Column(children: [
          Container(color: Colors.orange.withOpacity(.15), padding: const EdgeInsets.all(12), child: Text(tr('debloat_warning'))),
          Padding(padding: const EdgeInsets.all(8), child: Wrap(spacing: 8, children: [
            FilledButton(onPressed: _sel.isEmpty ? null : () async { if (await confirm(context, tr('hide_q'), _sel.join('\n'))) { await guard(context, () => s.hideApps(_sel.toList())); _reload(); } }, child: Text('${tr('hide_selected')} (${_sel.length})')),
            OutlinedButton(onPressed: () => guard(context, () async { await s.promosOff(); snack(context, tr('promo_done')); }), child: Text(tr('promo_off'))),
            OutlinedButton(onPressed: () => guard(context, s.promosRestore), child: Text(tr('promo_restore'))),
          ])),
          Expanded(child: ListView.builder(itemCount: apps.length, itemBuilder: (_, i) {
            final a = apps[i];
            return CheckboxListTile(
              value: a.hidden || _sel.contains(a.id),
              onChanged: a.protected || a.hidden ? null : (v) => setState(() => v == true ? _sel.add(a.id) : _sel.remove(a.id)),
              title: Text(a.id),
              subtitle: Text(a.title == a.id ? (a.hidden ? tr('hidden') : tr('visible')) : a.title),
              secondary: a.protected ? const Icon(Icons.lock) : null,
            );
          })),
        ]);
      }),
    );
  }
}
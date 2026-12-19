import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/session.dart';

Future<bool> confirm(BuildContext ctx, String title, String body) async {
  final r = await showDialog<bool>(
    context: ctx,
    builder: (_) => AlertDialog(
      title: Text(title), content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('confirm'))),
      ],
    ),
  );
  return r == true;
}
void snack(BuildContext ctx, String msg) => ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(msg)));
Future<void> guard(BuildContext ctx, Future<void> Function() f) async {
  try { await f(); } catch (e) { if (ctx.mounted) snack(ctx, e.toString()); }
}

class StatusBanner extends StatelessWidget {
  const StatusBanner(this.s, {super.key});
  final DeviceSession s;
  @override
  Widget build(BuildContext context) {
    final st = s.ssap.state;
    if (st == LinkState.ready) return const SizedBox.shrink();
    String txt = ''; Color color = Colors.grey; Widget? action;
    switch (st) {
      case LinkState.connecting:
        txt = tr('connecting'); color = Colors.blueGrey;
        action = const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)); break;
      case LinkState.pairing:
        txt = tr('pairing_hint'); color = Colors.orange; break;
      case LinkState.standby:
        txt = tr('standby'); color = Colors.indigo;
        action = FilledButton.tonal(onPressed: () => guard(context, s.wake), child: Text(tr('wake'))); break;
      case LinkState.offline:
        txt = s.ssap.status ?? tr('no_conn'); color = Colors.redAccent;
        action = TextButton(onPressed: s.ssap.retryNow, child: Text(tr('retry'))); break;
      case LinkState.ready: break;
    }
    return Container(
      width: double.infinity, color: color.withOpacity(.15),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [Expanded(child: Text(txt, style: TextStyle(color: color))), if (action != null) action]),
    );
  }
}

class DpadBtn extends StatelessWidget {
  const DpadBtn(this.icon, this.onTap, {super.key, this.label});
  final IconData icon; final VoidCallback onTap; final String? label;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12), onTap: onTap,
    child: Container(
      width: 56, height: 56,
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
      child: label != null ? Center(child: Text(label!, style: const TextStyle(fontWeight: FontWeight.bold))) : Icon(icon),
    ),
  );
}
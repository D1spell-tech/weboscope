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

class CollapsibleNotice extends StatefulWidget {
  const CollapsibleNotice({
    required this.title,
    required this.message,
    this.initiallyExpanded = false,
    super.key,
  });

  final String title;
  final String message;
  final bool initiallyExpanded;

  @override
  State<CollapsibleNotice> createState() => _CollapsibleNoticeState();
}

class _CollapsibleNoticeState extends State<CollapsibleNotice> {
  late bool _expanded;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  void _toggleExpanded() => setState(() => _expanded = !_expanded);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_hidden) {
      return Align(
        alignment: Alignment.centerRight,
        child: IconButton(
          tooltip: tr('notice_show'),
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.info_outline, size: 19),
          onPressed: () => setState(() => _hidden = false),
        ),
      );
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      color: scheme.secondaryContainer.withOpacity(.42),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _toggleExpanded,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 19, color: scheme.onSecondaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: scheme.onSecondaryContainer,
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr(_expanded ? 'notice_collapse' : 'notice_expand'),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
                    onPressed: _toggleExpanded,
                  ),
                  IconButton(
                    tooltip: tr('notice_hide'),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _hidden = true),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(42, 0, 14, 12),
              child: Text(
                widget.message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSecondaryContainer,
                    ),
              ),
            ),
        ],
      ),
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
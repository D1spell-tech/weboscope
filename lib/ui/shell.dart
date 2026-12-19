import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../core/session.dart';
import 'common.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen(this.s, {super.key});
  final DeviceSession s;
  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  final _cmd = TextEditingController();
  final _out = <String>[];
  bool _busy = false;
  static final _danger = RegExp(r'\b(rm|dd|mkfs|mount|passwd|reboot|halt|poweroff|flash|erase)\b');
  Future<void> _run() async {
    final c = _cmd.text.trim();
    if (c.isEmpty || _busy) return;
    if (_danger.hasMatch(c) && !await confirm(context, tr('dangerous'), '«$c» ${tr('dangerous_q')}')) return;
    setState(() { _busy = true; _out.add('# $c'); });
    try { final r = await widget.s.exec(c); setState(() => _out.add(r.isEmpty ? tr('empty') : r)); }
    catch (e) { setState(() => _out.add('${tr('error')}: $e')); }
    _cmd.clear(); setState(() => _busy = false);
  }
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final hist = s.registry.shellHistory(s.device.id);
    return ListenableBuilder(listenable: s, builder: (context, _) => Column(children: [
      StatusBanner(s),
      Expanded(child: ListView(padding: const EdgeInsets.all(8), children: [SelectableText(_out.join('\n'), style: const TextStyle(fontFamily: 'monospace', fontSize: 12))])),
      if (_busy) const LinearProgressIndicator(),
      Padding(padding: const EdgeInsets.all(8), child: Row(children: [
        PopupMenuButton<String>(icon: const Icon(Icons.history), onSelected: (v) => _cmd.text = v, itemBuilder: (_) => hist.map((h) => PopupMenuItem(value: h, child: Text(h))).toList()),
        Expanded(child: TextField(controller: _cmd, decoration: InputDecoration(hintText: tr('cmd_hint'), border: const OutlineInputBorder()), onSubmitted: (_) => _run())),
        IconButton(onPressed: _run, icon: const Icon(Icons.play_arrow)),
        IconButton(onPressed: () { Clipboard.setData(ClipboardData(text: _out.join('\n'))); snack(context, tr('copied')); }, icon: const Icon(Icons.copy)),
      ])),
    ]));
  }
}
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
  static final _danger = RegExp(
    r'\b(rm|rmdir|dd|mkfs\w*|mount|umount|passwd|reboot|halt|poweroff|flash|erase|format|chmod|chown|mv|cp|ln|kill|pkill|killall|busybox|sh|bash|luna-send)\b',
    caseSensitive: false,
  );

  Future<void> _run() async {
    final command = _cmd.text.trim();
    if (command.isEmpty || _busy) return;

    if (widget.s.registry.allowUnsafeMode &&
        _danger.hasMatch(command) &&
        !await confirm(context, tr('dangerous'), '«' + command + '» ' + tr('dangerous_q'))) {
      return;
    }

    setState(() {
      _busy = true;
      _out.add('# ' + command);
    });
    try {
      final result = await widget.s.exec(command);
      if (!mounted) return;
      setState(() => _out.add(result.isEmpty ? tr('empty') : result));
    } catch (error) {
      if (!mounted) return;
      setState(() => _out.add(tr('error') + ': ' + error.toString()));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    _cmd.clear();
  }

  @override
  void dispose() {
    _cmd.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.s;
    final history = session.registry.shellHistory(session.device.id);
    final unsafe = session.registry.allowUnsafeMode;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => Column(
        children: [
          StatusBanner(session),
          Container(
            width: double.infinity,
            color: (unsafe ? Colors.orange : Colors.green).withOpacity(.12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Text(
              unsafe ? tr('shell_unsafe_mode') : tr('shell_safe_mode'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(8),
              children: [
                SelectableText(
                  _out.join('\n'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ],
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.history),
                  onSelected: (value) => _cmd.text = value,
                  itemBuilder: (_) => history.map((entry) =>
                    PopupMenuItem(
                      value: entry,
                      child: Text(entry, maxLines: 1, overflow: TextOverflow.ellipsis),
                    )
                  ).toList(),
                ),
                Expanded(
                  child: TextField(
                    controller: _cmd,
                    decoration: InputDecoration(
                      hintText: unsafe ? tr('cmd_hint_unsafe') : tr('cmd_hint'),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _run(),
                  ),
                ),
                IconButton(onPressed: _busy ? null : _run, icon: const Icon(Icons.play_arrow)),
                IconButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _out.join('\n')));
                    snack(context, tr('copied'));
                  },
                  icon: const Icon(Icons.copy),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/i18n.dart';
import '../core/session.dart';
import 'common.dart';

class RemoteScreen extends StatefulWidget {
  const RemoteScreen(this.s, {super.key});
  final DeviceSession s;
  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  final _text = TextEditingController();
  @override
  void dispose() { _text.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => ListView(padding: const EdgeInsets.all(12), children: [
        StatusBanner(s),
        if (s.pointerError != null)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text('${tr('pointer_err')}: ${s.pointerError}', style: const TextStyle(color: Colors.orange, fontSize: 12))),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: GestureDetector(
            onPanUpdate: (d) => s.move(d.delta.dx * 2, d.delta.dy * 2),
            onTap: () => s.click(),
            child: Container(
              height: 200,
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
              child: Center(child: Text(tr('touchpad'))),
            ),
          )),
          const SizedBox(width: 8),
          GestureDetector(
            onVerticalDragUpdate: (d) => s.scroll(0, -d.delta.dy / 6),
            child: Container(
              width: 44, height: 200,
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
              child: const Center(child: Icon(Icons.unfold_more)),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Center(child: Column(children: [
          DpadBtn(Icons.keyboard_arrow_up, () => s.button('UP')),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            DpadBtn(Icons.keyboard_arrow_left, () => s.button('LEFT')),
            const SizedBox(width: 8),
            DpadBtn(Icons.circle, () => s.button('ENTER'), label: tr('ok')),
            const SizedBox(width: 8),
            DpadBtn(Icons.keyboard_arrow_right, () => s.button('RIGHT')),
          ]),
          DpadBtn(Icons.keyboard_arrow_down, () => s.button('DOWN')),
        ])),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          _btn(tr('back'), () => s.button('BACK')), _btn(tr('home'), () => s.button('HOME')),
          _btn(tr('menu'), () => s.button('MENU')), _btn(tr('exit'), () => s.button('EXIT')),
        ]),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton.filledTonal(onPressed: () => guard(context, s.volumeDown), icon: const Icon(Icons.volume_down)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('${tr('volume')} ${s.volume ?? "—"}${s.muted == true ? " (${tr('mute')})" : ""}')),
          IconButton.filledTonal(onPressed: () => guard(context, s.volumeUp), icon: const Icon(Icons.volume_up)),
          IconButton.filledTonal(onPressed: () => guard(context, () => s.setMute(!(s.muted ?? false))), icon: Icon(s.muted == true ? Icons.volume_off : Icons.volume_mute)),
        ]),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [_btn('CH -', s.channelDown), const SizedBox(width: 12), _btn('CH +', s.channelUp)]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, alignment: WrapAlignment.center, children: [_color('RED', Colors.red), _color('GREEN', Colors.green), _color('BLUE', Colors.blue)]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: _text, decoration: InputDecoration(hintText: tr('text_hint'), border: const OutlineInputBorder()), onSubmitted: (t) => guard(context, () => s.insertText(t)))),
          IconButton(onPressed: () => guard(context, () => s.insertText(_text.text)), icon: const Icon(Icons.send)),
          IconButton(onPressed: () => guard(context, s.enter), icon: const Icon(Icons.keyboard_return)),
        ]),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          TextButton.icon(
            onPressed: () => guard(context, () async {
              final bytes = await s.screenshot();
              final directory = await getApplicationDocumentsDirectory();
              final file = File('${directory.path}/weboscope_${DateTime.now().microsecondsSinceEpoch}.png');
              await file.writeAsBytes(bytes, flush: true);
              if (!context.mounted) return;
              await Share.shareXFiles([XFile(file.path)], text: 'Weboscope screenshot');
              if (context.mounted) snack(context, '${tr('shot_done')}: ${file.path}');
            }),
            icon: const Icon(Icons.screenshot),
            label: Text(tr('screenshot')),
          ),
          TextButton.icon(onPressed: () async { if (await confirm(context, tr('power_off_q'), tr('power_off_body'))) guard(context, s.powerOff); }, icon: const Icon(Icons.power_settings_new), label: Text(tr('power_off'))),
        ]),
        if (s.foreground != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${tr('now')}: ${s.foreground}', textAlign: TextAlign.center)),
      ]),
    );
  }
  Widget _btn(String label, Future<void> Function() f) => OutlinedButton(onPressed: () => guard(context, f), child: Text(label));
  Widget _color(String name, Color c) => TextButton(style: TextButton.styleFrom(foregroundColor: c), onPressed: () => widget.s.button(name), child: const Text('●'));
}
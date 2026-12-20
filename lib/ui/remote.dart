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
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _sendText() async {
    if (_text.text.isEmpty) return;
    await guard(context, () => widget.s.insertText(_text.text));
  }

  Future<void> _takeScreenshot() async {
    await guard(context, () async {
      final bytes = await widget.s.screenshot();
      final directory = await getApplicationDocumentsDirectory();
      final file = File(directory.path + '/weboscope_' +
          DateTime.now().microsecondsSinceEpoch.toString() + '.png');
      await file.writeAsBytes(bytes, flush: true);
      if (!context.mounted) return;
      await Share.shareXFiles([XFile(file.path)], text: 'Weboscope screenshot');
      if (context.mounted) snack(context, tr('shot_done'));
    });
  }

  Future<void> _powerOff() async {
    if (await confirm(context, tr('power_off_q'), tr('power_off_body'))) {
      await guard(context, widget.s.powerOff);
    }
  }

  Widget _dpad(double size, IconData icon, String command, {String? label}) {
    return SizedBox(
      width: size,
      height: size,
      child: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        iconSize: size * .62,
        style: IconButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: () => widget.s.button(command),
        icon: label == null
            ? Icon(icon)
            : Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    );
  }

  Widget _smallButton(String label, Future<void> Function() action) {
    return OutlinedButton(
      onPressed: () => guard(context, action),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _iconButton(IconData icon, String tip, Future<void> Function() action) {
    return SizedBox(
      width: 34,
      height: 34,
      child: IconButton(
        tooltip: tip,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        iconSize: 19,
        onPressed: () => guard(context, action),
        icon: Icon(icon),
      ),
    );
  }

  Widget _colorButton(String key, Color color) {
    return SizedBox(
      width: 28,
      height: 30,
      child: TextButton(
        onPressed: () => widget.s.button(key),
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          foregroundColor: color,
        ),
        child: const Text('●', style: TextStyle(fontSize: 16)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final keySize = constraints.maxHeight < 570 ? 34.0 : 40.0;
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
            child: Column(
              children: [
                StatusBanner(s),
                if (s.pointerError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      tr('pointer_err') + ': ' + s.pointerError!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.orange, fontSize: 11),
                    ),
                  ),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (details) => s.move(details.delta.dx * 2, details.delta.dy * 2),
                          onTap: s.click,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              tr('touchpad'),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onVerticalDragUpdate: (details) => s.scroll(0, -details.delta.dy / 6),
                        child: Container(
                          width: 26,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Center(child: Icon(Icons.unfold_more, size: 19)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [_dpad(keySize, Icons.keyboard_arrow_up, 'UP')],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _dpad(keySize, Icons.keyboard_arrow_left, 'LEFT'),
                        const SizedBox(width: 4),
                        _dpad(keySize, Icons.circle, 'ENTER', label: tr('ok')),
                        const SizedBox(width: 4),
                        _dpad(keySize, Icons.keyboard_arrow_right, 'RIGHT'),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [_dpad(keySize, Icons.keyboard_arrow_down, 'DOWN')],
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 5,
                  runSpacing: 3,
                  children: [
                    _smallButton(tr('back'), () => s.button('BACK')),
                    _smallButton(tr('home'), () => s.button('HOME')),
                    _smallButton(tr('menu'), () => s.button('MENU')),
                    _smallButton(tr('exit'), () => s.button('EXIT')),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _iconButton(Icons.volume_down, tr('volume_down'), s.volumeDown),
                    Flexible(
                      child: Text(
                        tr('volume') + ' ' + (s.volume?.toString() ?? '—') +
                            (s.muted == true ? ' (' + tr('mute') + ')' : ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    _iconButton(Icons.volume_up, tr('volume_up'), s.volumeUp),
                    _iconButton(
                      s.muted == true ? Icons.volume_off : Icons.volume_mute,
                      tr('mute'),
                      () => s.setMute(!(s.muted ?? false)),
                    ),
                    const SizedBox(width: 5),
                    _smallButton('CH −', s.channelDown),
                    const SizedBox(width: 3),
                    _smallButton('CH +', s.channelUp),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _colorButton('RED', Colors.red),
                    _colorButton('GREEN', Colors.green),
                    _colorButton('BLUE', Colors.blue),
                    const SizedBox(width: 12),
                    _iconButton(Icons.screenshot, tr('screenshot'), _takeScreenshot),
                    _iconButton(Icons.power_settings_new, tr('power_off'), _powerOff),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: TextField(
                          controller: _text,
                          textInputAction: TextInputAction.send,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: tr('text_hint'),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            border: const OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => _sendText(),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        onPressed: _sendText,
                        icon: const Icon(Icons.send, size: 19),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: IconButton(
                        tooltip: tr('enter'),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        onPressed: () => guard(context, s.enter),
                        icon: const Icon(Icons.keyboard_return, size: 19),
                      ),
                    ),
                  ],
                ),
                if (s.foreground != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      tr('now') + ': ' + s.foreground!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}


class RemoteFullscreenScreen extends StatelessWidget {
  const RemoteFullscreenScreen(this.s, {super.key});

  final DeviceSession s;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(child: RemoteScreen(s)),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: _RemoteDismissEdge(
                alignment: Alignment.centerLeft,
              ),
            ),
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: _RemoteDismissEdge(
                alignment: Alignment.centerRight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemoteDismissEdge extends StatefulWidget {
  const _RemoteDismissEdge({required this.alignment});

  final Alignment alignment;

  @override
  State<_RemoteDismissEdge> createState() => _RemoteDismissEdgeState();
}

class _RemoteDismissEdgeState extends State<_RemoteDismissEdge> {
  double _dragDistance = 0;

  void _finishDrag(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dragDistance.abs() >= 64 || velocity.abs() >= 320) {
      Navigator.of(context).maybePop();
    }
    _dragDistance = 0;
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dragDistance = 0,
      onHorizontalDragUpdate: (details) {
        _dragDistance += details.delta.dx;
      },
      onHorizontalDragEnd: _finishDrag,
      child: Tooltip(
        message: tr('remote_swipe_close'),
        child: SizedBox(
          width: 18,
          child: Align(
            alignment: widget.alignment,
            child: Container(
              width: 3,
              height: 52,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: color.withOpacity(.34),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

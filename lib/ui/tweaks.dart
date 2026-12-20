import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/session.dart';
import 'common.dart';

class TweaksScreen extends StatefulWidget {
  const TweaksScreen(this.s, {super.key});

  final DeviceSession s;

  @override
  State<TweaksScreen> createState() => _TweaksScreenState();
}

class _TweaksScreenState extends State<TweaksScreen> {
  bool? _updatesBlocked;
  bool _loading = true;
  bool _busy = false;
  String? _updateError;

  @override
  void initState() {
    super.initState();
    _refreshUpdateStatus();
  }

  Future<void> _refreshUpdateStatus() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _updateError = null;
    });
    try {
      final value = await widget.s.getFirmwareUpdatesBlocked();
      if (!mounted) return;
      setState(() {
        _updatesBlocked = value;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _updatesBlocked = null;
        _updateError = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _setUpdatesBlocked(bool value) async {
    if (_busy) return;
    if (value) {
      final accepted = await confirm(
        context,
        tr('block_updates_title'),
        tr('block_updates_warning'),
      );
      if (!accepted) return;
    }
    setState(() => _busy = true);
    try {
      await widget.s.setFirmwareUpdatesBlocked(value);
      await _refreshUpdateStatus();
      if (mounted) snack(context, tr('tweak_saved_reboot'));
    } catch (error) {
      if (mounted) snack(context, error.toString());
      await _refreshUpdateStatus();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runSettingsTweak(
    Future<void> Function() action,
    String successKey,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) snack(context, tr(successKey));
    } catch (error) {
      if (mounted) snack(context, error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disablePromotions() =>
      _runSettingsTweak(widget.s.promotionsOff, 'promotions_disabled');

  Future<void> _disableAcr() =>
      _runSettingsTweak(widget.s.acrOff, 'acr_disabled');

  Future<void> _restoreAll() async {
    if (_busy) return;
    final accepted = await confirm(
      context,
      tr('restore_tweaks_title'),
      tr('restore_tweaks_warning'),
    );
    if (!accepted) return;
    setState(() => _busy = true);
    try {
      await widget.s.restoreAllTweaks();
      await _refreshUpdateStatus();
      if (mounted) snack(context, tr('tweaks_restored'));
    } catch (error) {
      if (mounted) snack(context, error.toString());
      await _refreshUpdateStatus();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _hasRecordedChanges {
    final journal = widget.s.registry.journal(widget.s.device.id);
    final settings = journal['settings'] as Map?;
    final tweaks = journal['tweaks'] as Map?;
    return (settings?.isNotEmpty ?? false) || (tweaks?.isNotEmpty ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return Scaffold(
      appBar: AppBar(title: Text(tr('tweaks'))),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          StatusBanner(s),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.privacy_tip_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                      tr('privacy_tweak_title'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    tr('privacy_tweak_desc'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: _busy ? null : _disablePromotions,
                      icon: const Icon(Icons.campaign_outlined),
                      label: Text(tr('disable_promotions')),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('acr_tweak_desc'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _disableAcr,
                      icon: const Icon(Icons.visibility_off_outlined),
                      label: Text(tr('disable_acr')),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.system_update_alt),
                  title: Text(tr('block_updates_title')),
                  subtitle: Text(
                    _loading
                        ? tr('checking_updates')
                        : _updatesBlocked == null
                            ? tr('hbc_not_available')
                            : _updatesBlocked!
                                ? tr('updates_blocked_reboot_note')
                                : tr('updates_allowed'),
                  ),
                  value: _updatesBlocked ?? false,
                  onChanged: _loading || _busy || _updatesBlocked == null
                      ? null
                      : _setUpdatesBlocked,
                ),
                if (_updateError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(
                      _updateError!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                if (_updatesBlocked == null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _loading ? null : _refreshUpdateStatus,
                      icon: const Icon(Icons.refresh),
                      label: Text(tr('retry')),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
            child: Text(
              tr('tweaks_rollback_explainer'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          FilledButton.icon(
            onPressed: _busy || !_hasRecordedChanges ? null : _restoreAll,
            icon: const Icon(Icons.undo),
            label: Text(tr('restore_all_tweaks')),
          ),
        ],
      ),
    );
  }
}

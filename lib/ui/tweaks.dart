import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/i18n.dart';
import '../core/launcher_catalog.dart';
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
  String? _operationStatus;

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
    setState(() {
      _busy = true;
      _operationStatus = tr('updates_saving');
    });
    try {
      await widget.s.setFirmwareUpdatesBlocked(value);
      await _refreshUpdateStatus();
      if (mounted) snack(context, tr('tweak_saved_reboot'));
    } catch (error) {
      if (mounted) snack(context, error.toString());
      await _refreshUpdateStatus();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _operationStatus = null;
        });
      }
    }
  }

  Future<void> _runSettingsTweak(
    Future<void> Function() action,
    String successKey,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _operationStatus = tr('tweaks_applying');
    });
    try {
      await action();
      if (mounted) snack(context, tr(successKey));
    } catch (error) {
      if (mounted) snack(context, error.toString());
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _operationStatus = null;
        });
      }
    }
  }

  Future<void> _disablePromotions() =>
      _runSettingsTweak(widget.s.promotionsOff, 'promotions_disabled');

  Future<void> _disableAcr() =>
      _runSettingsTweak(widget.s.acrOff, 'acr_disabled');

  Future<void> _installLauncher(WebOsLauncherDefinition launcher) async {
    if (_busy || !widget.s.registry.allowPotentiallyUnsafeTweaks) return;
    final accepted = await confirm(
      context,
      tr('launcher_install_confirm_title'),
      tr('launcher_install_confirm_body'),
    );
    if (!accepted || !mounted) return;

    setState(() {
      _busy = true;
      _operationStatus = tr('launcher_status_lookup');
    });
    try {
      await installLatestWebOsLauncher(
        widget.s,
        launcher,
        (key) => tr(key),
        (value) {
          if (mounted) setState(() => _operationStatus = value);
        },
      );
      if (!mounted) return;
      snack(context, tr('launcher_install_success'));
      try {
        await widget.s.launch(launcher.packageId);
      } catch (_) {
        if (mounted) snack(context, tr('launcher_open_failed'));
      }
    } catch (error) {
      if (mounted) snack(context, '${tr('launcher_install_error')}: $error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _operationStatus = null;
        });
      }
    }
  }

  Future<void> _openProject(WebOsLauncherDefinition launcher) async {
    final opened = await launchUrl(
      Uri.parse(launcher.projectUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) snack(context, tr('error'));
  }

  Future<void> _restoreAll() async {
    if (_busy) return;
    final accepted = await confirm(
      context,
      tr('restore_tweaks_title'),
      tr('restore_tweaks_warning'),
    );
    if (!accepted) return;
    setState(() {
      _busy = true;
      _operationStatus = tr('restoring_tweaks');
    });
    try {
      await widget.s.restoreAllTweaks();
      await _refreshUpdateStatus();
      if (mounted) snack(context, tr('tweaks_restored'));
    } catch (error) {
      if (mounted) snack(context, error.toString());
      await _refreshUpdateStatus();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _operationStatus = null;
        });
      }
    }
  }

  bool get _hasRecordedChanges {
    final journal = widget.s.registry.journal(widget.s.device.id);
    final settings = journal['settings'] as Map?;
    final tweaks = journal['tweaks'] as Map?;
    return (settings?.isNotEmpty ?? false) || (tweaks?.isNotEmpty ?? false);
  }

  Widget _sectionHeading(String titleKey, String descriptionKey) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(titleKey),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 3),
          Text(
            tr(descriptionKey),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _launcherCard(WebOsLauncherDefinition launcher) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.dashboard_customize_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    launcher.name,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _openProject(launcher),
                  child: Text(tr('launcher_project')),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              tr(launcher.descriptionKey),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _busy ? null : () => _installLauncher(launcher),
                icon: const Icon(Icons.download),
                label: Text(tr('launcher_install_latest')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final registry = s.registry;
    return Scaffold(
      appBar: AppBar(title: Text(tr('tweaks'))),
      body: ListenableBuilder(
        listenable: registry,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(12),
          children: [
            StatusBanner(s),
            _sectionHeading('tweaks_safe_section', 'tweaks_safe_desc'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.privacy_tip_outlined),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tr('privacy_tweak_title'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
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
            _sectionHeading(
              'tweaks_situational_section',
              'tweaks_situational_desc',
            ),
            Card(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      tr('block_updates_situational_desc'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.update_disabled),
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
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (_updatesBlocked == null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _loading || _busy
                            ? null
                            : _refreshUpdateStatus,
                        icon: const Icon(Icons.refresh),
                        label: Text(tr('retry')),
                      ),
                    ),
                ],
              ),
            ),
            _sectionHeading(
              'tweaks_unsafe_section',
              'tweaks_unsafe_desc',
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: registry.allowPotentiallyUnsafeTweaks
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  tr('tweaks_unsafe_section'),
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            tr('tweaks_unsafe_enabled_warning'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          ...webOsLaunchers.map(_launcherCard),
                        ],
                      )
                    : ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.lock_outline),
                        title: Text(tr('tweaks_unsafe_locked_title')),
                        subtitle: Text(tr('tweaks_unsafe_locked_desc')),
                      ),
              ),
            ),
            if (_busy && _operationStatus != null) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              Text(
                _operationStatus!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 12),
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
      ),
    );
  }
}

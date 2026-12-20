import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/i18n.dart';
import '../core/updater.dart';

Future<void> checkAndPromptForUpdates(
  BuildContext context, {
  bool force = false,
  bool notifyIfUpToDate = false,
}) async {
  try {
    final service = UpdateService();
    final update = await service.checkForUpdate(force: force);
    if (!context.mounted) return;

    if (update == null) {
      if (notifyIfUpToDate) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('update_up_to_date'))),
        );
      }
      return;
    }

    final installed = await service.getInstalledVersion();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(update: update, installed: installed),
    );
  } catch (error) {
    if (notifyIfUpToDate && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('update_error') + ': ' + error.toString())),
      );
    }
    debugPrint('Weboscope updater: $error');
  }
}

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({
    required this.update,
    required this.installed,
    super.key,
  });

  final AppUpdate update;
  final InstalledAppVersion installed;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  final UpdateService _service = UpdateService();
  File? _downloadedApk;
  bool _busy = false;
  double _progress = 0;
  String? _status;

  String _formatSize(int bytes) {
    if (bytes <= 0) return '';
    final megabytes = bytes / (1024 * 1024);
    return megabytes.toStringAsFixed(1) + ' MB';
  }

  Future<void> _downloadOrInstall() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      _downloadedApk ??= await _service.downloadApk(
        widget.update,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );

      final result = await _service.installApk(_downloadedApk!);
      if (!mounted) return;
      if (result == 'installer_launched') {
        Navigator.of(context).pop();
        return;
      }
      if (result == 'permission_required') {
        setState(() => _status = tr('update_install_permission'));
        return;
      }
      setState(() => _status = tr('update_error') + ': ' + result);
    } catch (error) {
      if (mounted) setState(() => _status = tr('update_error') + ': ' + error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openReleasePage() async {
    final uri = Uri.parse(widget.update.releaseUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    final installed = widget.installed;
    final buttonLabel = _downloadedApk == null
        ? tr('update_download_install')
        : tr('update_install');

    return AlertDialog(
      title: Text(tr('update_available')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('app_current_version') + ': ' +
                  installed.versionName + ' (' + tr('build_number') + ' ' +
                  installed.versionCode.toString() + ')',
            ),
            const SizedBox(height: 8),
            Text(
              tr('update_new_version') + ': ' +
                  update.versionName + ' (' + tr('build_number') + ' ' +
                  update.buildNumber.toString() + ')',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (update.sizeBytes > 0) ...[
              const SizedBox(height: 4),
              Text(tr('update_size') + ': ' + _formatSize(update.sizeBytes)),
            ],
            if (update.notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                update.notes,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: _downloadedApk == null ? _progress : null,
              ),
              const SizedBox(height: 6),
              Text(
                _downloadedApk == null
                    ? tr('update_downloading') + ' ' +
                        (100 * _progress).round().toString() + '%'
                    : tr('update_installing'),
              ),
            ],
            if (_status != null) ...[
              const SizedBox(height: 12),
              Text(_status!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 6),
            TextButton(
              onPressed: _busy ? null : _openReleasePage,
              child: Text(tr('update_release_page')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('later')),
        ),
        FilledButton(
          onPressed: _busy ? null : _downloadOrInstall,
          child: Text(_busy ? tr('working') : buttonLabel),
        ),
      ],
    );
  }
}

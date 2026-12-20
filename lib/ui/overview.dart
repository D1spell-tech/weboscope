import 'dart:async';

import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/session.dart';
import 'common.dart';

class OverviewScreen extends StatefulWidget {
  const OverviewScreen(this.s, {super.key, this.active = true});

  final DeviceSession s;
  final bool active;

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  Timer? _timer;
  bool _sampling = false;

  @override
  void initState() {
    super.initState();
    _updateSampling();
  }

  @override
  void didUpdateWidget(covariant OverviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active || oldWidget.s != widget.s) {
      _updateSampling();
    }
  }

  void _updateSampling() {
    _timer?.cancel();
    _timer = null;
    if (!widget.active) return;
    _sample();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _sample());
  }

  Future<void> _sample() async {
    if (_sampling || !widget.active) return;
    _sampling = true;
    try {
      await widget.s.refreshOverviewMetrics();
    } finally {
      _sampling = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _size(int? kb) {
    if (kb == null || kb < 0) return '—';
    final mb = kb / 1024;
    if (mb >= 1024) return (mb / 1024).toStringAsFixed(2) + ' GB';
    return mb.toStringAsFixed(0) + ' MB';
  }

  String _rate(double? bytesPerSecond) {
    if (bytesPerSecond == null) return '—';
    if (bytesPerSecond >= 1024 * 1024) {
      return (bytesPerSecond / (1024 * 1024)).toStringAsFixed(2) + ' MB/s';
    }
    return (bytesPerSecond / 1024).toStringAsFixed(1) + ' KB/s';
  }

  Widget _metricCard({
    required IconData icon,
    required String title,
    required String value,
    required String detail,
    double? progress,
    Widget? footer,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 26,
                  height: 26,
                  child: Center(
                    child: Icon(
                      icon,
                      size: 21,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 26,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(detail, style: Theme.of(context).textTheme.bodySmall),
            if (progress != null) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(value: progress.clamp(0.0, 1.0).toDouble()),
            ],
            if (footer != null) ...[
              const SizedBox(height: 8),
              footer,
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final metrics = s.overviewMetrics;
        final cpu = metrics?.cpuPercent;
        final ramRatio = metrics?.memoryUsedRatio;
        final storageRatio = metrics?.storageUsedRatio;
        final error = s.overviewMetricsError;

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
          children: [
            StatusBanner(s),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 40,
                      height: 40,
                      child: Center(child: Icon(Icons.tv, size: 32)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.device.name,
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 3),
                          Text(
                            (s.device.model ?? '?') + ' · ' +
                                (s.device.firmware ?? tr('firmware_unknown')),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: Center(
                        child: Icon(
                          Icons.circle,
                          size: 10,
                          color: s.ssap.state == LinkState.ready
                              ? Colors.green
                              : s.ssap.state == LinkState.standby
                                  ? Colors.indigo
                                  : Colors.redAccent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      s.ssap.state == LinkState.ready
                          ? tr('connected')
                          : s.ssap.state == LinkState.standby
                              ? tr('standby')
                              : tr('no_conn'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('system_resources'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: tr('refresh'),
                    onPressed: _sampling ? null : _sample,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final cardWidth = (constraints.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    SizedBox(
                      width: cardWidth,
                      child: _metricCard(
                        icon: Icons.speed,
                        title: tr('cpu'),
                        value: cpu == null ? '—' : '$cpu%',
                        detail: cpu == null
                            ? tr('waiting_for_sample')
                            : tr('cpu_usage'),
                        progress: cpu == null ? null : cpu / 100,
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: _metricCard(
                        icon: Icons.memory,
                        title: tr('ram'),
                        value: metrics == null
                            ? '—'
                            : _size(metrics.memoryUsedKb),
                        detail: metrics == null
                            ? tr('waiting_for_sample')
                            : tr('of') + ' ' + _size(metrics.memoryTotalKb) +
                                ' · ' + tr('free') + ' ' +
                                _size(metrics.memoryAvailableKb),
                        progress: ramRatio,
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: _metricCard(
                        icon: Icons.swap_vert,
                        title: tr('network'),
                        value: metrics == null ? '—' : _rate(metrics.networkRxBytesPerSecond),
                        detail: tr('network_download'),
                        footer: Text(
                          tr('network_upload') + ': ' + _rate(metrics?.networkTxBytesPerSecond),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: _metricCard(
                        icon: Icons.storage,
                        title: tr('storage'),
                        value: _size(metrics?.storageUsedKb),
                        detail: metrics?.storageTotalKb == null
                            ? tr('storage_unavailable')
                            : tr('of') + ' ' + _size(metrics!.storageTotalKb),
                        progress: storageRatio,
                        footer: metrics?.storageAvailableKb == null
                            ? null
                            : Text(
                                tr('free') + ': ' + _size(metrics!.storageAvailableKb),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  tr('metrics_error') + ': ' + error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (metrics == null && error == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tr('metrics_note'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.terminal),
                title: Text(tr('connection_details')),
                subtitle: Text(
                  'SSAP: ' + s.ssap.state.name +
                      ' · SSH: ' + (s.sshOk ? tr('connected') : tr('no_conn')),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

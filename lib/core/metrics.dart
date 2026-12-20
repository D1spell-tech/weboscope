class TvMetricsSample {
  const TvMetricsSample({
    required this.cpuTotalTicks,
    required this.cpuIdleTicks,
    required this.memoryTotalKb,
    required this.memoryAvailableKb,
    required this.networkRxBytes,
    required this.networkTxBytes,
    this.storageTotalKb,
    this.storageUsedKb,
    this.storageAvailableKb,
  });

  final int cpuTotalTicks;
  final int cpuIdleTicks;
  final int memoryTotalKb;
  final int memoryAvailableKb;
  final int networkRxBytes;
  final int networkTxBytes;
  final int? storageTotalKb;
  final int? storageUsedKb;
  final int? storageAvailableKb;

  factory TvMetricsSample.parse(String output) {
    final lines = output.split(RegExp(r'\r?\n'));

    final cpuLine = lines.where((line) => line.startsWith('CPU|')).firstOrNull;
    if (cpuLine == null) {
      throw const FormatException('CPU data is missing from /proc/stat');
    }
    final cpuFields = cpuLine.substring(4).trim().split(RegExp(r'\s+'));
    if (cpuFields.length < 5 || cpuFields.first != 'cpu') {
      throw const FormatException('Invalid aggregate CPU counters');
    }
    final cpuValues = cpuFields.skip(1).map(int.tryParse).toList();
    if (cpuValues.any((value) => value == null)) {
      throw const FormatException('Invalid CPU counters');
    }
    final values = cpuValues.cast<int>();
    // Linux guest/guest_nice are already included in user/nice.
    final accounted = values.take(8).toList();
    final totalTicks = accounted.fold<int>(0, (sum, value) => sum + value);
    final idleTicks = values[3] + (values.length > 4 ? values[4] : 0);

    final memoryLine = lines.where((line) => line.startsWith('MEM|')).firstOrNull;
    if (memoryLine == null) {
      throw const FormatException('Memory data is missing from /proc/meminfo');
    }
    final memory = <String, int>{};
    for (final match in RegExp(
      r'(MemTotal|MemAvailable|MemFree|Buffers|Cached):\s*(\d+)\s*kB',
    ).allMatches(memoryLine.substring(4))) {
      memory[match.group(1)!] = int.parse(match.group(2)!);
    }
    final totalMemory = memory['MemTotal'];
    if (totalMemory == null || totalMemory <= 0) {
      throw const FormatException('Invalid MemTotal value');
    }
    final availableMemory = memory['MemAvailable'] ??
        ((memory['MemFree'] ?? 0) +
            (memory['Buffers'] ?? 0) +
            (memory['Cached'] ?? 0));
    if (availableMemory <= 0) {
      throw const FormatException('Cannot determine available memory');
    }

    var rxBytes = 0;
    var txBytes = 0;
    var foundNetworkInterface = false;
    final networkStart = lines.indexWhere((line) => line.trim() == 'NET|');
    final diskIndex = lines.indexWhere((line) => line.startsWith('DISK|'));
    if (networkStart >= 0) {
      final end = diskIndex >= 0 ? diskIndex : lines.length;
      for (final line in lines.skip(networkStart + 1).take(end - networkStart - 1)) {
        final separator = line.indexOf(':');
        if (separator <= 0) continue;
        final name = line.substring(0, separator).trim();
        if (name.isEmpty || name == 'lo') continue;
        final counters = line
            .substring(separator + 1)
            .trim()
            .split(RegExp(r'\s+'))
            .map(int.tryParse)
            .toList();
        if (counters.length < 9 || counters.take(9).any((value) => value == null)) {
          continue;
        }
        rxBytes += counters[0]!;
        txBytes += counters[8]!;
        foundNetworkInterface = true;
      }
    }
    if (!foundNetworkInterface) {
      throw const FormatException('No network interface counters found in /proc/net/dev');
    }

    int? storageTotal;
    int? storageUsed;
    int? storageAvailable;
    if (diskIndex >= 0) {
      final fields = lines[diskIndex].substring(5).trim().split(RegExp(r'\s+'));
      if (fields.length >= 4) {
        storageTotal = int.tryParse(fields[1]);
        storageUsed = int.tryParse(fields[2]);
        storageAvailable = int.tryParse(fields[3]);
        if (storageTotal == null || storageUsed == null || storageAvailable == null) {
          storageTotal = null;
          storageUsed = null;
          storageAvailable = null;
        }
      }
    }

    return TvMetricsSample(
      cpuTotalTicks: totalTicks,
      cpuIdleTicks: idleTicks,
      memoryTotalKb: totalMemory,
      memoryAvailableKb: availableMemory.clamp(0, totalMemory).toInt(),
      networkRxBytes: rxBytes,
      networkTxBytes: txBytes,
      storageTotalKb: storageTotal,
      storageUsedKb: storageUsed,
      storageAvailableKb: storageAvailable,
    );
  }
}

class TvMetricsSnapshot {
  const TvMetricsSnapshot({
    required this.cpuPercent,
    required this.memoryTotalKb,
    required this.memoryUsedKb,
    required this.memoryAvailableKb,
    required this.networkRxBytesPerSecond,
    required this.networkTxBytesPerSecond,
    required this.networkRxTotalBytes,
    required this.networkTxTotalBytes,
    required this.storageTotalKb,
    required this.storageUsedKb,
    required this.storageAvailableKb,
  });

  final int? cpuPercent;
  final int memoryTotalKb;
  final int memoryUsedKb;
  final int memoryAvailableKb;
  final double? networkRxBytesPerSecond;
  final double? networkTxBytesPerSecond;
  final int networkRxTotalBytes;
  final int networkTxTotalBytes;
  final int? storageTotalKb;
  final int? storageUsedKb;
  final int? storageAvailableKb;

  factory TvMetricsSnapshot.fromSample(
    TvMetricsSample current, {
    TvMetricsSample? previous,
    Duration? elapsed,
  }) {
    int? cpuPercent;
    double? rxRate;
    double? txRate;

    if (previous != null && elapsed != null && elapsed.inMilliseconds > 0) {
      final totalDelta = current.cpuTotalTicks - previous.cpuTotalTicks;
      final idleDelta = current.cpuIdleTicks - previous.cpuIdleTicks;
      if (totalDelta > 0 && idleDelta >= 0) {
        cpuPercent = (((totalDelta - idleDelta) * 100) / totalDelta)
            .round()
            .clamp(0, 100).toInt();
      }

      final seconds = elapsed.inMilliseconds / 1000;
      final rxDelta = current.networkRxBytes - previous.networkRxBytes;
      final txDelta = current.networkTxBytes - previous.networkTxBytes;
      if (rxDelta >= 0) rxRate = rxDelta / seconds;
      if (txDelta >= 0) txRate = txDelta / seconds;
    }

    return TvMetricsSnapshot(
      cpuPercent: cpuPercent,
      memoryTotalKb: current.memoryTotalKb,
      memoryUsedKb: current.memoryTotalKb - current.memoryAvailableKb,
      memoryAvailableKb: current.memoryAvailableKb,
      networkRxBytesPerSecond: rxRate,
      networkTxBytesPerSecond: txRate,
      networkRxTotalBytes: current.networkRxBytes,
      networkTxTotalBytes: current.networkTxBytes,
      storageTotalKb: current.storageTotalKb,
      storageUsedKb: current.storageUsedKb,
      storageAvailableKb: current.storageAvailableKb,
    );
  }

  double? get memoryUsedRatio =>
      memoryTotalKb > 0 ? memoryUsedKb / memoryTotalKb : null;

  double? get storageUsedRatio =>
      storageTotalKb != null && storageTotalKb! > 0 && storageUsedKb != null
          ? storageUsedKb! / storageTotalKb!
          : null;
}

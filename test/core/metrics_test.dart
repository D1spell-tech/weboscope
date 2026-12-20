import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/metrics.dart';

const _sample1 = '''
CPU|cpu  100 2 50 800 10 3 5 0 0 0
MEM|MemTotal: 1024000 kB MemFree: 100000 kB MemAvailable: 400000 kB Buffers: 10000 kB Cached: 200000 kB
NET|
Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
  lo: 10 1 0 0 0 0 0 0 20 1 0 0 0 0 0 0
eth0: 1000 10 0 0 0 0 0 0 2000 20 0 0 0 0 0 0
DISK|/dev/mmcblk0p1 1000000 250000 750000 25% /media/internal
''';

const _sample2 = '''
CPU|cpu  200 4 100 960 10 6 10 0 0 0
MEM|MemTotal: 1024000 kB MemAvailable: 300000 kB
NET|
  lo: 10 1 0 0 0 0 0 0 20 1 0 0 0 0 0 0
eth0: 5000 40 0 0 0 0 0 0 8000 50 0 0 0 0 0 0
DISK|/dev/mmcblk0p1 1000000 300000 700000 30% /media/internal
''';

void main() {
  test('parses CPU, memory, network and storage counters', () {
    final sample = TvMetricsSample.parse(_sample1);
    expect(sample.cpuTotalTicks, 970);
    expect(sample.cpuIdleTicks, 810);
    expect(sample.memoryTotalKb, 1024000);
    expect(sample.memoryAvailableKb, 400000);
    expect(sample.networkRxBytes, 1000);
    expect(sample.networkTxBytes, 2000);
    expect(sample.storageTotalKb, 1000000);
    expect(sample.storageUsedKb, 250000);
    expect(sample.storageAvailableKb, 750000);
  });

  test('calculates CPU and network rates from two samples', () {
    final previous = TvMetricsSample.parse(_sample1);
    final current = TvMetricsSample.parse(_sample2);
    final snapshot = TvMetricsSnapshot.fromSample(
      current,
      previous: previous,
      elapsed: const Duration(seconds: 2),
    );

    expect(snapshot.cpuPercent, 50);
    expect(snapshot.networkRxBytesPerSecond, 2000);
    expect(snapshot.networkTxBytesPerSecond, 3000);
    expect(snapshot.memoryUsedKb, 724000);
    expect(snapshot.memoryUsedRatio, closeTo(0.707, 0.001));
    expect(snapshot.storageUsedRatio, 0.3);
  });

  test('does not invent CPU/network rates for the first sample', () {
    final snapshot = TvMetricsSnapshot.fromSample(
      TvMetricsSample.parse(_sample1),
    );
    expect(snapshot.cpuPercent, isNull);
    expect(snapshot.networkRxBytesPerSecond, isNull);
    expect(snapshot.networkTxBytesPerSecond, isNull);
  });

  test('uses MemFree, Buffers and Cached when MemAvailable is absent', () {
    const output = '''
CPU|cpu 1 0 1 20
MEM|MemTotal: 1000 kB MemFree: 100 kB Buffers: 50 kB Cached: 250 kB
NET|
eth0: 1 0 0 0 0 0 0 0 2 0 0 0 0 0 0 0
''';
    final sample = TvMetricsSample.parse(output);
    expect(sample.memoryAvailableKb, 400);
  });

  test('rejects incomplete or invalid procfs samples', () {
    expect(
      () => TvMetricsSample.parse('MEM|MemTotal: 10 kB'),
      throwsA(isA<FormatException>()),
    );
  });
}

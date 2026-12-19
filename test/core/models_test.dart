import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/models.dart';

void main() {
  group('TvDevice persistence', () {
    test('old saved devices default to encrypted transport only', () {
      final device = TvDevice.fromJson({
        'id': 'tv-1',
        'name': 'Living room',
        'ip': '192.0.2.10',
      });

      expect(device.allowInsecureWs, isFalse);
    });

    test('explicit legacy WS opt-in survives serialization', () {
      final device = TvDevice(
        id: 'tv-2',
        name: 'Legacy TV',
        ip: '192.0.2.11',
        allowInsecureWs: true,
        caps: {'pointer': true},
      );

      final restored = TvDevice.fromJson(device.toJson());

      expect(restored.allowInsecureWs, isTrue);
      expect(restored.caps['pointer'], isTrue);
    });
  });

  group('TvDevice firmware detection', () {
    test('identifies webOS generations below 4 as legacy', () {
      expect(
        TvDevice(id: 'old', name: 'Old TV', ip: '192.0.2.12', firmware: '3.4.2').legacy,
        isTrue,
      );
      expect(
        TvDevice(id: 'new', name: 'New TV', ip: '192.0.2.13', firmware: '4.0.0').legacy,
        isFalse,
      );
      expect(
        TvDevice(id: 'unknown', name: 'Unknown TV', ip: '192.0.2.14').legacy,
        isFalse,
      );
    });
  });
}

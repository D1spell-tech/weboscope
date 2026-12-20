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

    test('webOS SDK version survives serialization and old data defaults to null', () {
      final oldDevice = TvDevice.fromJson({'id': 'old', 'name': 'Old', 'ip': '192.0.2.1'});
      expect(oldDevice.webOsVersion, isNull);

      final device = TvDevice(
        id: 'tv-sdk', name: 'SDK TV', ip: '192.0.2.2', webOsVersion: '1.4.0',
      );
      expect(TvDevice.fromJson(device.toJson()).webOsVersion, '1.4.0');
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

  group('AppInfo removal safety', () {
    test('requires an explicit removable flag from the TV', () {
      expect(
        AppInfo('netflix', 'Netflix', removable: true, systemApp: false).canUninstall,
        isTrue,
      );
      expect(
        AppInfo('unknown', 'Unknown', removable: null, systemApp: false).canUninstall,
        isFalse,
      );
      expect(
        AppInfo(
          'org.example.homebrew',
          'Homebrew app',
          folderPath: '/media/developer/apps/usr/palm/applications/org.example.homebrew',
        ).canUninstall,
        isFalse,
      );
    });

    test('protects system apps even if SAM reports them removable', () {
      for (final id in [
        'com.webos.app.livetv',
        'com.palm.app.settings',
        'com.lge.app.update',
      ]) {
        expect(
          AppInfo(id, id, removable: true, systemApp: false).canUninstall,
          isFalse,
          reason: id,
        );
      }
      expect(
        AppInfo('org.webosbrew.hbchannel', 'Homebrew Channel', removable: true, systemApp: true).canUninstall,
        isFalse,
      );
    });
  });

  group('AppInfo system-app visibility', () {
    test('classifies OS namespaces and explicitly non-removable apps as system', () {
      expect(AppInfo('com.webos.app.home', 'Home').isSystemApp, isTrue);
      expect(AppInfo('com.palm.app.settings', 'Settings').isSystemApp, isTrue);
      expect(AppInfo('com.lge.app.update', 'Update').isSystemApp, isTrue);
      expect(
        AppInfo('netflix', 'Netflix', removable: false, systemApp: false).isSystemApp,
        isTrue,
      );
    });

    test('does not hide confirmed removable user apps from cryptofs', () {
      final app = AppInfo(
        'netflix',
        'Netflix',
        removable: true,
        systemApp: false,
        folderPath: '/media/cryptofs/apps/usr/palm/applications/netflix',
      );
      expect(app.isSystemApp, isFalse);
      expect(app.canUninstall, isTrue);
    });

    test('hides apps stored in firmware-owned application directories', () {
      expect(
        AppInfo(
          'factory.player',
          'Factory Player',
          folderPath: '/mnt/otncabi/usr/palm/applications/factory.player',
        ).isSystemApp,
        isTrue,
      );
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

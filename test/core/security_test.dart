import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/models.dart';
import 'package:weboscope/core/security.dart';

void main() {
  group('safe filesystem paths', () {
    test('allows internal storage and recognized USB mounts', () {
      expect(SecurityPolicy.validateDevicePath('/media/internal/Movies', allowUnsafeMode: false), '/media/internal/Movies');
      expect(SecurityPolicy.validateDevicePath('/media/usb1/film.mkv', allowUnsafeMode: false), '/media/usb1/film.mkv');
      expect(SecurityPolicy.isSafeStoragePath('/media'), isTrue);
      expect(SecurityPolicy.isSafeStoragePath('/media/userdata'), isFalse);
      expect(SecurityPolicy.isSafeStoragePath('/media/cryptofs'), isFalse);
      expect(SecurityPolicy.isSafeStoragePath('/media/external0'), isFalse);
      expect(SecurityPolicy.isSafeStoragePath('/media/sdcard'), isFalse);
    });

    test('blocks system locations and path traversal in safe mode', () {
      expect(() => SecurityPolicy.validateDevicePath('/etc', allowUnsafeMode: false), throwsA(isA<TvError>()));
      expect(() => SecurityPolicy.validateDevicePath('/media/../etc/passwd', allowUnsafeMode: false), throwsA(isA<TvError>()));
      expect(() => SecurityPolicy.validateDevicePath('media/internal', allowUnsafeMode: false), throwsA(isA<TvError>()));
    });

    test('allows broader absolute paths only in explicitly enabled advanced mode', () {
      expect(SecurityPolicy.validateDevicePath('/etc', allowUnsafeMode: true), '/etc');
    });

    test('the /media index exposes only storage roots', () {
      expect(SecurityPolicy.isAllowedStorageEntry('/media', 'internal', isDirectory: true, allowUnsafeMode: false), isTrue);
      expect(SecurityPolicy.isAllowedStorageEntry('/media', 'usb1', isDirectory: true, allowUnsafeMode: false), isTrue);
      expect(SecurityPolicy.isAllowedStorageEntry('/media', 'cryptofs', isDirectory: true, allowUnsafeMode: false), isFalse);
      expect(SecurityPolicy.isAllowedStorageEntry('/media', 'userdata', isDirectory: true, allowUnsafeMode: false), isFalse);
      expect(SecurityPolicy.isAllowedStorageEntry('/media', 'internal', isDirectory: false, allowUnsafeMode: false), isFalse);
    });
  });

  group('safe shell command policy', () {
    test('permits harmless system information and storage inspection', () {
      expect(SecurityPolicy.validateShellCommand('uname -a', allowUnsafeMode: false), 'uname -a');
      expect(SecurityPolicy.validateShellCommand('ls -la /media/internal', allowUnsafeMode: false), 'ls -la /media/internal');
      expect(SecurityPolicy.validateShellCommand('cat "/media/internal/info file.txt"', allowUnsafeMode: false), 'cat "/media/internal/info file.txt"');
    });

    test('blocks destructive commands, alternate shells and system paths', () {
      for (final command in [
        'rm -rf /media/internal',
        'busybox rm -rf /',
        'sh -c "reboot"',
        'ls /etc',
        'ls /media/cryptofs',
        'cat /etc/passwd',
      ]) {
        expect(() => SecurityPolicy.validateShellCommand(command, allowUnsafeMode: false), throwsA(isA<TvError>()), reason: command);
      }
    });

    test('blocks shell chaining, pipes, redirects and substitutions', () {
      for (final command in [
        'ls /media/internal; reboot',
        'cat /media/internal/info.txt | sh',
        'ls /media/internal > /tmp/list.txt',
        'echo `id`',
        'ls \$(whoami)',
      ]) {
        expect(() => SecurityPolicy.validateShellCommand(command, allowUnsafeMode: false), throwsA(isA<TvError>()), reason: command);
      }
    });

    test('only explicit advanced mode bypasses the allowlist', () {
      expect(SecurityPolicy.validateShellCommand('rm -rf /', allowUnsafeMode: true), 'rm -rf /');
    });
  });
}

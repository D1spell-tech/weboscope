import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/ipk.dart';

void _writeField(Uint8List target, int offset, int width, String value) {
  final bytes = ascii.encode(value);
  if (bytes.length > width) throw ArgumentError('Field value exceeds width');
  target.setRange(offset, offset + bytes.length, bytes);
}

Uint8List _controlTar(String control) {
  final content = utf8.encode(control);
  final paddedLength = ((content.length + 511) ~/ 512) * 512;
  final header = Uint8List(512);
  _writeField(header, 0, 100, 'control');
  _writeField(header, 100, 8, '0000644\u0000');
  _writeField(header, 108, 8, '0000000\u0000');
  _writeField(header, 116, 8, '0000000\u0000');
  _writeField(header, 124, 12, content.length.toRadixString(8).padLeft(11, '0') + '\u0000');
  _writeField(header, 136, 12, '00000000000\u0000');
  header[156] = 0x30;
  _writeField(header, 257, 6, 'ustar\u0000');
  _writeField(header, 263, 2, '00');

  final tar = Uint8List(512 + paddedLength + 1024);
  tar.setRange(0, 512, header);
  tar.setRange(512, 512 + content.length, content);
  return tar;
}

Uint8List _ipkWithControl(String control) {
  final compressed = GZipCodec().encode(_controlTar(control));
  final header = Uint8List(60)..fillRange(0, 60, 0x20);
  _writeField(header, 0, 16, 'control.tar.gz/');
  _writeField(header, 16, 12, '0');
  _writeField(header, 28, 6, '0');
  _writeField(header, 34, 6, '0');
  _writeField(header, 40, 8, '100644');
  _writeField(header, 48, 10, compressed.length.toString());
  header[58] = 0x60;
  header[59] = 0x0a;

  final builder = BytesBuilder(copy: false)
    ..add(ascii.encode('!<arch>\n'))
    ..add(header)
    ..add(compressed);
  if (compressed.length.isOdd) builder.addByte(0x0a);
  return builder.takeBytes();
}

void main() {
  test('reads the package ID from control.tar.gz instead of guessing from filename', () {
    final bytes = _ipkWithControl(
      'Package: org.example.video-player\n'
      'Version: 1.2.3\n'
      'Architecture: all\n',
    );

    expect(readIpkPackageId(bytes), 'org.example.video-player');
  });

  test('rejects a file that is not an IPK ar archive', () {
    expect(
      () => readIpkPackageId(ascii.encode('not an ipk')),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects an IPK without a valid Package field', () {
    final bytes = _ipkWithControl('Version: 1.0.0\nArchitecture: all\n');
    expect(() => readIpkPackageId(bytes), throwsA(isA<FormatException>()));
  });
}

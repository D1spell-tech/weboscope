import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Reads the Package field from a standard Debian/webOS IPK (ar archive).
/// Only the small control archive is decompressed; data.tar.* is untouched.
String readIpkPackageId(List<int> bytes) {
  const magic = '!<arch>\n';
  if (bytes.length < 8 || ascii.decode(bytes.take(8).toList(), allowInvalid: true) != magic) {
    throw const FormatException('Файл не является стандартным IPK (ar archive)');
  }

  Uint8List? controlArchive;
  String? controlMember;
  var offset = 8;
  while (offset + 60 <= bytes.length) {
    final header = bytes.sublist(offset, offset + 60);
    if (header[58] != 0x60 || header[59] != 0x0a) {
      throw const FormatException('Повреждён заголовок IPK archive');
    }
    final name = ascii.decode(header.sublist(0, 16), allowInvalid: true)
        .trim()
        .replaceFirst(RegExp(r'/$'), '');
    final sizeText = ascii.decode(header.sublist(48, 58), allowInvalid: true).trim();
    final size = int.tryParse(sizeText);
    if (size == null || size < 0) {
      throw const FormatException('Некорректный размер IPK archive member');
    }
    final dataStart = offset + 60;
    final dataEnd = dataStart + size;
    if (dataEnd > bytes.length) {
      throw const FormatException('Обрезанный IPK archive member');
    }
    if (name == 'control.tar.gz' || name == 'control.tar' ||
        name == 'control.tar.gzip') {
      controlArchive = Uint8List.fromList(bytes.sublist(dataStart, dataEnd));
      controlMember = name;
      break;
    }
    offset = dataEnd + (size.isOdd ? 1 : 0);
  }

  if (controlArchive == null || controlMember == null) {
    throw const FormatException('В IPK отсутствует control.tar.gz/control.tar');
  }

  final tarBytes = controlMember == 'control.tar'
      ? controlArchive
      : Uint8List.fromList(gzip.decode(controlArchive));
  final controlText = _readTarControlFile(tarBytes);
  final match = RegExp(r'^Package:\s*([^\s]+)\s*$', multiLine: true)
      .firstMatch(controlText);
  final packageId = match?.group(1)?.trim();
  if (packageId == null ||
      !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,255}$').hasMatch(packageId)) {
    throw const FormatException('В control-файле IPK отсутствует корректное поле Package');
  }
  return packageId;
}

String _readTarControlFile(List<int> bytes) {
  var offset = 0;
  while (offset + 512 <= bytes.length) {
    final header = bytes.sublist(offset, offset + 512);
    if (header.every((byte) => byte == 0)) break;
    final name = ascii.decode(header.sublist(0, 100), allowInvalid: true)
        .split(String.fromCharCode(0)).first;
    final prefix = ascii.decode(header.sublist(345, 500), allowInvalid: true)
        .split(String.fromCharCode(0)).first;
    final fullName = prefix.isEmpty ? name : '$prefix/$name';
    final sizeText = ascii.decode(header.sublist(124, 136), allowInvalid: true)
        .split(String.fromCharCode(0)).first.trim();
    final size = int.tryParse(sizeText, radix: 8);
    if (size == null || size < 0) {
      throw const FormatException('Некорректный tar header в IPK control archive');
    }
    final dataStart = offset + 512;
    final dataEnd = dataStart + size;
    if (dataEnd > bytes.length) {
      throw const FormatException('Обрезан IPK control archive');
    }
    if ((fullName == 'control' || fullName.endsWith('/control')) &&
        (header[156] == 0 || header[156] == 0x30)) {
      return utf8.decode(bytes.sublist(dataStart, dataEnd), allowMalformed: false);
    }
    offset = dataStart + (((size + 511) ~/ 512) * 512);
  }
  throw const FormatException('Файл control не найден в IPK');
}

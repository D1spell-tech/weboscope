import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/debloat_catalog.dart';

void main() {
  test('catalogue IDs are unique and valid package identifiers', () {
    final ids = debloatCatalog.map((entry) => entry.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final id in ids) {
      expect(id, matches(RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$')), reason: id);
    }
  });

  test('built-in catalogue contains only optional third-party entries', () {
    for (final entry in debloatCatalog) {
      expect(entry.id, isNot(startsWith('com.webos.')), reason: entry.id);
      expect(entry.id, isNot(startsWith('com.palm.')), reason: entry.id);
      expect(entry.id, isNot(startsWith('com.lge.')), reason: entry.id);
    }
  });

  test('entries are grouped into supported catalogue categories', () {
    expect(debloatCatalog, isNotEmpty);
    expect(
      debloatCatalog.map((entry) => entry.category).toSet(),
      containsAll(DebloatCategory.values),
    );
  });

  test('imports a versioned custom list and exports it as portable JSON', () {
    final entries = parseCustomDebloatList('''
{
  "version": 1,
  "apps": [
    {"id": "org.example.player", "category": "video"},
    {"id": "org.example.radio", "category": "music"}
  ]
}
''');
    expect(entries, hasLength(2));
    expect(entries.first.custom, isTrue);
    expect(entries.first.category, DebloatCategory.video);

    final exported = encodeCustomDebloatList(entries);
    final importedAgain = parseCustomDebloatList(exported);
    expect(importedAgain.map((entry) => entry.id),
        entries.map((entry) => entry.id));
  });

  test('rejects system packages in a custom list', () {
    for (final id in [
      'com.webos.app.home',
      'com.palm.app.settings',
      'com.lge.app.update',
      'org.webosbrew.hbchannel',
    ]) {
      expect(
        () => parseCustomDebloatList('''
{"version":1,"apps":[{"id":"$id","category":"tools"}]}
'''),
        throwsFormatException,
        reason: id,
      );
    }
  });

  test('rejects non-string IDs and categories', () {
    expect(
      () => parseCustomDebloatList(
        '{"version":1,"apps":[{"id":123,"category":"video"}]}',
      ),
      throwsFormatException,
    );
    expect(
      () => parseCustomDebloatList(
        '{"version":1,"apps":[{"id":"x","category":4}]}',
      ),
      throwsFormatException,
    );
  });

  test('rejects duplicate IDs, unknown categories and malformed schemas', () {
    expect(
      () => parseCustomDebloatList(
        '{"version":1,"apps":[{"id":"x","category":"video"},{"id":"x","category":"music"}]}',
      ),
      throwsFormatException,
    );
    expect(
      () => parseCustomDebloatList(
        '{"version":1,"apps":[{"id":"x","category":"unknown"}]}',
      ),
      throwsFormatException,
    );
    expect(
      () => parseCustomDebloatList('{"version":2,"apps":[]}'),
      throwsFormatException,
    );
  });
}

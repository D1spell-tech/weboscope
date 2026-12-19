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

  test('catalogue contains only optional third-party entries', () {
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
}

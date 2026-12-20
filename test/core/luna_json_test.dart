import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/luna_json.dart';

void main() {
  test('extracts pretty-printed JSON after luna-send diagnostic text', () {
    const output = '''
luna-send:
{
    "modelName": "43UK6450PLC",
    "firmwareVersion": "05.50.70",
    "returnValue": true,
    "sdkVersion": "4.4.0"
}
''';

    final batch = extractLunaJsonObjects(output);
    expect(batch.messages, hasLength(1));
    expect(batch.messages.single['modelName'], '43UK6450PLC');
    expect(batch.messages.single['firmwareVersion'], '05.50.70');
    expect(batch.messages.single['returnValue'], isTrue);
    expect(batch.remainder, isEmpty);
  });

  test('extracts multiple concatenated subscription responses', () {
    const output = '{"returnValue":true,"statusValue":10}\n'
        '{\n  "returnValue": true,\n  "statusValue": 30\n}';

    final batch = extractLunaJsonObjects(output);
    expect(batch.messages, hasLength(2));
    expect(batch.messages.first['statusValue'], 10);
    expect(batch.messages.last['statusValue'], 30);
  });

  test('keeps an incomplete JSON document for the next stream chunk', () {
    final first = extractLunaJsonObjects('prefix {"returnValue": true, "status');
    expect(first.messages, isEmpty);
    expect(first.remainder, '{"returnValue": true, "status');

    final second = extractLunaJsonObjects(
      first.remainder + 'Value": true}',
    );
    expect(second.messages.single['returnValue'], isTrue);
    expect(second.remainder, isEmpty);
  });

  test('does not count braces or escaped quotes inside JSON strings', () {
    const output =
        r'{"returnValue":true,"statusText":"Installing {package} \"quoted\""}';
    final batch = extractLunaJsonObjects(output);
    expect(batch.messages.single['statusText'], 'Installing {package} "quoted"');
  });
}

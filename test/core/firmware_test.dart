import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/firmware.dart';

void main() {
  group('firmware version extraction', () {
    test('prefers the official firmwareVersion field', () {
      expect(
        firmwareVersionFromSystemInfo({'firmwareVersion': '04.60.91'}),
        '04.60.91',
      );
    });

    test('builds firmware from update-service major_ver and minor_ver', () {
      expect(
        firmwareVersionFromSystemInfo({
          'major_ver': '04',
          'minor_ver': '50.56',
        }),
        '04.50.56',
      );
      expect(
        firmwareVersionFromSystemInfo({
          'major_ver': '4',
          'minor_ver': '10.2',
        }),
        '04.10.2',
      );
    });

    test('does not mistake SDK version or product name for firmware', () {
      expect(
        firmwareVersionFromSystemInfo({
          'sdkVersion': '4.0.0',
          'product_name': 'webOSTV 4.0',
        }),
        isNull,
      );
    });
  });

  test('reads either systemproperty or update-service model field', () {
    expect(modelNameFromSystemInfo({'modelName': '43UK6450PLC'}), '43UK6450PLC');
    expect(modelNameFromSystemInfo({'model_name': 'HE_DTV_W20O_AFABATAA'}), 'HE_DTV_W20O_AFABATAA');
  });
}

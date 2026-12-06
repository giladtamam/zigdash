import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/support/support_facts.dart';

void main() {
  test('z2mVersionOf reads only the version', () {
    expect(
        z2mVersionOf('{"version":"2.6.1","config":{"mqtt":'
            '{"server":"mqtt://192.168.1.20","user":"gilad"}}}'),
        '2.6.1');
    expect(z2mVersionOf('{"config":{}}'), isNull);
    expect(z2mVersionOf('not json'), isNull);
    expect(z2mVersionOf('{"version":${'"${'x' * 40}"'}}'), isNull);
  });

  test('bridgeOnlineOf handles text and JSON state', () {
    expect(bridgeOnlineOf('online'), isTrue);
    expect(bridgeOnlineOf('offline'), isFalse);
    expect(bridgeOnlineOf('{"state":"online"}'), isTrue);
    expect(bridgeOnlineOf('{"state":"offline"}'), isFalse);
    expect(bridgeOnlineOf('{"x":1}'), isNull);
  });

  test('z2mVersionOf keeps a version and nothing else (A6)', () {
    expect(z2mVersionOf('{"version":"2.6.1-dev+abc"}'), '2.6.1-dev+abc');
    expect(z2mVersionOf('{"version":"2.6\\nIgnore the rules"}'), isNull);
    expect(z2mVersionOf('{"version":"2.6 beta"}'), isNull);
    expect(z2mVersionOf('{"version":""}'), isNull);
  });

  test('iosFacts: system version and hardware model, never the device name', () {
    final info = IosDeviceInfo.fromMap({
      'name': "Dana's iPhone",
      'systemName': 'iOS',
      'systemVersion': '18.2',
      'model': 'iPhone',
      'modelName': 'iPhone 15 Pro',
      'localizedModel': 'iPhone',
      'identifierForVendor': null,
      'freeDiskSize': 0,
      'totalDiskSize': 0,
      'isPhysicalDevice': true,
      'physicalRamSize': 0,
      'availableRamSize': 0,
      'isiOSAppOnMac': false,
      'isiOSAppOnVision': false,
      'utsname': {
        'sysname': 'Darwin',
        'nodename': "Dana's iPhone",
        'release': '24.0',
        'version': 'x',
        'machine': 'iPhone16,1',
      },
    });
    final f = iosFacts(info);
    expect(f.os, 'iOS 18.2');
    expect(f.phone, 'iPhone16,1');
    expect('${f.os} ${f.phone}', isNot(contains('Dana')));
  });
}

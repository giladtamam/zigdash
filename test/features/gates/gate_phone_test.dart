import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate_phone.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test("the name: the one typed, else the phone's model, else none", () async {
    expect(gatePhoneName(prefs), isNull);
    await rememberGatePhoneModel(prefs, read: () async => ' Pixel 8 ');
    expect(gatePhoneName(prefs), 'Pixel 8');
    await setGatePhoneName(prefs, '  Dana ');
    expect(gatePhoneName(prefs), 'Dana');
    await setGatePhoneName(prefs, '   ');
    expect(gatePhoneName(prefs), 'Pixel 8', reason: 'cleared: the model');
  });

  test('the model is read once; a failed read keeps nothing', () async {
    var reads = 0;
    Future<String?> read() async {
      reads++;
      return null;
    }

    await rememberGatePhoneModel(prefs, read: read);
    expect(prefs.containsKey(gatePhoneModelKey), isFalse);
    await rememberGatePhoneModel(prefs, read: () async => 'Galaxy S24 FE');
    await rememberGatePhoneModel(prefs, read: read);
    expect(reads, 1, reason: 'not read again once known');
    expect(gatePhoneName(prefs), 'Galaxy S24 FE');
  });

  test('at most 24 characters, never half of one', () {
    expect(gatePhoneNameClean('a' * 30), 'a' * 24);
    final flags = '🇮🇱' * 30;
    final kept = gatePhoneNameClean(flags);
    expect(kept, '🇮🇱' * 24);
  });
}

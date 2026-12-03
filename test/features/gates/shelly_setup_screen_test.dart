import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/features/gates/shelly_link.dart';
import 'package:zigdash/features/gates/shelly_setup_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _gen4 = {
  'id': 'shelly1g4-a0b1c2d3e4f5',
  'model': 'S4SW-001X16EU',
  'gen': 4,
  'ver': '1.4.4',
  'auth_en': false,
};

class _FakeLink implements ShellyLink {
  Object? answer = _gen4;
  String? password;
  num? rssi = -60;
  var wifiReads = 0;

  @override
  Future<Object?> info(String host) async {
    if (host != '192.168.1.40') throw Exception('no answer');
    if (answer is FormatException) throw answer!;
    return answer;
  }

  @override
  Future<Object?> rpc(
    String host,
    String method, {
    String? password,
    String? realm,
  }) async {
    expect(method, 'Wifi.GetStatus');
    expect(realm, 'shelly1g4-a0b1c2d3e4f5');
    if (this.password != null && password != this.password) {
      throw const ShellyUnauthorized();
    }
    wifiReads++;
    return {'status': rssi == null ? 'disconnected' : 'got ip', 'rssi': rssi};
  }
}

Future<List<ShellyGateFound?>> _open(
  WidgetTester tester,
  ShellyLink link,
) async {
  final results = <ShellyGateFound?>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(
            await Navigator.of(context).push<ShellyGateFound>(
              MaterialPageRoute(builder: (_) => ShellySetupScreen(link: link)),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

Future<void> _find(WidgetTester tester, String address) async {
  await tester.enterText(find.byType(TextField), address);
  await tester.pump();
  await tester.tap(find.text('Find'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no password: find, then good Wi-Fi, Next returns it', (
    tester,
  ) async {
    final link = _FakeLink();
    final results = await _open(tester, link);
    expect(find.text('Find the Shelly'), findsOneWidget);
    await _find(tester, 'http://192.168.1.40/');
    expect(find.text('Wi-Fi at the gate'), findsOneWidget);
    expect(find.text('Wi-Fi is good'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(results.single!.host, '192.168.1.40');
    expect(results.single!.info.id, 'shelly1g4-a0b1c2d3e4f5');
    expect(results.single!.password, isNull);
  });

  testWidgets('nothing at the address', (tester) async {
    await _open(tester, _FakeLink());
    await _find(tester, '192.168.1.41');
    expect(find.text('No Shelly at this address'), findsOneWidget);
    expect(find.text('Find the Shelly'), findsOneWidget);
  });

  testWidgets('a web page at the address: no Shelly', (tester) async {
    final link = _FakeLink()..answer = const FormatException('<html>');
    await _open(tester, link);
    await _find(tester, '192.168.1.40');
    expect(find.text('No Shelly at this address'), findsOneWidget);
  });

  testWidgets('Gen1 refused with its reason', (tester) async {
    final link = _FakeLink()
      ..answer = {'type': 'SHSW-1', 'mac': 'A0B1C2D3E4F5', 'auth': false};
    await _open(tester, link);
    await _find(tester, '192.168.1.40');
    expect(find.text('Older Shelly (Gen1): not supported'), findsOneWidget);
  });

  testWidgets('unknown model refused', (tester) async {
    final link = _FakeLink()
      ..answer = {
        'id': 'shellyplus1-a0b1',
        'model': 'SNSW-001X16EU',
        'gen': 2,
        'ver': '1.4.4',
      };
    await _open(tester, link);
    await _find(tester, '192.168.1.40');
    expect(find.text("This Shelly model isn't supported"), findsOneWidget);
  });

  testWidgets('password: wrong, then right; the check reads the Wi-Fi', (
    tester,
  ) async {
    final link = _FakeLink()
      ..answer = {..._gen4, 'auth_en': true}
      ..password = 'gate-pass';
    final results = await _open(tester, link);
    await _find(tester, '192.168.1.40');
    expect(find.text('Shelly password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nope');
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'gate-pass');
    await tester.pump();
    expect(find.text('Wrong password'), findsNothing);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Wi-Fi is good'), findsOneWidget);
    expect(link.wifiReads, 1);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(results.single!.password, 'gate-pass');
  });

  testWidgets('weak Wi-Fi stops: no Next, Check again', (tester) async {
    final link = _FakeLink()..rssi = -75;
    final results = await _open(tester, link);
    await _find(tester, '192.168.1.40');
    expect(find.text('Wi-Fi at the gate is weak'), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    link.rssi = -65;
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();
    expect(find.text('Wi-Fi is good'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('Back goes to Find, then leaves with nothing', (tester) async {
    final results = await _open(tester, _FakeLink());
    await _find(tester, '192.168.1.40');
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Find the Shelly'), findsOneWidget);
    expect(find.text('192.168.1.40'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(results, [null]);
  });

  testWidgets('not on Wi-Fi as a client: stops', (tester) async {
    final link = _FakeLink()..rssi = null;
    await _open(tester, link);
    await _find(tester, '192.168.1.40');
    expect(find.text("The Shelly isn't on Wi-Fi"), findsOneWidget);
    expect(find.text('Next'), findsNothing);
  });

  testWidgets('a password set since Find: Check again asks for it', (
    tester,
  ) async {
    final link = _FakeLink()..rssi = -75;
    final results = await _open(tester, link);
    await _find(tester, '192.168.1.40');
    link.password = 'gate-pass';
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();
    expect(find.text('Shelly password'), findsOneWidget);
    link.rssi = -60;
    await tester.enterText(find.byType(TextField), 'gate-pass');
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(results.single!.password, 'gate-pass');
  });
}

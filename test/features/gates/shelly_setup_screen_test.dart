import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/features/gates/shelly_link.dart';
import 'package:zigdash/features/gates/shelly_setup.dart';
import 'package:zigdash/features/gates/shelly_setup_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import 'fake_shelly_link.dart';

/// The shared fake Shelly, whose `/shelly` answer can be replaced.
class _FakeLink extends FakeShellyLink {
  _FakeLink({super.password});

  Object? answer;

  @override
  Future<Object?> info(String host) async {
    final a = answer;
    if (a == null) return super.info(host);
    if (host != shellyTestHost) throw Exception('no answer');
    if (a is FormatException) throw a;
    return a;
  }
}

Future<List<ShellyGateFound?>> _open(
  WidgetTester tester,
  ShellyLink link, {
  ShellyHome? home,
}) async {
  final h = home ?? FakeShellyHome();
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
              MaterialPageRoute(
                builder: (_) => ShellySetupScreen(
                  link: link,
                  home: h,
                  onlineWait: const Duration(seconds: 2),
                ),
              ),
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

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

/// The Shelly comes online on [home] when it reboots.
FakeShellyHome _onlineAfterReboot(FakeShellyLink link) {
  final home = FakeShellyHome();
  link.onReboot = () => home.say(true);
  return home;
}

Future<void> _find(WidgetTester tester, String address) async {
  await tester.enterText(find.byType(TextField), address);
  await tester.pump();
  await tester.tap(find.text('Find'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no password: find, Wi-Fi, a new password, then the broker', (
    tester,
  ) async {
    final link = _FakeLink();
    final results = await _open(tester, link, home: _onlineAfterReboot(link));
    expect(find.text('Find the Shelly'), findsOneWidget);
    await _find(tester, 'http://192.168.1.40/');
    expect(find.text('Wi-Fi at the gate'), findsOneWidget);
    expect(find.text('Wi-Fi is good'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Set a password for the Shelly'), findsOneWidget);
    await _type(tester, 'new-gate-pass');
    expect(link.password, 'new-gate-pass');
    expect(results.single!.host, '192.168.1.40');
    expect(results.single!.info.id, 'shelly1g4-a0b1c2d3e4f5');
    expect(results.single!.password, 'new-gate-pass');
    expect(link.config['cloud']!['enable'], false);
    expect(link.config['mqtt']!['topic_prefix'], 'zg/shelly1g4-a0b1c2d3e4f5');
  });

  testWidgets('new password: short, then refused for scripts', (tester) async {
    final link = _FakeLink()
      ..scripts = [
        <String, Object?>{'id': 1},
      ];
    final results = await _open(tester, link);
    await _find(tester, '192.168.1.40');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await _type(tester, 'short');
    expect(find.text('At least 8 characters'), findsOneWidget);
    await _type(tester, 'new-gate-pass');
    expect(
      find.text(
        'This Shelly has scripts. Remove them in the Shelly app first.',
      ),
      findsOneWidget,
    );
    expect(link.writes, isEmpty);
    expect(results, isEmpty);
  });

  testWidgets('a write not kept stops setup with its reason; Retry', (
    tester,
  ) async {
    final link = _FakeLink(password: 'gate-pass')
      ..ignore.add('Matter.SetConfig');
    final results = await _open(tester, link, home: _onlineAfterReboot(link));
    await _find(tester, '192.168.1.40');
    await _type(tester, 'gate-pass');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Setting up the Shelly'), findsOneWidget);
    expect(find.text('Matter is still on'), findsOneWidget);
    expect(link.writes, isNot(contains('MQTT.SetConfig')));
    link.ignore.clear();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(results.single!.password, 'gate-pass');
  });

  testWidgets('the broker never hears it: stops', (tester) async {
    final link = _FakeLink(password: 'gate-pass');
    final results = await _open(tester, link);
    await _find(tester, '192.168.1.40');
    await _type(tester, 'gate-pass');
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(
      find.text("The Shelly didn't connect to the broker"),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('Back works while it waits for the broker', (tester) async {
    final link = _FakeLink(password: 'gate-pass');
    final results = await _open(tester, link);
    await _find(tester, '192.168.1.40');
    await _type(tester, 'gate-pass');
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();
    expect(link.calls.last.$1, 'Shelly.Reboot');
    await tester.tap(find.text('Back'));
    await tester.pump();
    expect(find.text('Wi-Fi at the gate'), findsOneWidget);
    // The wait outlives the step without harm.
    await tester.pump(const Duration(seconds: 3));
    expect(results, isEmpty);
  });

  testWidgets('Back, then Next during the wait: one write, one reboot', (
    tester,
  ) async {
    final link = _FakeLink(password: 'gate-pass');
    final home = FakeShellyHome();
    final results = await _open(tester, link, home: home);
    await _find(tester, '192.168.1.40');
    await _type(tester, 'gate-pass');
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();
    home.say(true);
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.$1 == 'Shelly.Reboot'), hasLength(1));
    expect(link.writes.where((m) => m == 'MQTT.SetConfig'), hasLength(1));
    expect(results.single!.password, 'gate-pass');
  });

  testWidgets('a Home the Shelly can\'t use: nothing written to it', (
    tester,
  ) async {
    final link = _FakeLink();
    await _open(tester, link, home: FakeShellyHome(broker: null));
    await _find(tester, '192.168.1.40');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await _type(tester, 'new-gate-pass');
    expect(
      find.text("The Shelly can't use this Home's broker"),
      findsOneWidget,
    );
    expect(link.writes, isEmpty);
    expect(link.password, isNull);
  });

  testWidgets('a Home the Shelly can\'t use: stops', (tester) async {
    final link = _FakeLink(password: 'gate-pass');
    await _open(tester, link, home: FakeShellyHome(broker: null));
    await _find(tester, '192.168.1.40');
    await _type(tester, 'gate-pass');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(
      find.text("The Shelly can't use this Home's broker"),
      findsOneWidget,
    );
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
    final link = _FakeLink(password: 'gate-pass');
    final results = await _open(tester, link, home: _onlineAfterReboot(link));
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
    // It has a password: no new one, straight to the broker.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(link.writes, isNot(contains('Shelly.SetAuth')));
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
    final results = await _open(tester, link, home: _onlineAfterReboot(link));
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

// The first automation, the Automations screen and the rules on a page
// home (docs/design/plus-all-z2m.md §2b), against a fake page that behaves
// like Zigbee2MQTT's frontend.ts. Nothing is kept before the Engine has it:
// install or update, the door open, then the save on the Engine's ok.

import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alerts_service.dart' show alertsConfigProvider;
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/database.dart' show Scene;
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/engine/automation.dart';
import 'package:zigdash/engine/automation_editor_screen.dart';
import 'package:zigdash/engine/automations_repo.dart';
import 'package:zigdash/engine/automations_screen.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_sheet.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show homeBaseTopicProvider;
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/discovery/providers/discovery_provider.dart';
import 'package:zigdash/features/scenes/scenes_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/remote/remote_screen.dart' show RemoteEngineStep, remoteEngineStep;

import '../mqtt/fake_z2m_page.dart';
import 'engine_view_connected_test.dart' show NoHomeRepo;

const _home = 'page-home';
const _rules = 'zigdash/automations/rules/';

class _Sink implements AnalyticsSink {
  final sent = <String>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add('$name $props');
}

List<Z2mDevice> _devices() => parseBridgeDevices(jsonEncode([
      {
        'friendly_name': 'Hallway light',
        'ieee_address': '0xlight',
        'type': 'Router',
        'supported': true,
        'definition': {
          'exposes': [
            {
              'type': 'light',
              'features': [
                {'type': 'binary', 'property': 'state', 'access': 7, 'value_on': 'ON', 'value_off': 'OFF'},
              ],
            },
          ],
        },
      },
    ]));

Automation _rule(String id) => Automation(
      id: id,
      name: 'Heater at 7',
      enabled: true,
      trigger: const TimeTrigger(at: '07:00'),
      action: const AutomationAction(
          kind: ActionKind.device, commands: [EngineCommand(ieee: '0xlight', payload: {'state': 'ON'})], label: 'Hallway light'),
    );

class _Rig {
  _Rig(this.page, this.mgr, this.sink);
  final FakeZ2mPage page;
  final MqttManager mgr;
  final _Sink sink;

  /// The rules on the home's broker.
  List<String> get onBroker => [
        for (final t in page.broker.keys)
          if (t.startsWith(_rules)) t,
      ];
}

Future<_Rig> _pump(
  WidgetTester tester,
  Widget home, {
  void Function(FakeZ2mPage page)? hub,
  String? source,
  Map<String, Object> prefs = const {},
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'analytics_consent': true, ...prefs});
  final p = await SharedPreferences.getInstance();
  final page = FakeZ2mPage();
  hub?.call(page);
  final mgr = page.manager(id: _home);
  final sink = _Sink();
  unawaited(mgr.connect());
  await tester.pump();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(p),
      analyticsAvailableProvider.overrideWithValue(true),
      analyticsSinkProvider.overrideWithValue(sink),
      connectionRepoProvider.overrideWithValue(NoHomeRepo()),
      connectionsStreamProvider.overrideWith((ref) => Stream.value(const [])),
      mqttManagerProvider.overrideWith((ref, _) async => mgr),
      homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
      bridgeDevicesStreamProvider.overrideWith((ref, _) => Stream.value(_devices())),
      scenesForConnectionProvider.overrideWith((ref, _) => Stream.value(<Scene>[])),
      automationsRepoProvider.overrideWith((ref) => AutomationsRepo((_) async => mgr, p, timeZone: () async => 'UTC')),
      engineSourceProvider.overrideWith((ref) async => source ?? doorEngineSource('4.0.0')),
      alertsConfigProvider.overrideWith((ref, _) => Stream.value(null)),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  ));
  await _settle(tester);
  return _Rig(page, mgr, sink);
}

/// The view, the install and the door run partly outside the test's fake
/// clock.
Future<void> _settle(WidgetTester tester, {int rounds = 8}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A "07:00 → Hallway light on" rule in the editor, then Save.
Future<void> _makeAndSave(WidgetTester tester) async {
  await tester.tap(find.text('A time comes'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(const Key('auto-action-device')), 200,
      scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('auto-action-device')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Hallway light').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('auto-save')));
  await _settle(tester);
}

Future<void> _end(WidgetTester tester, _Rig rig) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 4)); // the manager's unsubscribe grace
  rig.mgr.disconnect();
  await tester.pump(const Duration(seconds: 31));
}

const _editor = AutomationEditorScreen(connectionId: _home);
const _screen = AutomationsScreen(connectionId: _home);
const _savedNotRunning = 'Your automation is saved';

void main() {
  group('the first automation on a page home', () {
    testWidgets('lands on the broker after the install, and "Save only" is not offered', (tester) async {
      final rig = await _pump(tester, _editor);
      await _makeAndSave(tester);
      expect(find.byKey(const Key('engine-sheet-install')), findsOneWidget);
      expect(find.byKey(const Key('engine-sheet-save')), findsNothing);
      expect(rig.onBroker, isEmpty, reason: 'nothing saved before the Engine has it');

      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await _settle(tester);
      expect(rig.page.engine, isNotNull);
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(rig.onBroker, hasLength(1));
      expect(jsonDecode(rig.page.broker[rig.onBroker.single]!)['name'], isNotEmpty);
      // Saved after the Engine was there, never before.
      final frames = rig.page.received.map((f) => f.$1).toList();
      expect(frames.indexOf('bridge/request/extension/save'), lessThan(frames.lastIndexOf('zigdash/in')));
      // The sheet and the editor are gone.
      expect(find.byKey(const Key('engine-sheet-install')), findsNothing);
      expect(find.byKey(const Key('auto-save')), findsNothing);
      expect(rig.sink.sent.where((e) => e.startsWith('automation_saved')).single, contains('running: yes'));
      await _end(tester, rig);
    });

    testWidgets('an Engine from before the door: saving updates it, then saves', (tester) async {
      final rig = await _pump(tester, _editor, hub: (p) => p.install(oldEngineSource('3.19.0')));
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await _makeAndSave(tester);
      expect(find.byKey(const Key('engine-sheet-install')), findsOneWidget);
      expect(find.byKey(const Key('engine-sheet-save')), findsNothing);
      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await _settle(tester);
      expect(rig.page.engine!.version, '4.0.0');
      expect(rig.onBroker, hasLength(1));
      expect(find.byKey(const Key('auto-save')), findsNothing);
      await _end(tester, rig);
    });

    testWidgets('"Not now" on consent: nothing saved, no "saved" text, the editor stays open', (tester) async {
      final rig = await _pump(tester, _editor, hub: (p) => p..externalJs = false..refresh());
      await _makeAndSave(tester);
      expect(find.byKey(const Key('engine-sheet-save')), findsNothing);
      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await tester.pumpAndSettle();
      expect(find.text('Zigbee2MQTT needs one setting changed'), findsOneWidget);
      await tester.tap(find.byKey(const Key('engine-sheet-decline')));
      await _settle(tester);
      expect(find.textContaining(_savedNotRunning), findsNothing);
      expect(rig.onBroker, isEmpty);
      expect(find.byKey(const Key('auto-save')), findsOneWidget);
      expect(rig.sink.sent.where((e) => e.startsWith('automation_saved')), isEmpty);
      await _end(tester, rig);
    });

    testWidgets('consent: a restart that closes the socket without "offline", then install, door, save',
        (tester) async {
      final rig = await _pump(tester, _editor,
          hub: (p) => p..externalJs = false..restartTakes = const Duration(seconds: 3)..refresh());
      await _makeAndSave(tester);
      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('engine-sheet-consent')));
      for (var i = 0; i < 12; i++) {
        await _settle(tester, rounds: 3);
        await tester.pump(const Duration(seconds: 1));
      }
      await _settle(tester);
      expect(rig.page.externalJs, isTrue);
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(rig.onBroker, hasLength(1));
      expect(find.byKey(const Key('auto-save')), findsNothing);
      await _end(tester, rig);
    });

    testWidgets('a failed install: one button, Close; the editor stays open with no "saved"', (tester) async {
      final rig = await _pump(tester, _editor, hub: (p) => p.answersSave = false);
      await _makeAndSave(tester);
      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await _settle(tester);
      await tester.pump(const Duration(seconds: 31));
      await _settle(tester);
      expect(find.byKey(const Key('engine-sheet-close')), findsOneWidget);
      expect(find.byKey(const Key('engine-sheet-ok')), findsNothing);
      expect(find.textContaining(_savedNotRunning), findsNothing);
      await tester.tap(find.byKey(const Key('engine-sheet-close')));
      await tester.pumpAndSettle();
      expect(rig.onBroker, isEmpty);
      expect(find.byKey(const Key('auto-save')), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('auto-save'))).onPressed, isNotNull);
      await _end(tester, rig);
    });

    testWidgets('no door after the install: says so, Close, the editor stays open', (tester) async {
      final rig = await _pump(tester, _editor, source: oldEngineSource('3.20.0'));
      await _makeAndSave(tester);
      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await _settle(tester);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(rig.mgr.doorState, PageDoorState.noDoor);
      expect(find.text('Automations need your MQTT broker'), findsOneWidget);
      expect(find.textContaining(_savedNotRunning), findsNothing);
      await tester.tap(find.byKey(const Key('engine-sheet-close')));
      await tester.pumpAndSettle();
      expect(rig.onBroker, isEmpty);
      expect(find.byKey(const Key('auto-save')), findsOneWidget);
      await _end(tester, rig);
    });

    testWidgets('the socket closes after the install, before the door answers: "didn\'t answer", '
        'never "need your MQTT broker"', (tester) async {
      // The new Engine is on the hub and its hello is out when the page's
      // socket drops: that says nothing about the Engine.
      final rig = await _pump(tester, _editor, hub: (p) => p.onEngine = (e) => e.answersHello = false);
      await _makeAndSave(tester);
      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await _settle(tester);
      expect(rig.page.extensions, contains(engineExtensionName));
      expect(rig.mgr.doorState, PageDoorState.waiting);
      expect(find.byKey(const Key('engine-sheet-close')), findsNothing);
      rig.page.dropClients();
      await _settle(tester, rounds: 3);
      expect(find.textContaining("Zigbee2MQTT didn't answer"), findsOneWidget);
      expect(find.text('Automations need your MQTT broker'), findsNothing);
      expect(find.textContaining(_savedNotRunning), findsNothing);
      await tester.tap(find.byKey(const Key('engine-sheet-close')));
      await tester.pumpAndSettle();
      expect(rig.onBroker, isEmpty);
      expect(find.byKey(const Key('auto-save')), findsOneWidget);
      await _end(tester, rig);
    });

    testWidgets('a save that never gets its ok frees the sheet within 5 s', (tester) async {
      final rig = await _pump(tester, _editor, hub: (p) => p.onEngine = (e) => e.answersOk = false);
      await _makeAndSave(tester);
      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await _settle(tester);
      expect(find.byKey(const Key('engine-sheet-close')), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
      expect(find.byKey(const Key('engine-sheet-close')), findsOneWidget);
      expect(find.textContaining(_savedNotRunning), findsNothing);
      await tester.tap(find.byKey(const Key('engine-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('auto-save')), findsOneWidget);
      await _end(tester, rig);
    });

    testWidgets('a save whose socket closes frees the sheet at once', (tester) async {
      final rig = await _pump(tester, _editor, hub: (p) => p.onEngine = (e) => e.answersOk = false);
      await _makeAndSave(tester);
      await tester.tap(find.byKey(const Key('engine-sheet-install')));
      await _settle(tester);
      rig.page.dropClients();
      await _settle(tester, rounds: 3);
      expect(find.byKey(const Key('engine-sheet-close')), findsOneWidget);
      await tester.tap(find.byKey(const Key('engine-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('auto-save')), findsOneWidget);
      await _end(tester, rig);
    });

    testWidgets('Zigbee2MQTT too old: the sheet has one button, Close', (tester) async {
      final rig = await _pump(tester, _editor, hub: (p) => p..version = '2.3.0'..refresh());
      await _makeAndSave(tester);
      expect(find.byKey(const Key('engine-sheet-close')), findsOneWidget);
      expect(find.byKey(const Key('engine-sheet-save')), findsNothing);
      expect(find.byKey(const Key('engine-sheet-install')), findsNothing);
      await tester.tap(find.byKey(const Key('engine-sheet-close')));
      await tester.pumpAndSettle();
      expect(rig.onBroker, isEmpty);
      expect(find.byKey(const Key('auto-save')), findsOneWidget);
      await _end(tester, rig);
    });
  });

  group('the Automations screen on a page home', () {
    testWidgets('no Engine: "New automation" is there', (tester) async {
      final rig = await _pump(tester, _screen);
      expect(find.byKey(const Key('auto-new')), findsOneWidget);
      await _end(tester, rig);
    });

    testWidgets('running: the list and "New automation", no broker screen', (tester) async {
      final rig = await _pump(tester, _screen, hub: (p) {
        p.broker['${_rules}r1'] = _rule('r1').encode();
        p.install(doorEngineSource('4.0.0'));
      });
      expect(find.byKey(const Key('engine-needs-broker')), findsNothing);
      expect(find.text('Heater at 7'), findsOneWidget);
      expect(find.byKey(const Key('auto-new')), findsOneWidget);
      await _end(tester, rig);
    });

    testWidgets('too old: its card and no "New automation"', (tester) async {
      final rig = await _pump(tester, _screen, hub: (p) => p..version = '2.3.0'..refresh());
      expect(find.text('Zigbee2MQTT needs an update'), findsOneWidget);
      expect(find.byKey(const Key('auto-new')), findsNothing);
      await _end(tester, rig);
    });

    testWidgets('consent declined: its card and no "New automation"', (tester) async {
      final rig = await _pump(tester, _screen,
          hub: (p) => p..externalJs = false..refresh(), prefs: {'engine.declined.$_home': true});
      expect(find.byKey(const Key('engine-allow-after-all')), findsOneWidget);
      expect(find.byKey(const Key('auto-new')), findsNothing);
      await _end(tester, rig);
    });

    testWidgets('consent not yet declined: the editor can open', (tester) async {
      final rig = await _pump(tester, _screen, hub: (p) => p..externalJs = false..refresh());
      expect(find.byKey(const Key('engine-consent')), findsOneWidget);
      expect(find.byKey(const Key('auto-new')), findsOneWidget);
      await _end(tester, rig);
    });

    testWidgets('consent: the restart is asked at once, with no 2 s wait for rules that cannot be read here', (tester) async {
      final rig = await _pump(tester, _screen, hub: (p) => p..externalJs = false..refresh());
      List<String> asked() => [for (final (topic, _) in rig.page.received) topic];
      expect(asked(), isNot(contains('bridge/request/options')));
      await tester.ensureVisible(find.byKey(const Key('engine-consent')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('engine-consent')));
      // Well inside the 2 s the rules' switches wait on a broker home.
      await _settle(tester, rounds: 3);
      expect(find.byType(BottomSheet), findsNothing, reason: 'no switches for rules');
      expect(asked(), contains('bridge/request/options'));
      for (var i = 0; i < 12; i++) {
        await _settle(tester, rounds: 3);
        await tester.pump(const Duration(seconds: 1));
      }
      await _settle(tester);
      expect(rig.page.externalJs, isTrue);
      await _end(tester, rig);
    });

    testWidgets('an Engine from before the door: Update, one button; updated, it runs', (tester) async {
      final rig = await _pump(tester, _screen, hub: (p) => p.install(oldEngineSource('3.19.0')));
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(find.byKey(const Key('engine-needs-update')), findsOneWidget);
      expect(find.byKey(const Key('auto-new')), findsNothing);
      expect(find.byKey(const Key('engine-needs-broker')), findsNothing);
      await tester.tap(find.byKey(const Key('engine-update')));
      await _settle(tester);
      expect(rig.page.engine!.version, '4.0.0');
      expect(find.byKey(const Key('engine-needs-update')), findsNothing);
      expect(find.byKey(const Key('auto-new')), findsOneWidget);
      await _end(tester, rig);
    });

    testWidgets('an update that still gives no door: the broker screen, which stays', (tester) async {
      final rig = await _pump(tester, _screen,
          hub: (p) => p.install(oldEngineSource('3.19.0')), source: oldEngineSource('3.20.0'));
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('engine-update')));
      await _settle(tester);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(find.byKey(const Key('engine-needs-broker')), findsOneWidget);
      expect(find.byKey(const Key('auto-new')), findsNothing);
      await _end(tester, rig);
    });
  });

  group('AutomationsRepo on a page home', () {
    void run(String name, void Function(FakeZ2mPage p) hub,
        void Function(FakeAsync a, FakeZ2mPage page, MqttManager mgr, AutomationsRepo repo) body) {
      test(name, () {
        fakeAsync((a) {
          SharedPreferences.setMockInitialValues({});
          late SharedPreferences prefs;
          SharedPreferences.getInstance().then((p) => prefs = p);
          a.flushMicrotasks();
          final page = FakeZ2mPage();
          hub(page);
          final mgr = page.manager(id: _home);
          unawaited(mgr.connect());
          a.flushMicrotasks();
          body(a, page, mgr, AutomationsRepo((_) async => mgr, prefs, timeZone: () async => 'UTC'));
          mgr.dispose();
          a.elapse(const Duration(seconds: 6));
        });
      });
    }

    run('save and delete are true on the ok, and the rule is on the broker',
        (p) => p.install(doorEngineSource('4.0.0')), (a, page, mgr, repo) {
      bool? saved, deleted;
      repo.save(_home, _rule('r1')).then((v) => saved = v);
      a.flushMicrotasks();
      expect(saved, isTrue);
      expect(page.broker['${_rules}r1'], isNotNull);
      expect(page.broker['zigdash/automations/meta'], contains('UTC'));
      repo.delete(_home, 'r1').then((v) => deleted = v);
      a.flushMicrotasks();
      expect(deleted, isTrue);
      expect(page.broker.containsKey('${_rules}r1'), isFalse);
    });

    run('without a door both fail at once, and nothing is sent', (p) => p.install(oldEngineSource('3.19.0')),
        (a, page, mgr, repo) {
      bool? saved, deleted;
      repo.save(_home, _rule('r1')).then((v) => saved = v);
      repo.delete(_home, 'r1').then((v) => deleted = v);
      a.flushMicrotasks();
      expect(saved, isFalse);
      expect(deleted, isFalse);
      a.elapse(const Duration(seconds: 6));
      expect(mgr.doorState, PageDoorState.noDoor);
      repo.delete(_home, 'r1').then((v) => deleted = null);
      expect(page.received.where((f) => f.$2 is Map && (f.$2 as Map)['t'] != null), isEmpty);
    });

    run('a save that never gets its ok, and one whose socket closes, are false within 5 s',
        (p) => p..onEngine = ((e) => e.answersOk = false)..install(doorEngineSource('4.0.0')), (a, page, mgr, repo) {
      bool? saved, deleted;
      repo.save(_home, _rule('r1')).then((v) => saved = v);
      a.elapse(const Duration(milliseconds: 4900));
      expect(saved, isNull);
      a.elapse(const Duration(milliseconds: 200));
      expect(saved, isFalse);
      repo.delete(_home, 'r1').then((v) => deleted = v);
      a.flushMicrotasks();
      page.dropClients();
      a.flushMicrotasks();
      expect(deleted, isFalse);
    });

    run('the broker down behind Zigbee2MQTT: the save is false', (p) => p..brokerUp = false..install(doorEngineSource('4.0.0')),
        (a, page, mgr, repo) {
      bool? saved;
      repo.save(_home, _rule('r1')).then((v) => saved = v);
      a.flushMicrotasks();
      expect(saved, isFalse);
    });

    run('the list follows the door: the snapshot, then a rule a broker phone writes',
        (p) => p..broker['${_rules}r1'] = _rule('r1').encode()..install(doorEngineSource('4.0.0')),
        (a, page, mgr, repo) {
      final lists = <List<String>>[];
      final sub = repo.watch(_home).listen((l) => lists.add([for (final r in l) r.id]));
      a.flushMicrotasks();
      expect(lists.last, ['r1']);
      page.brokerWrite('${_rules}r2', _rule('r2').encode());
      a.flushMicrotasks();
      expect(lists.last, ['r1', 'r2']);
      page.brokerWrite('${_rules}r1', '');
      a.flushMicrotasks();
      expect(lists.last, ['r2']);
      sub.cancel();
    });
  });

  test('the sheet and the Remote steps know the new phases', () {
    expect(engineSheetKind(const EngineView(phase: HubEnginePhase.needsUpdate)), EngineSheetKind.install);
    expect(engineSheetKind(const EngineView(phase: HubEnginePhase.needsBroker)), EngineSheetKind.needsBroker);
    RemoteEngineStep step(HubEnginePhase p) => remoteEngineStep(connected: true, phase: p, seenInstalled: false);
    // Step 1 reads "Update the Engine", never a spinner with no end.
    expect(step(HubEnginePhase.needsUpdate), RemoteEngineStep.update);
    expect(step(HubEnginePhase.needsBroker), RemoteEngineStep.needsBroker);
    expect(step(HubEnginePhase.checking), RemoteEngineStep.checking);
    expect(step(HubEnginePhase.notInstalled), RemoteEngineStep.install);
  });
}

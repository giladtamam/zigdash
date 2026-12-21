// History on a home reached through Zigbee2MQTT's page
// (docs/design/plus-all-z2m.md §1, §2, §2b; stage 4), against a fake page
// that behaves like Zigbee2MQTT's frontend.ts: the days are read by gets,
// History is on only once the Engine said its config is on the broker,
// and every History screen follows the page door together.

import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart';
import 'package:zigdash/engine/automation.dart';
import 'package:zigdash/engine/automations_repo.dart';
import 'package:zigdash/engine/engine_providers.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/dashboards/widgets/history_on_card.dart';
import 'package:zigdash/features/devices/devices_providers.dart' show homeBaseTopicProvider;
import 'package:zigdash/features/history/history_chart.dart';
import 'package:zigdash/features/history/history_record.dart';
import 'package:zigdash/features/history/history_service.dart';
import 'package:zigdash/features/history/history_setup_flow.dart';
import 'package:zigdash/features/history/history_sheet.dart';
import 'package:zigdash/features/history/history_sync.dart';
import 'package:zigdash/features/pro/pro.dart';
import 'package:zigdash/features/pro/pro_trial.dart';
import 'package:zigdash/features/pro/pro_trial_card.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/page_door.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';
import 'package:zigdash/mqtt/providers/page_door_provider.dart';

import '../../mqtt/fake_z2m_page.dart';

const _id = 'c1';
const _config = 'zigdash/history/config';
const _beat = 'zigdash/history/bridge/state';
/// The days a view reads are counted from the real clock.
final _now = DateTime.now();

String _dayTopic(DateTime d) => historyRecordTopic('0xa1', 'temperature', d);

/// A day record with a value in every slot of the day's first hours.
String _record(double v) => jsonEncode({
  'v': 1,
  'b': [
    for (var i = 0; i < 96; i++) [i, v, v - 1, v + 1],
  ],
});

class _Sink implements AnalyticsSink {
  final sent = <String>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add('$name $props');
}

final _row = Connection(
  transport: ConnectionTransport.z2mPage,
  id: _id,
  name: 'Home',
  host: 'hub.test',
  port: 8080,
  protocol: MqttProtocol.ws,
  keepAliveSeconds: 60,
  autoConnect: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Repo implements ConnectionRepo {
  @override
  Future<Connection?> getById(String id) async => _row;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Rig {
  _Rig(this.page, this.mgr, this.sink, this.prefs);
  final FakeZ2mPage page;
  final MqttManager mgr;
  final _Sink sink;
  final SharedPreferences prefs;

  /// History's config as the home's broker keeps it; null when none.
  String? get configOnBroker => page.broker[_config];

  /// The get frames the page received.
  int get gets => page.gets.length;
}

/// The view, the install and the door run partly outside the test's fake
/// clock.
Future<void> _settle(WidgetTester tester, {int rounds = 8}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The connections this test opened, wound down at its end.
final _open = <MqttManager>[];

/// A widget test that leaves no timer behind: the tree goes, the manager's
/// unsubscribe grace runs out, the connection closes.
void _test(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    _open.clear();
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
    for (final m in _open) {
      m.disconnect();
    }
    await tester.pump(const Duration(seconds: 31));
  });
}

/// A page with an Engine that has the door and records History.
void _recording(FakeZ2mPage page) {
  page.onEngine = (e) {
    e.historyActive = true;
    e.doorCache[_beat] = 'online';
  };
  page.install(doorEngineSource('4.0.0'));
}

Future<_Rig> _pump(
  WidgetTester tester,
  Widget home, {
  void Function(FakeZ2mPage page)? hub,
  String? source,
  bool sourceFails = false,
  Map<String, Object> prefs = const {},
  List<Override> more = const [],
  MqttManager Function(FakeZ2mPage page)? manager,
}) async {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'analytics_consent': true, ...prefs});
  final p = await SharedPreferences.getInstance();
  final page = FakeZ2mPage();
  hub?.call(page);
  final mgr = manager?.call(page) ?? page.manager(id: _id);
  addTearDown(mgr.dispose);
  _open.add(mgr);
  final sink = _Sink();
  final db = AppDatabase.test(NativeDatabase.memory());
  addTearDown(db.close);
  if (manager == null) {
    unawaited(mgr.connect());
    await tester.pump();
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(p),
        analyticsAvailableProvider.overrideWithValue(true),
        analyticsSinkProvider.overrideWithValue(sink),
        appDatabaseProvider.overrideWithValue(db),
        connectionRepoProvider.overrideWithValue(_Repo()),
        connectionByIdProvider.overrideWith((ref, _) async => _row),
        connectionsStreamProvider.overrideWith((ref) => Stream.value([_row])),
        mqttManagerProvider.overrideWith((ref, _) async => mgr),
        homeBaseTopicProvider.overrideWith((ref, _) => 'zigbee2mqtt'),
        automationsProvider.overrideWith((ref, _) => Stream.value(const <Automation>[])),
        engineSourceProvider.overrideWith(
          (ref) async => sourceFails ? throw StateError('no source') : source ?? doorEngineSource('4.0.0'),
        ),
        proTrialNowProvider.overrideWithValue(() => _now),
        // A build where the local trial is offered (Play, before Plus).
        proTrialOfferedProvider.overrideWithValue(true),
        proPlusBuildProvider.overrideWithValue(false),
        proStatusProvider.overrideWithValue(ProStatus.locked),
        ...more,
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (_, ref, _) {
            // As under the app's shell: the Home's connection is there
            // before any of its screens.
            // And the trial's state is long loaded (the dashboard's trial
            // card reads it from the first frame).
            ref.watch(proTrialProvider);
            if (!ref.watch(mqttManagerProvider(_id)).hasValue) {
              return const SizedBox();
            }
            return home;
          },
        ),
      ),
    ),
  );
  await _settle(tester);
  return _Rig(page, mgr, sink, p);
}

final _sheet = Scaffold(
  body: HistorySheet(
    connectionId: _id,
    ieee: '0xa1',
    path: 'temperature',
    title: 'Living room',
    unit: '°C',
    now: () => _now,
  ),
);

const _card = Scaffold(
  body: SingleChildScrollView(child: HistoryOnCard(connectionId: _id)),
);

/// The trial's pending "turned History on here" mark.
ProTrialFrom? _marked(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(Scaffold).first),
).read(proTrialProvider).pendingFrom;

Future<void> _turnOn(WidgetTester tester) async {
  await tester.pump(historyOnGrace);
  await _settle(tester);
  await tester.tap(find.byKey(const Key('history-on-turn-on')));
  // The rules waiting for an Engine are looked for first (2 s), then the
  // install and its door.
  await tester.pump(const Duration(seconds: 3));
  await _settle(tester, rounds: 12);
}

void main() {
  group('the sheet', () {
    _test('an open door and a recorder: the days come by one get, and the chart shows', (tester) async {
      final rig = await _pump(
        tester,
        _sheet,
        hub: (page) {
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
          page.broker[_dayTopic(_now.subtract(const Duration(days: 1)))] = _record(19);
        },
      );
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(find.byType(HistoryChart), findsOneWidget);
      expect(rig.page.gets, [
        [_dayTopic(_now.subtract(const Duration(days: 1))), _dayTopic(_now)],
      ]);
      expect(find.byKey(const Key('history-needs-broker')), findsNothing);
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
    });

    _test('while the get runs the sheet waits: never "No values yet" before the days are in', (tester) async {
      await _pump(
        tester,
        _sheet,
        hub: (page) {
          _recording(page);
          page.getTakes = const Duration(milliseconds: 1500);
          page.broker[_dayTopic(_now)] = _record(21);
        },
      );
      expect(find.byKey(const Key('history-reading')), findsOneWidget);
      expect(find.textContaining('No values yet'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1500));
      await _settle(tester);
      expect(find.byType(HistoryChart), findsOneWidget);
    });

    _test('a recorder and no values: "No values yet", no retry', (tester) async {
      final rig = await _pump(
        tester,
        _sheet,
        hub: (page) {
          _recording(page);
          page.broker[_config] = jsonEncode({
            'readings': [
              {'ieee': '0xa1', 'attr': 'temperature', 'path': 'temperature', 'topic': 'zigbee2mqtt/Living room'},
            ],
          });
        },
      );
      expect(rig.gets, 1);
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
      expect(find.byType(HistoryChart), findsNothing);
      expect(find.byKey(const Key('history-reading')), findsNothing);
    });

    _test("a failed get: \"Couldn't load history\" with one retry, which sends a new get", (tester) async {
      final rig = await _pump(
        tester,
        _sheet,
        hub: (page) {
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
          page.getFails = (nth, _) => nth == 0;
        },
      );
      expect(find.byKey(const Key('history-load-failed')), findsOneWidget);
      expect(find.text("Couldn't load history"), findsOneWidget);
      // Not a chart from the records that came before the get failed, not
      // "No values yet".
      expect(find.byType(HistoryChart), findsNothing);
      expect(find.textContaining('No values yet'), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(rig.gets, 1);
      // Inside the 3 s a left subscription is otherwise kept for.
      await tester.tap(find.byKey(const Key('history-retry')));
      await _settle(tester);
      expect(rig.gets, 2);
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
      expect(find.byType(HistoryChart), findsOneWidget);
    });

    _test('a failed 24 hours, then 7 days: a new get, and the chart shows', (tester) async {
      final rig = await _pump(
        tester,
        _sheet,
        more: [proStatusProvider.overrideWithValue(ProStatus.unlocked)],
        hub: (page) {
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
          page.broker[_dayTopic(_now.subtract(const Duration(days: 3)))] = _record(18);
          page.getFails = (nth, _) => nth == 0;
        },
      );
      expect(find.byKey(const Key('history-load-failed')), findsOneWidget);
      expect(rig.gets, 1);
      await tester.tap(find.text('7 days'));
      await _settle(tester);
      expect(rig.gets, 2);
      expect(rig.page.gets.last, hasLength(8));
      expect(rig.page.gets.last, contains(_dayTopic(_now)));
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
      expect(find.byType(HistoryChart), findsOneWidget);
      // And back: 24 hours shows too (its days are the week's, just read).
      await tester.tap(find.text('24 hours'));
      await _settle(tester);
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
      expect(find.byType(HistoryChart), findsOneWidget);
    });

    _test("a reconnect under \"Couldn't load history\": no get behind the error", (tester) async {
      final rig = await _pump(
        tester,
        _sheet,
        hub: (page) {
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
          page.getFails = (nth, _) => nth == 0;
        },
      );
      expect(find.byKey(const Key('history-load-failed')), findsOneWidget);
      expect(rig.gets, 1);
      rig.page.dropClients();
      await tester.pump(const Duration(milliseconds: 50));
      expect(rig.mgr.isConnected, isFalse);
      for (var i = 0; i < 20 && !rig.mgr.isConnected; i++) {
        await tester.pump(const Duration(seconds: 1));
        await _settle(tester, rounds: 2);
      }
      await _settle(tester);
      expect(rig.mgr.isConnected, isTrue);
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(find.byKey(const Key('history-load-failed')), findsOneWidget);
      expect(rig.gets, 1);
      // The retry still reads.
      await tester.tap(find.byKey(const Key('history-retry')));
      await _settle(tester);
      expect(rig.gets, 2);
      expect(find.byType(HistoryChart), findsOneWidget);
    });

    _test('a get that never ends: the error after its 10 s, not a spinner for good', (tester) async {
      await _pump(
        tester,
        _sheet,
        hub: (page) {
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
          page.getEnds = false;
        },
      );
      expect(find.byKey(const Key('history-reading')), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await _settle(tester);
      expect(find.byKey(const Key('history-load-failed')), findsOneWidget);
      expect(find.byKey(const Key('history-reading')), findsNothing);
    });

    _test('no door (no Engine): the set-up card and not the retry; no get, no "this phone"', (tester) async {
      final rig = await _pump(tester, _sheet);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(rig.mgr.doorState, PageDoorState.noDoor);
      expect(find.text('Set up on the hub'), findsOneWidget);
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
      expect(find.byKey(const Key('history-retry')), findsNothing);
      expect(find.byKey(const Key('history-needs-broker')), findsNothing);
      expect(find.text('Record on this device'), findsNothing);
      expect(find.text('Use this phone instead'), findsNothing);
      expect(rig.gets, 0);
      expect(rig.page.received.where((f) => f.$2 is Map && (f.$2 as Map)['get'] != null), isEmpty);
    });

    _test('set up from the sheet: install → the door opens → the config is kept on the broker → marked on', (
      tester,
    ) async {
      final rig = await _pump(tester, _sheet);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.text('Set up on the hub'));
      await tester.pump(const Duration(seconds: 3));
      await _settle(tester, rounds: 12);
      expect(rig.page.engine, isNotNull);
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(rig.configOnBroker, isNotNull);
      expect(decodeConfigHome(rig.configOnBroker!), 'Home');
      // Through the door: an in frame, kept (retained) on the broker.
      final frame = rig.page.engine!.handled.lastWhere((f) => f['t'] == _config);
      expect(frame['r'], isTrue);
      expect(find.textContaining('Recording.'), findsOneWidget);
      expect(_marked(tester), ProTrialFrom.sheet);
      expect(rig.sink.sent.where((e) => e.startsWith('history_setup')).single, contains('installed'));
    });

    _test('set up from the sheet: no 2 s wait for rules before the install', (tester) async {
      final rig = await _pump(tester, _sheet);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.text('Set up on the hub'));
      await _settle(tester, rounds: 9);
      expect(rig.page.engine, isNotNull);
    });

    _test("set up, and the save is never answered: \"Couldn't reach the hub. Try again.\", the set-up stays", (
      tester,
    ) async {
      final rig = await _pump(tester, _sheet, hub: (page) => page.answersSave = false);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.text('Set up on the hub'));
      var said = false;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(seconds: 1));
        await _settle(tester, rounds: 1);
        said = said || find.text("Couldn't reach the hub. Try again.").evaluate().isNotEmpty;
      }
      expect(said, isTrue);
      // The page stayed connected, with no door (no Engine).
      expect(rig.mgr.isConnected, isTrue);
      expect(rig.mgr.doorState, PageDoorState.noDoor);
      expect(rig.page.engine, isNull);
      expect(find.byKey(const Key('history-needs-broker')), findsNothing);
      expect(find.text('Set up on the hub'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.bySubtype<FilledButton>()).onPressed, isNotNull);
      expect(_marked(tester), isNull);
      expect(rig.sink.sent.where((e) => e.startsWith('history_setup')).single, contains('failed'));
    });

    _test('set up, and the socket drops while the installed Engine is asked for its door: try again, not the broker', (
      tester,
    ) async {
      final rig = await _pump(tester, _sheet, source: oldEngineSource('3.19.0'));
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.text('Set up on the hub'));
      await _settle(tester, rounds: 9);
      // Saved, and its hello is out (5 s): the page goes.
      expect(rig.page.engine, isNotNull);
      rig.page.up = false;
      rig.page.dropClients();
      var said = false;
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(seconds: 1));
        await _settle(tester, rounds: 1);
        said = said || find.text("Couldn't reach the hub. Try again.").evaluate().isNotEmpty;
      }
      expect(said, isTrue);
      expect(find.byKey(const Key('history-needs-broker')), findsNothing);
      expect(_marked(tester), isNull);
    });

    _test('set up, and Zigbee2MQTT refuses the save: the broker text, no set-up button', (tester) async {
      final rig = await _pump(tester, _sheet, hub: (page) => page.refusesSave = true);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.text('Set up on the hub'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 1));
        await _settle(tester, rounds: 1);
      }
      expect(rig.page.engine, isNull);
      expect(find.byKey(const Key('history-needs-broker')), findsOneWidget);
      expect(find.text('Set up on the hub'), findsNothing);
      expect(find.text("Couldn't reach the hub. Try again."), findsNothing);
      expect(_marked(tester), isNull);
    });

    _test('set up, and the Engine installed has no door: the broker text, History not marked on', (
      tester,
    ) async {
      final rig = await _pump(tester, _sheet, source: oldEngineSource('3.19.0'));
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.text('Set up on the hub'));
      await tester.pump(const Duration(seconds: 3));
      await _settle(tester);
      // The hello after the save is given its 5 s.
      await tester.pump(const Duration(seconds: 9));
      await _settle(tester, rounds: 12);
      expect(find.byKey(const Key('history-needs-broker')), findsOneWidget);
      expect(find.text('History needs your MQTT broker'), findsOneWidget);
      expect(find.textContaining('Recording.'), findsNothing);
      expect(find.text('Record on this device'), findsNothing);
      expect(rig.configOnBroker, isNull);
      expect(_marked(tester), isNull);
      expect(rig.sink.sent.where((e) => e.startsWith('history_setup')).single, contains('failed'));
    });

    _test('set up, and the config is refused (the broker is down behind Zigbee2MQTT): try again, unmarked', (
      tester,
    ) async {
      final rig = await _pump(tester, _sheet, hub: (page) => page.brokerUp = false);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.text('Set up on the hub'));
      await tester.pump(const Duration(seconds: 3));
      await _settle(tester, rounds: 12);
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(find.text("Couldn't reach the hub. Try again."), findsOneWidget);
      expect(find.textContaining('Recording.'), findsNothing);
      expect(find.byKey(const Key('history-needs-broker')), findsNothing);
      expect(rig.configOnBroker, isNull);
      expect(_marked(tester), isNull);
    });

    _test('set up, and the config is never answered: after 5 s try again, unmarked', (tester) async {
      await _pump(
        tester,
        _sheet,
        hub: (page) => page.onEngine = (e) => e.answersOk = false,
      );
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      await tester.tap(find.text('Set up on the hub'));
      await tester.pump(const Duration(seconds: 3));
      await _settle(tester, rounds: 12);
      expect(find.text("Couldn't reach the hub. Try again."), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
      expect(find.text("Couldn't reach the hub. Try again."), findsOneWidget);
      expect(find.textContaining('Recording.'), findsNothing);
      expect(_marked(tester), isNull);
      // The sheet is free again (this Engine answers no get either: its
      // 10 s first).
      await tester.pump(const Duration(seconds: 10));
      await _settle(tester);
      expect(find.text('Set up on the hub'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.bySubtype<FilledButton>()).onPressed, isNotNull);
    });

    _test("the Engine cannot serve this home (needs your broker): the broker text, no set-up button", (
      tester,
    ) async {
      await _pump(
        tester,
        _sheet,
        more: [
          engineViewProvider.overrideWith(
            (ref, _) => Stream.value(const EngineView(phase: HubEnginePhase.needsBroker)),
          ),
        ],
      );
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(find.byKey(const Key('history-needs-broker')), findsOneWidget);
      expect(find.bySubtype<FilledButton>(), findsNothing);
    });

    _test('the recorder is not online and the get fails: the set-up card wins over the retry', (
      tester,
    ) async {
      final rig = await _pump(
        tester,
        _sheet,
        hub: (page) {
          page.install(doorEngineSource('4.0.0'));
          page.getFails = (_, _) => true;
        },
      );
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(rig.gets, 1);
      expect(find.text('Set up on the hub'), findsOneWidget);
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
      expect(find.text('Record on this device'), findsNothing);
    });

    _test('the door goes away under an open sheet: back to the set-up card, no retry', (tester) async {
      final rig = await _pump(
        tester,
        _sheet,
        hub: (page) {
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
        },
      );
      expect(find.byType(HistoryChart), findsOneWidget);
      // Someone removes the Engine in Zigbee2MQTT's own page.
      rig.mgr.publishRaw(
        'zigbee2mqtt/bridge/request/extension/remove',
        jsonEncode({'name': engineExtensionName}),
      );
      await _settle(tester);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(rig.mgr.doorState, PageDoorState.noDoor);
      expect(find.byType(HistoryChart), findsNothing);
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
      expect(find.text('Set up on the hub'), findsOneWidget);
    });

    _test('the socket drops under a chart: the chart stays, never the set-up card; the reconnect reads again', (
      tester,
    ) async {
      final rig = await _pump(
        tester,
        _sheet,
        hub: (page) {
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
        },
      );
      expect(find.byType(HistoryChart), findsOneWidget);
      expect(rig.gets, 1);
      rig.page.dropClients();
      await tester.pump(const Duration(milliseconds: 50));
      expect(rig.mgr.isConnected, isFalse);
      expect(find.byType(HistoryChart), findsOneWidget);
      expect(find.text('Set up on the hub'), findsNothing);
      expect(find.byKey(const Key('history-load-failed')), findsNothing);
      // Back on the page: the door opens and the days are read again.
      for (var i = 0; i < 20 && !rig.mgr.isConnected; i++) {
        await tester.pump(const Duration(seconds: 1));
        await _settle(tester, rounds: 2);
      }
      await _settle(tester);
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(rig.gets, 2);
      expect(find.byType(HistoryChart), findsOneWidget);
      expect(find.text('Set up on the hub'), findsNothing);
    });

    _test('away, through the relay: one true line; no spinner, no retry, no set-up, nothing asked', (
      tester,
    ) async {
      final mgr = _AwayManager();
      await _pump(tester, _sheet, manager: (_) => mgr);
      await tester.pump(const Duration(seconds: 20));
      await _settle(tester);
      expect(find.byKey(const Key('history-away')), findsOneWidget);
      expect(find.text("History shows when you're at home"), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.bySubtype<FilledButton>(), findsNothing);
      expect(find.byKey(const Key('history-retry')), findsNothing);
      expect(mgr.subscribed.where((t) => t.startsWith('zigdash/history/0x')), isEmpty);
    });
  });

  group('the days of a view', () {
    _test('one batch of two fails: that view is an error, not a chart with days missing', (tester) async {
      // Three month views in one turn: 90 days, so gets of 64 and 26. The
      // second fails; the third view has days in both.
      final keys = [
        for (final attr in ['a', 'b', 'c'])
          (connectionId: _id, ieee: '0xa1', attr: attr, range: HistoryRange.month),
      ];
      final seen = <String, AsyncValue<Map<String, List<HistoryPoint>>>>{};
      final rig = await _pump(
        tester,
        Consumer(
          builder: (_, ref, _) {
            for (final k in keys) {
              seen[k.attr] = ref.watch(historyDaysProvider(k));
            }
            return const SizedBox();
          },
        ),
        hub: (page) {
          _recording(page);
          final today = DateTime.now();
          for (final attr in ['a', 'b', 'c']) {
            for (var d = 0; d < 30; d++) {
              page.broker[historyRecordTopic('0xa1', attr, today.subtract(Duration(days: d)))] = _record(20);
            }
          }
          page.getFails = (nth, _) => nth == 1;
        },
      );
      expect(rig.page.gets.map((g) => g.length), [64, 26]);
      final failed = [
        for (final e in seen.entries)
          if (e.value.hasError) e.key,
      ];
      expect(failed, isNotEmpty);
      for (final e in seen.entries) {
        if (e.value.hasError) {
          expect(e.value.error, isA<HistoryReadFailed>());
          // Not the days that did come.
          expect(e.value.valueOrNull, isNull);
        } else {
          expect(e.value.requireValue, hasLength(30));
        }
      }
      expect(failed.length, lessThan(3));
    });
  });

  group('the days of a view, as they come', () {
    _test('the complete map first and last: no part of it follows', (tester) async {
      final key = (connectionId: _id, ieee: '0xa1', attr: 'temperature', range: HistoryRange.week);
      final seen = <Map<String, List<HistoryPoint>>>[];
      await _pump(
        tester,
        Consumer(
          builder: (_, ref, _) {
            ref.listen(historyDaysProvider(key), (_, next) {
              final v = next.valueOrNull;
              if (v != null && !next.isLoading) seen.add(v);
            });
            return const SizedBox();
          },
        ),
        hub: (page) {
          _recording(page);
          for (var d = 0; d < 5; d++) {
            page.broker[_dayTopic(DateTime.now().subtract(Duration(days: d)))] = _record(20.0 + d);
          }
        },
      );
      await _settle(tester);
      expect(seen, isNotEmpty);
      expect(seen.map((m) => m.length), everyElement(5));
      expect(seen.last, hasLength(5));
    });

    _test('one view failed and still held, another asks the same day: it is read again', (tester) async {
      final rig = await _pump(
        tester,
        const SizedBox(),
        hub: (page) {
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
          page.getFails = (nth, _) => nth == 0;
        },
      );
      final topic = _dayTopic(_now);
      // A holder that does not let go when its read fails.
      final first = rig.mgr.subscribe(topic).listen((_) {});
      Object? firstError;
      unawaited(rig.mgr.subscribedOn(topic).then((_) {}, onError: (Object e) => firstError = e));
      await _settle(tester);
      expect(firstError, isNotNull);
      expect(rig.gets, 1);
      final got = <String>[];
      final second = rig.mgr.subscribe(topic).listen((m) => got.add(m.payload));
      var acked = false;
      unawaited(rig.mgr.subscribedOn(topic).then((_) => acked = true, onError: (Object _) {}));
      await _settle(tester);
      expect(rig.gets, 2);
      expect(acked, isTrue);
      expect(got, [_record(21)]);
      unawaited(first.cancel());
      unawaited(second.cancel());
      rig.mgr.unsubscribe(topic);
      rig.mgr.unsubscribe(topic);
    });
  });

  group('turning History on from the card', () {
    _test('no 2 s wait for rules before the install: the Engine is on the hub within a second', (tester) async {
      final rig = await _pump(tester, _card);
      await tester.pump(historyOnGrace);
      await _settle(tester);
      await tester.tap(find.byKey(const Key('history-on-turn-on')));
      await _settle(tester, rounds: 9);
      expect(rig.page.engine, isNotNull);
    });

    _test('add-ons allowed from the card: no 2 s wait for rules before the restart', (tester) async {
      final rig = await _pump(
        tester,
        _card,
        hub: (page) => page
          ..externalJs = false
          ..refresh(),
      );
      await tester.pump(historyOnGrace);
      await _settle(tester);
      await tester.tap(find.byKey(const Key('history-on-turn-on')));
      await tester.pump(const Duration(seconds: 3));
      await _settle(tester);
      // The card was built just now: its rules watch is as young as the tap.
      await tester.tap(find.byKey(const Key('history-on-allow')));
      await _settle(tester, rounds: 9);
      expect(rig.page.received.map((f) => f.$1), contains('bridge/request/options'));
    });

    _test('a day asked and given back before the page was reached: connecting reads nothing', (tester) async {
      late FakeZ2mPage thePage;
      final rig = await _pump(
        tester,
        const SizedBox(),
        hub: (page) {
          thePage = page;
          _recording(page);
          page.broker[_dayTopic(_now)] = _record(21);
        },
        // Not connected yet: a view opens and gives up first.
        manager: (page) => page.manager(id: _id),
      );
      expect(rig.mgr.isConnected, isFalse);
      expect(rig.mgr.pageDoor, isNull);
      final sub = rig.mgr.subscribe(_dayTopic(_now)).listen((_) {});
      unawaited(sub.cancel());
      rig.mgr.unsubscribe(_dayTopic(_now));
      // Inside the 3 s a left subscription is otherwise kept for.
      unawaited(rig.mgr.connect());
      await tester.pump();
      await _settle(tester);
      expect(rig.mgr.isConnected, isTrue);
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(thePage.gets, isEmpty);
    });

    _test("the install throws before it is sent: \"Couldn't reach the hub. Try again.\", not the broker text", (
      tester,
    ) async {
      final rig = await _pump(tester, _card, sourceFails: true);
      await _turnOn(tester);
      expect(rig.mgr.isConnected, isTrue);
      expect(rig.mgr.doorState, PageDoorState.noDoor);
      expect(rig.page.engine, isNull);
      expect(find.text("Couldn't reach the hub. Try again."), findsOneWidget);
      expect(find.byKey(const Key('history-on-broker')), findsNothing);
      expect(find.byKey(const Key('history-on-turn-on')), findsOneWidget);
      expect(_marked(tester), isNull);
    });

    _test("the save is never answered: \"Couldn't reach the hub. Try again.\", not the broker text", (tester) async {
      final rig = await _pump(tester, _card, hub: (page) => page.answersSave = false);
      await tester.pump(historyOnGrace);
      await _settle(tester);
      await tester.tap(find.byKey(const Key('history-on-turn-on')));
      // The save's answer is waited for, then the door's.
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(seconds: 1));
        await _settle(tester, rounds: 1);
      }
      expect(rig.page.engine, isNull);
      expect(find.text("Couldn't reach the hub. Try again."), findsOneWidget);
      expect(find.byKey(const Key('history-on-broker')), findsNothing);
      expect(find.byKey(const Key('history-on-turn-on')), findsOneWidget);
      expect(rig.configOnBroker, isNull);
      expect(_marked(tester), isNull);
    });

    _test('the save is refused by Zigbee2MQTT: the broker text stays', (tester) async {
      final rig = await _pump(tester, _card, hub: (page) => page.refusesSave = true);
      await tester.pump(historyOnGrace);
      await _settle(tester);
      await tester.tap(find.byKey(const Key('history-on-turn-on')));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(seconds: 1));
        await _settle(tester, rounds: 1);
      }
      expect(rig.page.engine, isNull);
      expect(find.byKey(const Key('history-on-broker')), findsOneWidget);
      expect(find.text("Couldn't reach the hub. Try again."), findsNothing);
      expect(_marked(tester), isNull);
    });

    _test('"Record history on this device" kept on from before: the card is offered all the same', (tester) async {
      final rig = await _pump(tester, _card, prefs: {'history_record_here_$_id': true});
      await _turnOn(tester);
      expect(rig.page.engine, isNotNull);
      expect(rig.configOnBroker, isNotNull);
      // The hub records, not this phone.
      expect(find.textContaining('Recording.'), findsOneWidget);
      expect(find.textContaining('this device'), findsNothing);
    });

    _test('install → the door opens → the config is kept on the broker → done and marked', (tester) async {
      final rig = await _pump(tester, _card);
      await _turnOn(tester);
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(rig.configOnBroker, isNotNull);
      expect(find.textContaining('Recording.'), findsOneWidget);
      expect(rig.prefs.getString(historyOnDoneKey(_id)), '1');
      expect(_marked(tester), isNotNull);
      expect(rig.sink.sent.where((e) => e.startsWith('history_setup')).single, contains('installed'));
    });

    _test('an Engine from before the door: updated, then the same', (tester) async {
      final rig = await _pump(
        tester,
        _card,
        hub: (page) => page.install(oldEngineSource('3.19.0')),
      );
      // The old Engine gives no door: the view says Update after 5 s.
      await tester.pump(const Duration(seconds: 6));
      await _turnOn(tester);
      expect(rig.page.engine!.version, '4.0.0');
      expect(rig.mgr.doorState, PageDoorState.open);
      expect(rig.configOnBroker, isNotNull);
      expect(find.textContaining('Recording.'), findsOneWidget);
    });

    _test('installed, and no door comes: the broker is asked for; not marked on, nothing said', (
      tester,
    ) async {
      final rig = await _pump(tester, _card, source: oldEngineSource('3.19.0'));
      await _turnOn(tester);
      await tester.pump(const Duration(seconds: 9));
      await _settle(tester, rounds: 12);
      expect(find.byKey(const Key('history-on-broker')), findsOneWidget);
      expect(find.byKey(const Key('history-on-phone')), findsNothing);
      expect(find.textContaining('Recording.'), findsNothing);
      expect(rig.configOnBroker, isNull);
      expect(rig.prefs.getString(historyOnDoneKey(_id)), isNull);
      expect(_marked(tester), isNull);
    });

    _test('the config is refused: the offer again with "try again"; not marked on', (tester) async {
      final rig = await _pump(tester, _card, hub: (page) => page.brokerUp = false);
      await _turnOn(tester);
      expect(find.text("Couldn't reach the hub. Try again."), findsOneWidget);
      expect(find.byKey(const Key('history-on-turn-on')), findsOneWidget);
      expect(find.byKey(const Key('history-on-broker')), findsNothing);
      expect(find.textContaining('Recording.'), findsNothing);
      expect(rig.prefs.getString(historyOnDoneKey(_id)), isNull);
      expect(_marked(tester), isNull);
      // The broker is back: the second try turns it on.
      rig.page.brokerUp = true;
      await tester.tap(find.byKey(const Key('history-on-turn-on')));
      await tester.pump(const Duration(seconds: 3));
      await _settle(tester, rounds: 12);
      expect(rig.configOnBroker, isNotNull);
      expect(rig.prefs.getString(historyOnDoneKey(_id)), '1');
    });

    _test('the config is never answered: free again after 5 s; not marked on', (tester) async {
      final rig = await _pump(
        tester,
        _card,
        hub: (page) => page.onEngine = (e) => e.answersOk = false,
      );
      await _turnOn(tester);
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
      expect(find.text("Couldn't reach the hub. Try again."), findsOneWidget);
      expect(rig.prefs.getString(historyOnDoneKey(_id)), isNull);
      expect(_marked(tester), isNull);
    });

    _test('the socket closes right after the install: "try again", not "needs your broker"', (tester) async {
      final rig = await _pump(
        tester,
        _card,
        hub: (page) {
          page.restartTakes = const Duration(seconds: 30);
          var once = false;
          page.onEngine = (e) {
            if (once) return;
            once = true;
            e.answersHello = false;
            // The page goes away under the new Engine's hello.
            Timer(const Duration(milliseconds: 500), page.restart);
          };
        },
      );
      await _turnOn(tester);
      await _settle(tester);
      expect(find.text("Couldn't reach the hub. Try again."), findsOneWidget);
      expect(find.byKey(const Key('history-on-broker')), findsNothing);
      expect(rig.prefs.getString(historyOnDoneKey(_id)), isNull);
      expect(_marked(tester), isNull);
    });

    _test('away, through the relay: the card is not offered, and nothing is turned on or said', (tester) async {
      final mgr = _AwayManager();
      final history = _ConfigSpy();
      HistoryOn? ended;
      final rig = await _pump(
        tester,
        Scaffold(
          body: Column(
            children: [
              const HistoryOnCard(connectionId: _id),
              Consumer(
                builder: (_, ref, _) => TextButton(
                  onPressed: () async =>
                      ended = await turnOnHistory(ref, _id, from: HistorySetupFrom.card),
                  child: const Text('turn on anyway'),
                ),
              ),
            ],
          ),
        ),
        manager: (_) => mgr,
        more: [
          historyServiceProvider.overrideWithValue(history),
          // The Engine's report came down the relay: it runs.
          engineViewProvider.overrideWith(
            (ref, _) => Stream.value(const EngineView(phase: HubEnginePhase.running, away: true)),
          ),
        ],
      );
      await tester.pump(historyOnGrace);
      await _settle(tester);
      expect(find.byKey(const Key('history-on-card')), findsNothing);
      // Even asked for (a tap as the phone left home): nothing.
      await tester.tap(find.text('turn on anyway'));
      await _settle(tester);
      expect(ended, HistoryOn.cancelled);
      expect(history.published, isEmpty);
      expect(_marked(tester), isNull);
      expect(rig.prefs.getString(historyOnDoneKey(_id)), isNull);
      expect(find.textContaining('Recording.'), findsNothing);
      expect(find.text("Couldn't reach the hub. Try again."), findsNothing);
    });

    _test('while the hub is checked no "Use this phone instead" is offered', (tester) async {
      final views = StreamController<EngineView>();
      addTearDown(views.close);
      await _pump(
        tester,
        _card,
        more: [engineViewProvider.overrideWith((ref, _) => views.stream)],
      );
      await tester.pump(historyOnGrace);
      await _settle(tester);
      await tester.tap(find.byKey(const Key('history-on-turn-on')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Checking your hub…'), findsOneWidget);
      expect(find.byKey(const Key('history-on-use-phone')), findsNothing);
      // Let the check run out.
      await tester.pump(const Duration(seconds: 21));
      await _settle(tester);
    });
  });

  group('the config', () {
    test('a page home with no door (moved to the relay): not published, and nothing is written', () async {
      final db = AppDatabase.test(NativeDatabase.memory());
      addTearDown(db.close);
      final mgr = _AwayManager();
      addTearDown(mgr.dispose);
      final service = HistoryService(db, _Repo(), (_) async => mgr);
      expect(mgr.pageDoor, isNull);
      expect(await service.publishConfig(_id), isFalse);
      expect(mgr.published, isEmpty);
    });
  });

  group('the screens switch together', () {
    _test('a page home that records: no History card; the trial offer follows its recorder', (tester) async {
      await _pump(
        tester,
        const Scaffold(
          body: Column(
            children: [HistoryOnCard(connectionId: _id), ProTrialCard(connectionId: _id)],
          ),
        ),
        hub: _recording,
      );
      await tester.pump(historyOnGrace);
      await _settle(tester);
      expect(find.byKey(const Key('history-on-card')), findsNothing);
      expect(find.byKey(const Key('pro-trial-card')), findsOneWidget);
      expect(find.byKey(const Key('pro-trial-start')), findsOneWidget);
    });

    _test('a page home with no recorder: the History card, and no trial offer', (tester) async {
      await _pump(
        tester,
        const Scaffold(
          body: Column(
            children: [HistoryOnCard(connectionId: _id), ProTrialCard(connectionId: _id)],
          ),
        ),
      );
      await tester.pump(historyOnGrace);
      await _settle(tester);
      expect(find.byKey(const Key('history-on-card')), findsOneWidget);
      expect(find.byKey(const Key('pro-trial-card')), findsNothing);
    });

    _test("History turned on here: the trial starts when the page home's recorder reports", (tester) async {
      final rig = await _pump(
        tester,
        const Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [HistoryOnCard(connectionId: _id), ProTrialCard(connectionId: _id)],
            ),
          ),
        ),
      );
      await _turnOn(tester);
      expect(_marked(tester), isNotNull);
      // The recorder's beat, 40 s after the Engine started.
      rig.page.engine!
        ..historyActive = true
        ..doorCache[_beat] = 'online';
      rig.page.announce('bridge/zigdash/out', {'t': _beat, 'p': 'online', 'r': false});
      await _settle(tester);
      final trial = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(proTrialProvider);
      expect(trial.start, isNotNull);
    });

    _test("the recorder's list is kept in step through the door: on the broker, kept", (tester) async {
      final rig = await _pump(
        tester,
        const Scaffold(body: HistorySync(connectionId: _id)),
        hub: _recording,
      );
      await tester.pump(const Duration(seconds: 3));
      await _settle(tester);
      expect(rig.configOnBroker, isNotNull);
      final frame = rig.page.engine!.handled.lastWhere((f) => f['t'] == _config);
      expect(frame['r'], isTrue);
      // In step: the same list is not sent again.
      final sent = rig.page.engine!.handled.where((f) => f['t'] == _config).length;
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
      expect(rig.page.engine!.handled.where((f) => f['t'] == _config).length, sent);
    });
  });

  group('the door, as the screens read it', () {
    _test('waiting, open, closed with no Engine', (tester) async {
      final seen = <PageDoorReach?>[];
      final rig = await _pump(
        tester,
        Consumer(
          builder: (_, ref, _) {
            final r = ref.watch(pageDoorReachProvider(_id));
            if (r.hasValue && (seen.isEmpty || seen.last != r.value)) seen.add(r.value);
            return const SizedBox();
          },
        ),
      );
      expect(seen, [PageDoorReach.waiting]);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(seen, [PageDoorReach.waiting, PageDoorReach.closed]);
      // An Engine is saved on this connection: asked again, and open.
      rig.mgr.publishRaw(
        'zigbee2mqtt/bridge/request/extension/save',
        jsonEncode({'name': engineExtensionName, 'code': doorEngineSource('4.0.0')}),
      );
      await _settle(tester);
      expect(seen.last, PageDoorReach.open);
      // A dropped socket is not "no door": not judged while disconnected.
      rig.page.dropClients();
      await tester.pump(const Duration(milliseconds: 50));
      expect(seen.last, PageDoorReach.offline);
    });
  });
}

class _ConfigSpy implements HistoryService {
  final published = <String>[];
  @override
  Future<bool> publishConfig(String connectionId, {String? current}) async {
    published.add(connectionId);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// The home's name in a config payload.
String? decodeConfigHome(String payload) => (jsonDecode(payload) as Map)['home'] as String?;

/// A page home reached through the relay: connected, no page door, and
/// every subscribe acknowledged at once with nothing behind it.
class _AwayManager extends MqttManager {
  _AwayManager()
    : super(
        config: const BrokerConfig(
          id: _id,
          host: 'hub.test',
          port: 8080,
          protocol: MqttProtocol.ws,
          transport: ConnectionTransport.z2mPage,
        ),
        password: '',
      );

  final subscribed = <String>[];

  @override
  MqttStatus get status => MqttStatus.connected;
  @override
  bool get isConnected => true;
  @override
  MqttEndpoint? get activeEndpoint => MqttEndpoint.relay;
  @override
  Stream<MqttEndpoint?> get endpoint$ => Stream.value(MqttEndpoint.relay);

  @override
  Stream<MqttRxMessage> subscribe(String pattern) {
    subscribed.add(pattern);
    return const Stream.empty();
  }

  @override
  void unsubscribe(String pattern) {}

  @override
  Future<void> subscribedOn(String pattern) => Future<void>.value();

  /// What was written straight to the connection.
  final published = <String>[];

  @override
  void publishRaw(String topic, String payload, {mc.MqttQos qos = mc.MqttQos.atLeastOnce, bool retain = false}) =>
      published.add(topic);
}

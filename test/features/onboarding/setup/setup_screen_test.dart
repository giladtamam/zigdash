import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/support/get_help_screen.dart' show GetHelpLink;
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/features/onboarding/first_run.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/features/connections/diagnostics/connect_diagnostics.dart';
import 'package:zigdash/features/connections/discovery/address_check.dart';
import 'package:zigdash/features/connections/discovery/broker_probe.dart';
import 'package:zigdash/features/connections/discovery/broker_scan_service.dart';
import 'package:zigdash/features/connections/discovery/hub_probe.dart';
import 'package:zigdash/features/connections/discovery/no_network.dart';
import 'package:zigdash/features/discovery/models/z2m_device.dart';
import 'package:zigdash/features/onboarding/setup/recommendation_policy.dart';
import 'package:zigdash/features/connections/discovery/z2m_frontend.dart';
import 'package:zigdash/features/onboarding/setup/setup_candidate.dart';
import 'package:zigdash/features/onboarding/setup/setup_coordinator.dart';
import 'package:zigdash/features/onboarding/setup/setup_creator.dart';
import 'package:zigdash/features/onboarding/setup/setup_providers.dart';
import 'package:zigdash/features/onboarding/setup/setup_reminder.dart';
import 'package:zigdash/features/onboarding/setup/setup_screen.dart';
import 'package:zigdash/features/zha_move/zha_move.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/broker_config.dart';

const _lamp = Z2mDevice(
  friendlyName: 'lamp',
  type: 'EndDevice',
  exposes: [Z2mExpose(type: 'light')],
);
const _batterySensor = Z2mDevice(
  friendlyName: 'battery_sensor',
  type: 'EndDevice',
  exposes: [Z2mExpose(type: 'numeric', property: 'battery')],
);
const _mystery = Z2mDevice(
  friendlyName: 'mystery_box',
  type: 'EndDevice',
  supported: false,
);

class _FakeDiagnostics extends ConnectDiagnostics {
  _FakeDiagnostics(this.reports, {this.hold});
  final List<DiagnosticsReport> reports;

  /// Keeps the check running until it completes.
  final Future<void>? hold;

  @override
  Future<DiagnosticsReport> run({
    required BrokerConfig config,
    required String password,
    String base = 'zigbee2mqtt',
  }) async {
    await hold;
    return reports.removeAt(0);
  }
}

DiagnosticsReport _ok() => const DiagnosticsReport(
  steps: [],
  connected: true,
  candidatesTried: 1,
  deviceNames: ['lamp'],
);

DiagnosticsReport _authFail() => const DiagnosticsReport(
  steps: [
    StepResult(
      step: DiagnosticStep.auth,
      status: StepStatus.fail,
      detailKey: 'diagAuthRejected',
    ),
  ],
  connected: false,
  candidatesTried: 1,
);

class _FakeStore implements SetupStore {
  @override
  Future<SetupResult> create({
    required String host,
    required int port,
    required MqttProtocol protocol,
    String? username,
    String? password,
    String base = 'zigbee2mqtt',
    String? dashboardName,
    int dashboardColor = 0,
    int dashboardIcon = 0,
    required List<ReviewRow> selected,
    List<ReviewRow> notSelected = const [],
    ConnectionTransport transport = ConnectionTransport.mqtt,
  }) async => SetupResult(
    connectionId: 'c1',
    dashboardId: 'd1',
    panelCount: selected.length,
  );
}

class _FakeFirstRun implements FirstRun {
  var demoStarted = 0;

  @override
  Future<String> startDemo() async {
    demoStarted++;
    return 'demo1';
  }

  @override
  Future<void> finish(String connectionId) async {}
}

class _RecordingSink implements AnalyticsSink {
  _RecordingSink(this.sent);
  final List<(String, Map<String, String>)> sent;

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));
}

/// Pumps the setup screen with a coordinator built on fakes.
Future<SetupCoordinator> _pump(
  WidgetTester tester, {
  List<DiagnosticsReport>? reports,
  Stream<ProbeResult> Function(String ip)? scan,
  ScanRunFactory? run,
  Z2mFetchResult fetch = const Z2mFetchResult(detected: true, devices: [_lamp]),
  Z2mFetchResult Function(String base)? fetchFor,
  Locale? locale,
  _FakeFirstRun? firstRun,
  List<Override> extra = const [],
  AddressChecker? checkAddress,
  bool vpn = false,
  NoNetwork? noNetwork,
  _FakeReminder? reminder,
  Z2mBrokerLookup? askZ2m,
  HubIdentifier? identifyHub,
  Future<void> Function(SetupResult)? onCreated,
  Future<void>? holdDiagnostics,
}) async {
  // The setup screens are lists that grew in 2.5 (progress, the platform
  // question); a tall view keeps every action built and tappable.
  tester.view.physicalSize = const Size(1200, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final coordinator = SetupCoordinator(
    scan:
        run ??
        (ip, hubs) => ScanRun(
          events:
              (scan ??
                      (ip) => Stream.fromIterable([
                        const ProbeResult(host: '192.168.1.10', port: 1883),
                      ]))(ip)
                  .map(BrokerFound.new),
          addHub: (_) {},
        ),
    deviceIp: () async => noNetwork == null ? '192.168.1.5' : null,
    noNetwork: () async => noNetwork ?? NoNetwork.unknown,
    diagnostics: _FakeDiagnostics(reports ?? [_ok()], hold: holdDiagnostics),
    fetchDevices: (config, password, base) async =>
        fetchFor?.call(base) ?? fetch,
    creator: _FakeStore(),
    checkAddress: checkAddress,
    networkFacts: () async => (kind: 'wifi', vpn: vpn),
    askZ2m: askZ2m,
    identifyHub: identifyHub,
    onCreated: onCreated,
    probeBroker: askZ2m == null ? null : (host, port) async => null,
  );
  addTearDown(coordinator.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        setupCoordinatorProvider.overrideWith((ref) {
          ref.onDispose(() {}); // test owns the lifecycle
          return coordinator;
        }),
        firstRunProvider.overrideWithValue(firstRun ?? _FakeFirstRun()),
        setupReminderProvider.overrideWithValue(reminder ?? _FakeReminder()),
        // Finishing setup stamps setup_completed_at (3.4.8).
        sharedPreferencesProvider.overrideWithValue(_prefs),
        ...extra,
      ],
      child: MaterialApp.router(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          initialLocation: '/setup',
          routes: [
            GoRoute(path: '/setup', builder: (_, __) => const SetupScreen()),
            GoRoute(
              path: '/setup/manual',
              builder: (_, state) => Text(
                state.uri.hasQuery
                    ? 'manual entry ${state.uri.query}'
                    : 'manual entry',
              ),
            ),
            GoRoute(
              path: '/setup/home-assistant',
              builder: (_, state) => Text(
                state.uri.hasQuery
                    ? 'home assistant ${state.uri.query}'
                    : 'home assistant',
              ),
            ),
            // 3.4: "Nothing yet", what to get.
            GoRoute(
              path: '/setup/no-hub',
              builder: (_, state) => Text('no hub ${state.uri.query}'),
            ),
            GoRoute(
              path: '/connections/:id/dashboards',
              builder: (_, state) =>
                  Text('dashboards of ${state.pathParameters['id']}'),
            ),
            GoRoute(
              path: '/connections/:id/pair',
              builder: (_, state) => Text(
                'pairing on ${state.pathParameters['id']} ${state.uri.query}',
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
  return coordinator;
}

/// Moves the guide on an empty result (3.3.2) to [rung] with "That didn't
/// help".
Future<void> _guideTo(WidgetTester tester, String rung) async {
  for (var i = 0; i < 12; i++) {
    if (find.byKey(ValueKey('setup-guide-$rung')).evaluate().isNotEmpty) return;
    final next = find.byKey(const Key('setup-guide-next'));
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pump();
  }
  fail('the guide never reached $rung');
}

late SharedPreferences _prefs;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });
  group('3.1.4: a way out of setup', () {
    // A scan still running, with one broker found to tap.
    Future<SetupCoordinator> found(
      WidgetTester tester, {
      Future<void>? hold,
    }) async {
      final scan = StreamController<ProbeResult>();
      addTearDown(scan.close);
      final coordinator = await _pump(
        tester,
        scan: (_) => scan.stream,
        holdDiagnostics: hold,
      );
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      scan.add(const ProbeResult(host: '192.168.1.10', port: 1883));
      await tester.pump();
      await tester.tap(find.text('Possible connection found'));
      await tester.pump();
      await tester.pump();
      return coordinator;
    }

    testWidgets('back in the middle of setup starts it over', (tester) async {
      final hold = Completer<void>();
      final coordinator = await found(tester, hold: hold.future);
      expect(coordinator.state, isA<SetupVerifying>());
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(coordinator.state, isA<SetupIdle>());
      expect(find.text('Find my setup'), findsOneWidget);
      hold.complete();
      await tester.pump();
    });
    testWidgets('a long check says so and can be cancelled', (tester) async {
      final hold = Completer<void>();
      final coordinator = await found(tester, hold: hold.future);
      expect(coordinator.state, isA<SetupVerifying>());
      expect(find.textContaining('up to 30 seconds'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      expect(find.textContaining('up to 30 seconds'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(find.text('Find my setup'), findsOneWidget);
      hold.complete();
      await tester.pump();
      await tester.pump();
      expect(coordinator.state, isA<SetupIdle>());
    });
  });

  group('3.1.6: the device list keeps people', () {
    late List<(String, Map<String, String>)> sent;

    Future<SetupCoordinator> onList(WidgetTester tester) async {
      sent = [];
      final scan = StreamController<ProbeResult>();
      addTearDown(scan.close);
      final coordinator = await _pump(
        tester,
        scan: (_) => scan.stream,
        extra: [
          analyticsProvider.overrideWithValue(
            Analytics(_RecordingSink(sent), enabled: true),
          ),
        ],
      );
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      scan.add(const ProbeResult(host: '192.168.1.10', port: 1883));
      await tester.pump();
      await tester.tap(find.text('Possible connection found'));
      await tester.pump();
      await tester.pump();
      expect(coordinator.state, isA<SetupReview>());
      return coordinator;
    }

    List<String?> answers() => [
      for (final (name, props) in sent)
        if (name == 'setup_step' && props['step'] == 'review_back')
          props['result'],
    ];

    testWidgets('it says it is the last step', (tester) async {
      await onList(tester);
      expect(find.byKey(const Key('setup-review-last-step')), findsOneWidget);
      expect(find.textContaining('Last step'), findsOneWidget);
    });

    testWidgets('back asks; Create finishes setup', (tester) async {
      final coordinator = await onList(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Create your dashboard?'), findsOneWidget);
      expect(coordinator.state, isA<SetupReview>(), reason: 'nothing lost yet');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Create dashboard with 1'),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(answers(), ['create']);
      expect(find.text('dashboards of c1'), findsOneWidget);
    });

    testWidgets('back asks; Start over goes back to the start', (tester) async {
      final coordinator = await onList(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start over'));
      await tester.pumpAndSettle();
      expect(coordinator.state, isA<SetupIdle>());
      expect(find.text('Find my setup'), findsOneWidget);
      expect(answers(), ['start_over']);
    });

    testWidgets('dismissing the question stays on the list', (tester) async {
      final coordinator = await onList(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Create your dashboard?'), findsNothing);
      expect(coordinator.state, isA<SetupReview>());
      expect(answers(), ['stay']);
    });
  });

  testWidgets('welcome offers Find my setup and manual entry', (tester) async {
    await _pump(tester);
    expect(find.text('Find my setup'), findsOneWidget);
    expect(find.text('Enter broker details (advanced)'), findsOneWidget);
  });

  testWidgets('scanning shows progressive candidates; tapping one verifies', (
    tester,
  ) async {
    final controller = StreamController<ProbeResult>();
    addTearDown(controller.close);
    final coordinator = await _pump(tester, scan: (_) => controller.stream);

    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    expect(find.text('Looking for a connection…'), findsOneWidget);

    controller.add(const ProbeResult(host: '192.168.1.10', port: 1883));
    await tester.pump();
    expect(find.text('Possible connection found'), findsOneWidget);
    expect(find.textContaining('192.168.1.10:1883'), findsOneWidget);

    await tester.tap(find.text('Possible connection found'));
    await tester.pump();
    await tester.pump();
    expect(coordinator.state, isA<SetupReview>());
  });

  // 2.5: the platform question during the scan, and a hub-aware empty result.
  testWidgets('the platform chips reach the coordinator while scanning', (
    tester,
  ) async {
    final controller = StreamController<ScanEvent>();
    addTearDown(controller.close);
    final added = <HubKind>[];
    final coordinator = await _pump(
      tester,
      run: (_, __) => ScanRun(events: controller.stream, addHub: added.add),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();

    expect(
      find.text('While we look: where does Zigbee2MQTT run?'),
      findsOneWidget,
    );
    controller.add(const ScanProgress(400, 1526));
    await tester.pump();
    expect(find.text('Checked 400 of 1526 addresses'), findsOneWidget);

    await tester.tap(find.text('SMHUB'));
    await tester.pump();
    expect(coordinator.platform, SetupPlatform.smlight);
    expect(added, [HubKind.smlight]);
    expect(find.text('Looking for your SMHUB…'), findsOneWidget);

    controller.add(
      const HubSeen(
        HubFound(kind: HubKind.homeAssistant, host: '192.168.1.20', port: 8123),
      ),
    );
    await tester.pump();
    expect(find.text('Found Home Assistant at 192.168.1.20'), findsOneWidget);
  });

  testWidgets('a hub without a broker: the specific fix and a filled-in form', (
    tester,
  ) async {
    const ha = HubFound(
      kind: HubKind.homeAssistant,
      host: '192.168.1.20',
      port: 8123,
    );
    await _pump(
      tester,
      run: (_, __) => ScanRun(
        events: Stream.fromIterable(const [HubSeen(ha)]),
        addHub: (_) {},
      ),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Found Home Assistant, but no MQTT broker'),
      findsOneWidget,
    );
    // 3.2.6: Home Assistant 2026.2 calls add-ons Apps.
    expect(
      find.textContaining('Settings › Apps, install and start the Mosquitto'),
      findsOneWidget,
    );
    expect(find.textContaining('add-on'), findsNothing);
    // Home Assistant Container has no Apps: its broker is typed by hand.
    expect(find.textContaining('Home Assistant Container'), findsOneWidget);
    expect(find.byKey(const Key('setup-ha-docker-manual')), findsOneWidget);
    // 2.6.6: ZHA users are told why, and the demo is a button.
    expect(find.textContaining('(ZHA)'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Try demo'), findsOneWidget);
    // Only Home Assistant's guide; no platform question any more.
    expect(find.textContaining('SMLIGHT'), findsNothing);
    // Nothing answers on 1883, so Try again leads, not Connect to.
    // 3.1.2: Home Assistant's sign-in leads; Try again follows.
    expect(
      find.widgetWithText(FilledButton, 'Connect through Home Assistant'),
      findsOneWidget,
    );
    // 3.3.2: one step at a time; Try again waits on the help step.
    expect(find.byKey(const Key('setup-guide-next')), findsOneWidget);
    expect(
      find.widgetWithText(TextButton, 'Connect to 192.168.1.20'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Connect to 192.168.1.20'));
    await tester.tap(find.text('Connect to 192.168.1.20'));
    await tester.pumpAndSettle();
    expect(
      find.text('manual entry host=192.168.1.20&port=1883'),
      findsOneWidget,
    );
  });

  testWidgets('no candidates with an answer: that platform only', (
    tester,
  ) async {
    // 3.2: the platform is the welcome's question, answered before the scan.
    final coordinator = await _pump(tester, scan: (_) => const Stream.empty());
    await tester.tap(find.byKey(const Key('ask-z2m')));
    await tester.pump();
    await tester.pump();
    expect(find.text('No connection found'), findsOneWidget);
    expect(coordinator.platform, SetupPlatform.piOrDocker);
    // 3.3.2: whether it runs comes first; the address step says what to
    // check and links that platform's guide only.
    expect(find.text('Is Zigbee2MQTT running?'), findsOneWidget);
    await _guideTo(tester, 'address');
    expect(
      find.textContaining('No MQTT broker found on this network'),
      findsOneWidget,
    );
    expect(find.textContaining('Raspberry Pi / Linux: check'), findsOneWidget);
    expect(find.textContaining('SMLIGHT / SMHUB: open'), findsNothing);
  });

  // 2.6.2: the address check. The scanner guesses subnets; the user knows
  // the address, so the empty result asks for it.
  testWidgets('the empty result asks for the address, by platform', (
    tester,
  ) async {
    await _pump(tester, scan: (_) => const Stream.empty());
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await _guideTo(tester, 'address');
    expect(
      find.text(
        'What is the address of your hub, or of the machine running Zigbee2MQTT?',
      ),
      findsOneWidget,
    );
    expect(find.text('Check this address'), findsOneWidget);
    expect(find.byKey(const Key('setup-smhub-address-hint')), findsNothing);
  });

  testWidgets('an SMLIGHT empty result says where the hub shows its address', (
    tester,
  ) async {
    final controller = StreamController<ScanEvent>();
    await _pump(
      tester,
      run: (_, __) => ScanRun(events: controller.stream, addHub: (_) {}),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.tap(find.text('SMHUB'));
    await tester.pump();
    // Not awaited: its future waits on the listener, under the fake clock.
    unawaited(controller.close());
    await tester.pump();
    await tester.pump();

    expect(find.text("What is your SMLIGHT hub's address?"), findsOneWidget);
    expect(find.byKey(const Key('setup-smhub-address-hint')), findsOneWidget);
    expect(
      find.textContaining('the Network box shows the address next to IPv4'),
      findsOneWidget,
    );
    expect(find.textContaining('An SLZB-06, MR or UltimaX'), findsOneWidget);
  });

  testWidgets('a broker at the typed address goes on to the devices', (
    tester,
  ) async {
    final asked = <String>[];
    final coordinator = await _pump(
      tester,
      scan: (_) => const Stream.empty(),
      checkAddress: (host, port) async {
        asked.add(host);
        return const AddressCheckResult(
          AddressOutcome.broker,
          broker: ProbeResult(host: '192.168.1.20', port: 1883),
        );
      },
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await _guideTo(tester, 'address');
    await tester.enterText(find.byType(TextField), 'homeassistant.local');
    await tester.pump();
    await tester.tap(find.text('Check this address'));
    // Check, verify, fetch: a few turns of the event loop.
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(asked, ['homeassistant.local']);
    expect(coordinator.state, isA<SetupReview>());
    expect(find.text('Create dashboard with 1'), findsOneWidget);
  });

  testWidgets('nothing at the typed address is said on the field', (
    tester,
  ) async {
    await _pump(
      tester,
      scan: (_) => const Stream.empty(),
      checkAddress: (host, port) async =>
          const AddressCheckResult(AddressOutcome.notResolved),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await _guideTo(tester, 'address');
    await tester.enterText(find.byType(TextField), 'homeassistant.local');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump();
    expect(
      find.textContaining('homeassistant.local could not be looked up'),
      findsOneWidget,
    );
    // The field is still there.
    expect(find.text('Check this address'), findsOneWidget);
  });

  testWidgets('a hub page at the typed address: the hub result', (
    tester,
  ) async {
    await _pump(
      tester,
      scan: (_) => const Stream.empty(),
      checkAddress: (host, port) async => const AddressCheckResult(
        AddressOutcome.hub,
        hub: HubFound(
          kind: HubKind.homeAssistant,
          host: '192.168.1.20',
          port: 8123,
        ),
      ),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await _guideTo(tester, 'address');
    await tester.enterText(find.byType(TextField), '192.168.1.20');
    await tester.pump();
    await tester.tap(find.text('Check this address'));
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Found Home Assistant, but no MQTT broker'),
      findsOneWidget,
    );
    expect(find.text('Connect to 192.168.1.20'), findsOneWidget);
    expect(find.text('Check this address'), findsNothing);
  });

  // 3.3.2: the empty result is a guide: one step at a time, "That didn't
  // help" to move on, Back to return, and help as the last step.
  testWidgets('the empty result guides one step at a time to help', (
    tester,
  ) async {
    final sent = <(String, Map<String, String>)>[];
    await _pump(
      tester,
      scan: (_) => const Stream.empty(),
      extra: [
        analyticsProvider.overrideWithValue(
          Analytics(_RecordingSink(sent), enabled: true),
        ),
      ],
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    // No answer yet: what they open to add a device comes first.
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-guide-which')), findsOneWidget);
    expect(find.byKey(const Key('setup-guide-back')), findsNothing);

    await tester.tap(find.byKey(const Key('setup-guide-next')));
    await tester.pump();
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('Check this address'), findsOneWidget);

    await tester.tap(find.byKey(const Key('setup-guide-back')));
    await tester.pump();
    expect(find.byKey(const ValueKey('setup-guide-which')), findsOneWidget);

    await tester.tap(find.byKey(const Key('setup-guide-skip')));
    await tester.pump();
    await tester.pump();
    // The last step is help, and it can't be skipped past.
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(find.byKey(const Key('setup-ai-help')), findsOneWidget);
    expect(find.byType(GetHelpLink), findsOneWidget);
    expect(find.byKey(const Key('setup-guide-next')), findsNothing);
    expect(find.byKey(const Key('setup-guide-skip')), findsNothing);
    final guide = [
      for (final (name, props) in sent)
        if (name == 'setup_step' && props['step'] == 'guide')
          '${props['choice']}:${props['result']}',
    ];
    expect(guide, ['which:next', 'which:next', 'help:reached']);
  });

  testWidgets('not sure: the answer leads to that way in', (tester) async {
    final coordinator = await _pump(tester, scan: (_) => const Stream.empty());
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('setup-guide-which-ha')));
    await tester.pump();
    expect(coordinator.platform, SetupPlatform.homeAssistant);
    expect(
      find.byKey(const ValueKey('setup-guide-homeAssistant')),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(FilledButton, 'Connect through Home Assistant'),
      findsOneWidget,
    );
  });

  testWidgets('nothing yet: what to get, the guides and the demo', (
    tester,
  ) async {
    await _pump(tester, scan: (_) => const Stream.empty());
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(const Key('setup-guide-which-nothing')));
    await tester.pump();
    expect(find.byKey(const ValueKey('setup-guide-notYet')), findsOneWidget);
    expect(find.text('What you need'), findsOneWidget);
    expect(find.textContaining('SMLIGHT / SMHUB: open'), findsOneWidget);
    // 3.4: what to get is a screen in the app, opened from the guide.
    await tester.tap(find.text('What you need'));
    await tester.pumpAndSettle();
    expect(find.text('no hub from=guide'), findsOneWidget);
  });

  // 3.4: the fourth answer on the first screen keeps people without a hub
  // in the app.
  testWidgets('nothing yet on the first screen opens what to get', (
    tester,
  ) async {
    await _pump(tester, scan: (_) => const Stream.empty());
    expect(find.text('Try the demo home'), findsNothing);
    expect(find.text('Which hub to get'), findsNothing);
    await tester.tap(find.byKey(const Key('ask-nothing')));
    await tester.pumpAndSettle();
    expect(find.text('no hub from=welcome'), findsOneWidget);
  });

  // 2.6.7: a VPN hides the home network from the scan; say so on the
  // empty result, and only then.
  testWidgets('the empty result names a VPN when one is on', (tester) async {
    await _pump(tester, scan: (_) => const Stream.empty(), vpn: true);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('A VPN is on'), findsOneWidget);
  });

  testWidgets('no VPN, no VPN note', (tester) async {
    await _pump(tester, scan: (_) => const Stream.empty());
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('A VPN is on'), findsNothing);
  });

  // 2.8.1: almost nothing answered on the network: a guest Wi-Fi or a
  // router keeping devices apart. Said only then.
  for (final (alive, shown) in [(3, true), (40, false)]) {
    testWidgets(
      '$alive devices answered: isolation hint ${shown ? 'shown' : 'not shown'}',
      (tester) async {
        await _pump(
          tester,
          run: (_, _) => ScanRun(
            events: Stream.fromIterable([
              ScanTriedEvent(
                widened: true,
                hostsTried: 1018,
                aliveHosts: alive,
              ),
            ]),
            addHub: (_) {},
          ),
        );
        await tester.tap(find.text('Find my setup'));
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(
          find.textContaining('guest network'),
          shown ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  // 2.9.6: the empty result with no hub found offers three ways out.
  group('the empty result\'s choices', () {
    testWidgets('a hub found: no choices', (tester) async {
      await _pump(
        tester,
        run: (_, _) => ScanRun(
          events: Stream.fromIterable(const [
            HubSeen(
              HubFound(
                kind: HubKind.homeAssistant,
                host: '192.168.1.20',
                port: 8123,
              ),
            ),
          ]),
          addHub: (_) {},
        ),
      );
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(
        find.text('Found Home Assistant, but no MQTT broker'),
        findsOneWidget,
      );
      expect(find.text('Which of these fits you?'), findsNothing);
    });
  });

  // 3.2.8: the welcome already says what runs their Zigbee; the empty
  // result asks whether it is set up yet.
  group('is Zigbee2MQTT running', () {
    late List<(String, Map<String, String>)> sent;
    late List<Override> analytics;
    setUp(() {
      sent = [];
      analytics = [
        analyticsProvider.overrideWithValue(
          Analytics(_RecordingSink(sent), enabled: true),
        ),
      ];
    });
    List<Map<String, String>> answers() => [
      for (final (name, props) in sent)
        if (name == 'setup_step' && props['step'] == 'z2m_running') props,
    ];
    Future<void> emptyAfterPi(WidgetTester tester) async {
      await _pump(tester, scan: (_) => const Stream.empty(), extra: analytics);
      await tester.tap(find.byKey(const Key('ask-z2m')));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('yes goes on to Zigbee2MQTT\'s page', (tester) async {
      await emptyAfterPi(tester);
      expect(find.text('Is Zigbee2MQTT running?'), findsOneWidget);
      // Not sure is answered on the step itself.
      expect(find.textContaining('tap "Yes, it runs" below'), findsOneWidget);
      await tester.tap(find.byKey(const Key('setup-guide-running-yes')));
      await tester.pump();
      expect(find.byKey(const ValueKey('setup-guide-z2mPage')), findsOneWidget);
      expect(find.byKey(const Key('setup-guide-action')), findsOneWidget);
      expect(answers(), [containsPair('choice', 'yes')]);
      expect(answers().single['platform'], 'pi_or_docker');
    });

    testWidgets('not yet points to what to get and the demo', (tester) async {
      await emptyAfterPi(tester);
      await tester.tap(find.byKey(const Key('setup-guide-running-not-yet')));
      await tester.pump();
      final step = find.byKey(const ValueKey('setup-guide-notYet'));
      expect(
        find.descendant(of: step, matching: find.text('What you need')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: step, matching: find.text('Try demo')),
        findsOneWidget,
      );
      expect(answers().single['choice'], 'not_yet');
    });

    testWidgets('a hub found: no question', (tester) async {
      await _pump(
        tester,
        run: (_, _) => ScanRun(
          events: Stream.fromIterable(const [
            HubSeen(
              HubFound(
                kind: HubKind.zigbee2mqtt,
                host: '192.168.1.20',
                port: 8080,
              ),
            ),
          ]),
          addHub: (_) {},
        ),
      );
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('setup-guide-running')), findsNothing);
    });
  });

  // 2.6.6: every address-field user tapped Check on an empty field first, so
  // Check waits for text, like the login button waits for a username.
  testWidgets('Check is disabled until an address is typed', (tester) async {
    await _pump(tester, scan: (_) => const Stream.empty());
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await _guideTo(tester, 'address');
    FilledButton check() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Check this address'),
    );
    expect(check().onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, '   ');
    await tester.pump();
    expect(check().onPressed, isNull, reason: 'spaces are not an address');
    await tester.enterText(find.byType(TextField).first, 'homeassistant.local');
    await tester.pump();
    expect(check().onPressed, isNotNull);
  });

  // 2.6.4: Enter login waits for a username; the broker refused anonymous
  // access, so an empty one would only show the prompt again.
  testWidgets('the login prompt waits for a username', (tester) async {
    await _pump(
      tester,
      scan: (_) => Stream.value(
        const ProbeResult(host: '192.168.1.10', port: 1883, needsAuth: true),
      ),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Username (optional)'), findsNothing);
    final button = find.widgetWithText(FilledButton, 'Enter login');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Username'), 'mqtt');
    await tester.pump();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  // 2.8.1: people left the login step without typing. It says where the
  // login goes, links the policy and offers the demo.
  testWidgets('the login prompt says the login stays on the phone', (
    tester,
  ) async {
    await _pump(
      tester,
      scan: (_) => Stream.value(
        const ProbeResult(host: '192.168.1.10', port: 1883, needsAuth: true),
      ),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('stays on this phone'), findsOneWidget);
    expect(find.text('What ZigDash keeps'), findsOneWidget);
    expect(find.text('Try the demo first'), findsOneWidget);
  });

  testWidgets('no candidates shows tailored guidance and actions', (
    tester,
  ) async {
    await _pump(tester, scan: (_) => const Stream.empty());
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();

    expect(find.text('No connection found'), findsOneWidget);
    expect(
      find.text('What do you open to add a Zigbee device?'),
      findsOneWidget,
    );
    expect(find.textContaining('Home Assistant'), findsWidgets);
    expect(find.textContaining('SMLIGHT'), findsWidgets);
    expect(find.text('Skip to help'), findsOneWidget);
    expect(find.text('Enter broker details (advanced)'), findsOneWidget);
  });

  // 3.3.2: no login at hand: how to make one, for where the broker runs.
  group('the login guide', () {
    late List<(String, Map<String, String>)> sent;
    late int scans;
    setUp(() {
      sent = [];
      scans = 0;
    });
    Future<SetupCoordinator> atLogin(
      WidgetTester tester, {
      SetupPlatform? platform,
    }) async {
      final coordinator = await _pump(
        tester,
        scan: (_) {
          scans++;
          return Stream.value(
            const ProbeResult(
              host: '192.168.1.10',
              port: 1883,
              needsAuth: true,
            ),
          );
        },
        extra: [
          analyticsProvider.overrideWithValue(
            Analytics(_RecordingSink(sent), enabled: true),
          ),
        ],
      );
      if (platform != null) coordinator.setPlatform(platform);
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      return coordinator;
    }

    Future<void> open(WidgetTester tester) async {
      final title = find.text('No MQTT login? Make one');
      await tester.ensureVisible(title);
      await tester.tap(title);
      await tester.pumpAndSettle();
    }

    testWidgets('Home Assistant: make a user, its username not its name', (
      tester,
    ) async {
      await atLogin(tester, platform: SetupPlatform.homeAssistant);
      expect(find.byKey(const Key('setup-login-guide')), findsOneWidget);
      // Closed until asked for.
      expect(find.textContaining('turn on Advanced mode'), findsNothing);
      await open(tester);
      expect(find.textContaining('turn on Advanced mode'), findsOneWidget);
      expect(find.textContaining('not the display name'), findsOneWidget);
      expect(find.byType(SegmentedButton<SetupPlatform>), findsNothing);
      expect(
        sent.where((e) => e.$2['step'] == 'guide').map((e) => e.$2['choice']),
        ['login'],
      );
    });

    testWidgets('no answer: pick where the broker runs', (tester) async {
      await atLogin(tester);
      await open(tester);
      await tester.tap(find.text('Raspberry Pi or Docker').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('mosquitto_passwd /etc/mosquitto/passwd'),
        findsOneWidget,
      );
      expect(find.textContaining('docker exec -it mosquitto'), findsOneWidget);
    });

    testWidgets('SMLIGHT: Allow Anonymous, then try without a login', (
      tester,
    ) async {
      await atLogin(tester, platform: SetupPlatform.smlight);
      await open(tester);
      expect(scans, 1);
      final retry = find.byKey(const Key('setup-login-anonymous'));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pump();
      await tester.pump();
      expect(scans, 2, reason: 'looked again, with no login');
    });
  });

  testWidgets('anonymous rejection prompts for credentials, preserving host', (
    tester,
  ) async {
    await _pump(tester, reports: [_authFail(), _ok()]);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    // The single broker found is verified without a tap.
    await tester.pump();
    await tester.pump();

    expect(find.text('This broker needs a login'), findsOneWidget);
    expect(find.textContaining('192.168.1.10'), findsOneWidget);
    // No platform answer: which login it is, and where each platform keeps it.
    expect(find.textContaining('not the password of your hub'), findsOneWidget);
    expect(find.textContaining('Home Assistant: use a'), findsOneWidget);
    expect(
      find.textContaining('Raspberry Pi or Docker: the user'),
      findsOneWidget,
    );
    expect(find.textContaining('SMLIGHT: the login'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Username').first,
      'user',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password (optional)').first,
      'secret',
    );
    await tester.tap(find.text('Enter login'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Your devices'), findsNothing); // subtitle, not title
    expect(find.textContaining('1 device found.'), findsOneWidget);
  });

  testWidgets('the login prompt names only the platform the user chose', (
    tester,
  ) async {
    final coordinator = await _pump(tester, reports: [_authFail(), _ok()]);
    coordinator.setPlatform(SetupPlatform.homeAssistant);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('This broker needs a login'), findsOneWidget);
    expect(find.textContaining('not the password of your hub'), findsOneWidget);
    expect(find.textContaining('Home Assistant: use a'), findsOneWidget);
    expect(find.textContaining('Raspberry Pi or Docker'), findsNothing);
    expect(find.textContaining('SMLIGHT: the login'), findsNothing);
  });

  testWidgets('Home Assistant users are offered its sign-in (3.1.2)', (
    tester,
  ) async {
    final controller = StreamController<ScanEvent>();
    addTearDown(controller.close);
    await _pump(
      tester,
      run: (_, __) => ScanRun(events: controller.stream, addHub: (_) {}),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    expect(find.byKey(const Key('setup-ha-shortcut')), findsNothing);

    await tester.tap(find.text('Home Assistant').first);
    await tester.pump();
    expect(find.byKey(const Key('setup-ha-shortcut')), findsOneWidget);
    expect(find.text('Connect through Home Assistant'), findsOneWidget);
  });

  // 3.12: 12 of 27 logins in two weeks were "Zigbee2MQTT" answers on a
  // machine that also serves Home Assistant, with no way to its sign-in.
  testWidgets('Home Assistant on the broker machine: its sign-in, whatever was picked', (tester) async {
    final coordinator = await _pump(
      tester,
      reports: [_authFail()],
      identifyHub: (_) async => HubKind.homeAssistant,
    );
    coordinator.setPlatform(SetupPlatform.piOrDocker);
    await coordinator.selectCandidate(
      const SetupCandidate(
        host: '192.168.1.10',
        port: 1883,
        protocol: MqttProtocol.tcp,
        needsAuth: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('This broker needs a login'), findsOneWidget);
    expect(find.byKey(const Key('setup-ha-shortcut')), findsOneWidget);
  });

  testWidgets('connected with no devices: saves the home and opens pairing on it', (tester) async {
    final hold = Completer<void>();
    final coordinator = await _pump(
      tester,
      fetch: const Z2mFetchResult(detected: true, devices: []),
      onCreated: (_) => hold.future,
    );
    await coordinator.selectCandidate(
      const SetupCandidate(host: '192.168.1.10', port: 1883, protocol: MqttProtocol.tcp),
    );
    await tester.pumpAndSettle();
    expect(find.text('Connected — no devices found yet'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);
    await tester.tap(find.byKey(const Key('setup-failed-pair')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    // Not the list to choose from: there is nothing in it.
    expect(find.text('Saving…'), findsOneWidget);
    expect(find.text('Create an empty dashboard'), findsNothing);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('pairing on c1 '), findsOneWidget);
    // The new home is under it.
    Navigator.of(tester.element(find.textContaining('pairing on c1 '))).pop();
    await tester.pumpAndSettle();
    expect(find.text('dashboards of c1'), findsOneWidget);
  });

  testWidgets("a page that didn't answer: its address opens again, to correct", (tester) async {
    final coordinator = await _pump(
      tester,
      fetch: const Z2mFetchResult(detected: false, devices: [], noConnection: true),
    );
    await coordinator.adoptZ2mPage(host: '192.168.1.20', port: 8088);
    await tester.pumpAndSettle();
    expect(find.text("Zigbee2MQTT's page didn't answer"), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '192.168.1.20:8088'), findsOneWidget);
    FilledButton connect() => tester.widget(find.widgetWithText(FilledButton, 'Connect'));
    await tester.enterText(find.byType(TextField), ' ');
    await tester.pump();
    expect(connect().onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'https://z2m.example.com');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
    await tester.pumpAndSettle();
    final c = (coordinator.state as SetupFailed).candidate!;
    expect((c.host, c.port, c.protocol), ('z2m.example.com', 443, MqttProtocol.wss));
  });

  test('a page address, as a browser means it', () {
    Object? of(String text) {
      final a = z2mPageAddress(text);
      return a == null ? null : (a.host, a.port, a.secure, a.maybe80);
    }

    expect(of('192.168.1.20'), ('192.168.1.20', 8080, false, false));
    expect(of('192.168.1.20:8088/#/devices'), ('192.168.1.20', 8088, false, false));
    expect(of('192.168.1.20:80'), ('192.168.1.20', 80, false, false));
    expect(of('http://192.168.1.20:80/'), ('192.168.1.20', 80, false, false));
    expect(of('http://z2m.lan/'), ('z2m.lan', 8080, false, true));
    expect(of('https://z2m.lan/#/'), ('z2m.lan', 443, true, false));
    expect(of('https://z2m.lan:443'), ('z2m.lan', 443, true, false));
    expect(of('https://z2m.lan:8443'), ('z2m.lan', 8443, true, false));
    expect(of('z2m.lan:443'), ('z2m.lan', 443, true, false));
    expect(of('mqtt://z2m.lan'), isNull);
    expect(of(''), isNull);
  });

  // 3.4.1: no answer given, so the help follows what the broker's machine
  // is; an answer the user gave still wins.
  test('the login help follows the broker machine when nobody said', () {
    const hub = SetupCandidate(
      host: '192.168.1.10',
      port: 1883,
      protocol: MqttProtocol.tcp,
    );
    expect(
      loginPlatform(
        const SetupNeedsAuth(hub, brokerHost: HubKind.homeAssistant),
      ),
      SetupPlatform.homeAssistant,
    );
    expect(
      loginPlatform(
        const SetupNeedsAuth(
          hub,
          platform: SetupPlatform.notSure,
          brokerHost: HubKind.smlight,
        ),
      ),
      SetupPlatform.smlight,
    );
    expect(
      loginPlatform(
        const SetupNeedsAuth(
          hub,
          platform: SetupPlatform.piOrDocker,
          brokerHost: HubKind.homeAssistant,
        ),
      ),
      SetupPlatform.piOrDocker,
    );
    expect(
      loginPlatform(
        const SetupNeedsAuth(hub, brokerHost: HubKind.zigbee2mqtt),
      ),
      isNull,
    );
  });

  testWidgets(
    'a ZHA answer is counted and says ZigDash cannot see ZHA (3.1.3)',
    (tester) async {
      final sent = <(String, Map<String, String>)>[];
      final controller = StreamController<ScanEvent>();
      addTearDown(controller.close);
      await _pump(
        tester,
        run: (_, __) => ScanRun(events: controller.stream, addHub: (_) {}),
        extra: [
          analyticsProvider.overrideWithValue(
            Analytics(_RecordingSink(sent), enabled: true),
          ),
        ],
      );
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      expect(find.byKey(const Key('setup-zha-note')), findsNothing);

      await tester.tap(find.text('ZHA, no Zigbee2MQTT'));
      await tester.pump();
      expect(find.byKey(const Key('setup-zha-note')), findsOneWidget);
      expect(find.textContaining("can't see devices in ZHA"), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('setup-zha-note')),
          matching: find.text('Try demo'),
        ),
        findsOneWidget,
      );
      expect(
        [
          for (final (name, props) in sent)
            if (name == 'setup_step' && props['step'] == 'platform_chosen')
              props['platform'],
        ],
        ['zha'],
      );
    },
  );

  testWidgets('the login prompt offers Home Assistant sign-in to its users', (
    tester,
  ) async {
    final coordinator = await _pump(tester, reports: [_authFail(), _ok()]);
    coordinator.setPlatform(SetupPlatform.homeAssistant);
    await tester.tap(find.text('Find my setup'));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(find.text('This broker needs a login'), findsOneWidget);
    expect(find.byKey(const Key('setup-ha-shortcut')), findsOneWidget);
  });

  testWidgets('rejected credentials show the rejected explanation', (
    tester,
  ) async {
    await _pump(tester, reports: [_authFail(), _authFail(), _ok()]);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    // The single broker found is verified without a tap.
    await tester.pump();
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, 'Username').first,
      'user',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password (optional)').first,
      'wrong',
    );
    await tester.tap(find.text('Enter login'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('rejected'), findsWidgets);
  });

  testWidgets('a login the broker never answers says so, not "unknown"', (
    tester,
  ) async {
    const noAnswer = DiagnosticsReport(
      steps: [
        StepResult(
          step: DiagnosticStep.connack,
          status: StepStatus.fail,
          detailKey: 'diagLoginNoAnswer',
        ),
      ],
      connected: false,
      candidatesTried: 1,
    );
    await _pump(tester, reports: [_authFail(), noAnswer, _ok()]);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, 'Username').first,
      'user',
    );
    await tester.ensureVisible(find.text('Enter login'));
    await tester.pump();
    await tester.tap(find.text('Enter login'));
    await tester.pump();
    await tester.pump();

    expect(find.text("The broker didn't answer the login"), findsOneWidget);
    expect(
      find.textContaining('Mosquitto broker app checks logins'),
      findsOneWidget,
    );
    expect(find.text('Something went wrong'), findsNothing);

    // Try again re-checks the same login.
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('1 device found.'), findsOneWidget);
  });

  // 3.8.5: an encrypted broker the phone can't use says so, and the form
  // opens on the same address with port 1883.
  for (final (key, title) in const [
    ('diagTlsUntrusted', "Your phone doesn't trust this broker's certificate"),
    ('diagTlsFailed', 'Encrypted connection failed'),
  ]) {
    testWidgets('a TLS failure ($key): its message, Edit settings, Retry', (
      tester,
    ) async {
      final failed = DiagnosticsReport(
        steps: [
          StepResult(
            step: DiagnosticStep.connack,
            status: StepStatus.fail,
            detailKey: key,
          ),
        ],
        connected: false,
        candidatesTried: 1,
      );
      final sent = <(String, Map<String, String>)>[];
      final coordinator = await _pump(
        tester,
        scan: (_) => Stream.fromIterable([
          const ProbeResult(host: '192.168.1.10', port: 8883),
        ]),
        reports: [failed, failed],
        extra: [
          analyticsProvider.overrideWithValue(
            Analytics(_RecordingSink(sent), enabled: true),
          ),
        ],
      );
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text(title), findsOneWidget);
      expect(
        find.textContaining(
          key == 'diagTlsUntrusted'
              ? 'self-signed, expired, or made for another name'
              : 'client certificate',
        ),
        findsOneWidget,
      );
      expect(find.text('Something went wrong'), findsNothing);
      expect(
        find.widgetWithText(FilledButton, 'Edit settings'),
        findsOneWidget,
      );
      // Retry stays, second.
      await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Retry'));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
      await tester.pump();
      await tester.pump();
      expect(coordinator.state, isA<SetupFailed>());

      await tester.ensureVisible(find.text('Edit settings'));
      await tester.tap(find.text('Edit settings'));
      await tester.pumpAndSettle();
      expect(
        find.text('manual entry host=192.168.1.10&port=1883'),
        findsOneWidget,
      );
      // Counted apart from the other ways into the form.
      expect(
        sent.where((e) => e.$2['step'] == 'manual').map((e) => e.$2['from']),
        ['tls_edit'],
      );
      expect(
        sent.where((e) => e.$2['step'] == 'failed').first.$2['port'],
        '8883',
      );
    });
  }

  testWidgets('on mobile data: says so, opens Wi-Fi, no Try again', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('zigdash/app'),
      (call) async {
        calls.add(call.method);
        return true;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('zigdash/app'),
        null,
      ),
    );
    final c = await _pump(tester, noNetwork: NoNetwork.mobileData);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();

    expect(find.text("Your phone isn't on Wi-Fi"), findsOneWidget);
    expect(find.textContaining('mobile data'), findsOneWidget);
    expect(find.text('Waiting for Wi-Fi…'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Enter details manually'), findsOneWidget);

    await tester.tap(find.text('Open Wi-Fi settings'));
    await tester.pump();
    expect(calls, ['openWifiSettings']);

    // 3.1.9: Home Assistant by its remote address works on mobile data.
    final remote = find.text('Use Home Assistant? Sign in');
    await tester.ensureVisible(remote);
    await tester.tap(remote);
    await tester.pump();
    await tester.pump();
    expect(find.text('home assistant wifi=off'), findsOneWidget);
    await c.cancel();
  });

  testWidgets('no reason known: never claims mobile data', (tester) async {
    final c = await _pump(tester, noNetwork: NoNetwork.unknown);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();

    expect(find.text('No local network'), findsOneWidget);
    expect(find.textContaining('mobile data'), findsNothing);
    expect(find.text('Open Wi-Fi settings'), findsOneWidget);
    await c.cancel();
  });

  testWidgets('the unknown error has its own title and text', (tester) async {
    const odd = DiagnosticsReport(
      steps: [],
      connected: false,
      candidatesTried: 1,
    );
    await _pump(tester, reports: [odd]);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('An unexpected error occurred.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets(
    'review groups devices, preselects recommended, counts selection',
    (tester) async {
      await _pump(
        tester,
        fetch: const Z2mFetchResult(
          detected: true,
          devices: [_lamp, _batterySensor, _mystery],
        ),
      );
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      await tester.pump();
      // The single broker found is verified without a tap.
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('3 devices found'), findsOneWidget);
      expect(find.text('lamp'), findsOneWidget);
      expect(find.text('Other devices'), findsOneWidget);
      expect(find.text('Unsupported devices'), findsOneWidget);
      expect(find.text('Create dashboard with 1'), findsOneWidget);

      // Unsupported rows are not toggleable.
      await tester.tap(find.text('mystery_box'));
      await tester.pump();
      expect(find.text('Create dashboard with 1'), findsOneWidget);

      // Toggling the battery sensor adds it to the selection.
      await tester.tap(find.text('battery_sensor'));
      await tester.pump();
      expect(find.text('Create dashboard with 2'), findsOneWidget);
    },
  );

  // 2.10.4: Zigbee2MQTT names its broker by a name only its machine knows.
  testWidgets('a broker name the phone cannot use: card, manual entry with '
      'the port', (tester) async {
    await _pump(
      tester,
      run: (ip, hubs) => ScanRun(
        events: Stream.fromIterable([
          const HubSeen(
            HubFound(
              kind: HubKind.zigbee2mqtt,
              host: '192.168.1.30',
              port: 8080,
            ),
          ),
        ]),
        addHub: (_) {},
      ),
      askZ2m: (host, port) async => z2mBrokerSetting({
        'server': 'mqtt://mosquitto:1884',
      }, frontendHost: host),
    );
    await tester.tap(find.text('Find my setup'));
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(find.textContaining("a name your phone can't use"), findsOneWidget);
    // The name is wrapped in direction marks; match around it.
    expect(find.textContaining('is a name only Zigbee2MQTT'), findsOneWidget);
    expect(find.textContaining('with port 1884'), findsOneWidget);
    // The card's own button, not the general manual-entry one below it.
    final card = find
        .ancestor(
          of: find.textContaining('is a name only Zigbee2MQTT'),
          matching: find.byType(Column),
        )
        .first;
    await tester.tap(
      find.descendant(of: card, matching: find.text('Enter details manually')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('manual entry'), findsOneWidget);
    expect(find.textContaining('port=1884'), findsOneWidget);
  });

  // 3.8.1: signed in to Home Assistant, MQTT works, the Zigbee is in ZHA.
  group('3.8.1: Home Assistant without Zigbee2MQTT', () {
    Future<List<(String, Map<String, String>)>> fail(
      WidgetTester tester,
    ) async {
      final sent = <(String, Map<String, String>)>[];
      final coordinator = await _pump(
        tester,
        fetch: const Z2mFetchResult(detected: false, devices: []),
        extra: [
          analyticsProvider.overrideWithValue(
            Analytics(_RecordingSink(sent), enabled: true),
          ),
        ],
      );
      await coordinator.adoptHomeAssistant(
        address: Uri.parse('http://192.168.68.52:8123'),
        signIn: 'eyJ.long.lived',
      );
      await tester.pumpAndSettle();
      return sent;
    }

    testWidgets('ZHA found: Moving from ZHA, and from_zha on failed', (
      tester,
    ) async {
      await _prefs.setInt(
        zhaFoundAtKey,
        DateTime.now().millisecondsSinceEpoch,
      );
      final sent = await fail(tester);
      final failed = sent.singleWhere((e) => e.$2['step'] == 'failed').$2;
      expect(failed['error'], 'ha_no_zigbee2_mqtt');
      expect(failed['from_zha'], 'devices');
      await tester.tap(find.byKey(const Key('setup-failed-zha-move')));
      await tester.pumpAndSettle();
      final opened = sent.singleWhere((e) => e.$1 == 'zha_move').$2;
      expect(opened, {'step': 'opened', 'from': 'no_zigbee2_mqtt'});
    });

    testWidgets('no ZHA found: no button, no from_zha', (tester) async {
      final sent = await fail(tester);
      final failed = sent.singleWhere((e) => e.$2['step'] == 'failed').$2;
      expect(failed['error'], 'ha_no_zigbee2_mqtt');
      expect(failed.containsKey('from_zha'), isFalse);
      expect(find.byKey(const Key('setup-failed-zha-move')), findsNothing);
    });
  });

  // 2.10.2: a list with nothing preselected (only "other" or unsupported
  // 3.8: a finished setup says it came from ZHA, then ends the move.
  testWidgets('3.8: complete carries from_zha, then the move ends', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _prefs.setInt(zhaMovingAtKey, now);
    await _prefs.setInt(zhaFoundAtKey, now);
    final sent = <(String, Map<String, String>)>[];
    await _pump(
      tester,
      extra: [
        analyticsProvider.overrideWithValue(
          Analytics(_RecordingSink(sent), enabled: true),
        ),
      ],
    );
    expect(find.byKey(const Key('setup-zha-moving')), findsOneWidget);
    await tester.tap(find.text('Find my setup').first);
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    await tester.tap(find.text('Create dashboard with 1'));
    await tester.pumpAndSettle();
    expect(find.text('dashboards of c1'), findsOneWidget);
    final complete = sent.singleWhere((e) => e.$2['step'] == 'complete').$2;
    expect(complete['from_zha'], 'moving');
    expect(_prefs.getInt(zhaMovingAtKey), isNull);
    expect(_prefs.getInt(zhaFoundAtKey), isNull);
  });

  // devices) says so and still creates the home, with an empty dashboard.
  testWidgets('nothing preselected: says so, creates an empty dashboard', (
    tester,
  ) async {
    final sent = <(String, Map<String, String>)>[];
    await _pump(
      tester,
      fetch: const Z2mFetchResult(
        detected: true,
        devices: [_batterySensor, _mystery],
      ),
      extra: [
        analyticsProvider.overrideWithValue(
          Analytics(_RecordingSink(sent), enabled: true),
        ),
      ],
    );
    await tester.tap(find.text('Find my setup'));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(find.textContaining('Nothing is ticked yet'), findsOneWidget);
    expect(find.text('Create an empty dashboard'), findsOneWidget);
    expect(
      sent.where((e) => e.$2['step'] == 'review').single.$2['selected'],
      '0',
    );
    await tester.tap(find.text('Create an empty dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('dashboards of c1'), findsOneWidget);
    expect(sent.where((e) => e.$2['step'] == 'review_left'), isEmpty);
  });

  testWidgets('leaving the review without a dashboard is counted', (
    tester,
  ) async {
    final sent = <(String, Map<String, String>)>[];
    final coordinator = await _pump(
      tester,
      extra: [
        analyticsProvider.overrideWithValue(
          Analytics(_RecordingSink(sent), enabled: true),
        ),
      ],
    );
    await tester.tap(find.text('Find my setup'));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(find.text('Create dashboard with 1'), findsOneWidget);
    // Setup starts over while the list is up.
    unawaited(coordinator.startScan());
    await tester.pump();
    final steps = [for (final e in sent) e.$2['step']];
    final at = steps.indexOf('review');
    expect(steps.sublist(at, at + 3), ['review', 'review_left', 'started']);
    final left = sent.firstWhere((e) => e.$2['step'] == 'review_left').$2;
    expect(left['devices'], '1-5');
    expect(left['selected'], '1-5');
  });

  // First-run decision: no "Creating…" or "ready" screens; selecting
  // devices lands directly on the generated dashboard.
  // 2.9.7: where setup stops, a reminder a day later; gone once it works.

  testWidgets('creating the dashboard opens it directly', (tester) async {
    final reminder = _FakeReminder();
    await _pump(tester, reminder: reminder);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Create dashboard with 1'));
    await tester.pumpAndSettle();

    expect(find.text('dashboards of c1'), findsOneWidget);
    expect(find.text('Your dashboard is ready'), findsNothing);
    expect(reminder.cancelled, 1, reason: 'a set-up phone needs no reminder');
  });

  testWidgets('no Zigbee2MQTT: own outcome with base-topic retry and demo', (
    tester,
  ) async {
    final firstRun = _FakeFirstRun();
    final coordinator = await _pump(
      tester,
      reports: [_ok(), _ok()],
      firstRun: firstRun,
      fetchFor: (base) => base == 'z2m'
          ? const Z2mFetchResult(detected: true, devices: [_lamp])
          : const Z2mFetchResult(detected: false, devices: []),
    );
    await tester.tap(find.text('Find my setup'));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }

    expect(
      find.text("Your broker works, but Zigbee2MQTT isn't publishing here"),
      findsOneWidget,
    );
    expect(find.text('Set up Zigbee2MQTT'), findsOneWidget);
    expect(find.textContaining('SMLIGHT'), findsWidgets);
    // Further down the list, below the new Get help link.
    expect(
      find.text('Try the demo meanwhile', skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Still stuck? Get help'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Zigbee2MQTT base topic'),
      'z2m',
    );
    await tester.tap(find.text('Retry'));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(coordinator.state, isA<SetupReview>());
    expect(coordinator.base, 'z2m');
  });

  testWidgets('the demo is offered where setup cannot finish, and opens it', (
    tester,
  ) async {
    final firstRun = _FakeFirstRun();
    await _pump(tester, scan: (_) => const Stream.empty(), firstRun: firstRun);
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Try demo'));
    await tester.pumpAndSettle();
    expect(firstRun.demoStarted, 1);
    expect(find.text('dashboards of demo1'), findsOneWidget);
  });

  // 2.9.7: without Zigbee2MQTT there is nothing to scan for, so the
  // welcome screen offers the demo and the hubs page under its own heading;
  // Find my setup stays the one main button.
  group('welcome: no Zigbee2MQTT yet', () {
    late List<(String, Map<String, String>)> sent;
    late List<Override> analytics;
    setUp(() {
      sent = [];
      analytics = [
        analyticsProvider.overrideWithValue(
          Analytics(_RecordingSink(sent), enabled: true),
        ),
      ];
    });
    List<String?> steps() => [
      for (final (name, props) in sent)
        if (name == 'setup_step') props['step'],
    ];

    testWidgets('3.2: the welcome asks first; nothing yet leads to the demo', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text('What runs your Zigbee?'), findsOneWidget);
      for (final k in ['ask-z2m', 'ask-ha', 'ask-smlight']) {
        expect(find.byKey(Key(k)), findsOneWidget);
      }
      // 3.4: "Nothing yet" is the fourth answer, a screen in the app.
      expect(find.byKey(const Key('ask-nothing')), findsOneWidget);
      expect(find.text('Nothing yet'), findsOneWidget);
      expect(find.text('Try the demo home'), findsNothing);
      expect(
        find.text('Find my setup'),
        findsOneWidget,
        reason: 'the not-sure scan',
      );
    });

    // 3.4: the ZHA note still offers the demo, without a scan.
    testWidgets('the demo home opens from the ZHA note without a scan', (
      tester,
    ) async {
      final firstRun = _FakeFirstRun();
      final coordinator = await _pump(
        tester,
        firstRun: firstRun,
        extra: analytics,
      );
      await tester.tap(find.byKey(const Key('ask-ha')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ZHA, Home Assistant\'s own Zigbee'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try the demo home'));
      await tester.pumpAndSettle();
      expect(firstRun.demoStarted, 1);
      expect(find.text('dashboards of demo1'), findsOneWidget);
      expect(coordinator.state, isA<SetupIdle>());
      expect(steps(), ['platform_chosen', 'demo']);
    });

    // 3.8: the ZHA answer offers Moving from ZHA too, and remembers the
    // answer for the demo banner; I'm moving puts the new Zigbee2MQTT first.
    testWidgets('3.8: ZHA answer › Moving from ZHA › I\'m moving leads setup', (
      tester,
    ) async {
      await _pump(tester, extra: analytics);
      expect(find.byKey(const Key('setup-zha-moving')), findsNothing);
      await tester.tap(find.byKey(const Key('ask-ha')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ZHA, Home Assistant\'s own Zigbee'));
      await tester.pumpAndSettle();
      expect(_prefs.getBool(zhaAnsweredKey), isTrue);
      await tester.tap(find.byKey(const Key('setup-zha-move')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('zha-move-sheet')), findsOneWidget);
      await tester.tap(find.byKey(const Key('zha-move-moving')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('setup-zha-moving')), findsOneWidget);
      expect(
        [
          for (final (name, props) in sent)
            if (name == 'zha_move') props['step'],
        ],
        ['opened', 'moving'],
      );
    });

    // 3.2.7: SMLIGHT was 0 of 20; most were SLZB adapters, which don't
    // run Zigbee2MQTT. The welcome asks which device first.
    testWidgets('SMLIGHT › SMHUB scans for the hub', (tester) async {
      final coordinator = await _pump(
        tester,
        scan: (_) => const Stream.empty(),
        extra: analytics,
      );
      await tester.tap(find.byKey(const Key('ask-smlight')));
      await tester.pumpAndSettle();
      expect(find.text('Which SMLIGHT device do you have?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('smlight-smhub')));
      await tester.pumpAndSettle();
      expect(coordinator.platform, SetupPlatform.smlight);
      expect(coordinator.state, isNot(isA<SetupIdle>()));
      expect(
        [
          for (final (_, props) in sent)
            if (props['step'] == 'smlight_which') props['choice'],
        ],
        ['smhub'],
      );
    });

    testWidgets('SMLIGHT › SLZB asks where Zigbee2MQTT runs', (tester) async {
      final coordinator = await _pump(
        tester,
        scan: (_) => const Stream.empty(),
        extra: analytics,
      );
      await tester.tap(find.byKey(const Key('ask-smlight')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('smlight-slzb')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your SLZB is the Zigbee radio. Zigbee2MQTT runs on another machine: which one?',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('slzb-ha')), findsOneWidget);
      await tester.tap(find.byKey(const Key('slzb-z2m')));
      await tester.pumpAndSettle();
      expect(coordinator.platform, SetupPlatform.piOrDocker);
      expect(coordinator.state, isNot(isA<SetupIdle>()));
      expect(steps(), contains('smlight_which'));
      expect(
        [
          for (final (_, props) in sent)
            if (props['step'] == 'smlight_which') props['choice'],
        ],
        ['slzb'],
      );
    });

    testWidgets('SMLIGHT › SLZB › Home Assistant asks how it runs Zigbee', (
      tester,
    ) async {
      final coordinator = await _pump(tester, extra: analytics);
      await tester.tap(find.byKey(const Key('ask-smlight')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('smlight-slzb')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('slzb-ha')));
      await tester.pumpAndSettle();
      expect(
        find.text('How does your Home Assistant run Zigbee?'),
        findsOneWidget,
      );
      expect(coordinator.platform, isNot(SetupPlatform.smlight));
    });

    // 3.4: the hubs page moved onto the "Nothing yet" screen; the first
    // screen sends nothing to the browser any more.
    testWidgets('nothing yet opens the screen, not the Hubs page', (
      tester,
    ) async {
      Uri? opened;
      final original = openSetupLink;
      addTearDown(() => openSetupLink = original);
      openSetupLink = (url) async {
        opened = url;
        return true;
      };
      await _pump(tester, extra: analytics);
      await tester.tap(find.byKey(const Key('ask-nothing')));
      await tester.pumpAndSettle();
      expect(opened, isNull);
      expect(find.text('no hub from=welcome'), findsOneWidget);
      expect(steps(), isEmpty);
    });
  });

  testWidgets('renders in RTL for Hebrew', (tester) async {
    await _pump(tester, locale: const Locale('he'));

    final title = find.text('ברוכים הבאים ל-ZigDash');
    expect(title, findsOneWidget);
    expect(find.text('מצאו את ההתקנה שלי'), findsOneWidget);
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
  });

  testWidgets('status changes are announced via live regions', (tester) async {
    final controller = StreamController<ProbeResult>();
    addTearDown(controller.close);
    await _pump(tester, scan: (_) => controller.stream);

    await tester.tap(find.text('Find my setup'));
    await tester.pump();

    final node = tester.getSemantics(
      find.bySemanticsLabel('Looking for a connection…'),
    );
    expect(node.flagsCollection.isLiveRegion, isTrue);
  });

  testWidgets('device rows expose selected/disabled state to assistive tech', (
    tester,
  ) async {
    await _pump(
      tester,
      fetch: const Z2mFetchResult(detected: true, devices: [_lamp, _mystery]),
    );
    await tester.tap(find.text('Find my setup'));
    await tester.pump();
    await tester.pump();
    // The single broker found is verified without a tap.
    await tester.pump();
    await tester.pump();

    // CheckboxListTile derives its semantics (checked state, label,
    // enabled/disabled) from these properties.
    final lamp = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'lamp'),
    );
    expect(lamp.value, isTrue);
    expect(lamp.onChanged, isNotNull);

    final mystery = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'mystery_box'),
    );
    expect(mystery.value, isFalse);
    expect(mystery.onChanged, isNull); // disabled for screen readers
  });

  group('usage data on the first screen (ADR 0007)', () {
    Future<(SharedPreferences, _SinkSpy)> analyticsOverrides(
      List<Override> out, {
      bool available = true,
    }) async {
      final prefs = _prefs;
      final sink = _SinkSpy();
      out.addAll([
        analyticsSinkProvider.overrideWithValue(sink),
        analyticsAvailableProvider.overrideWithValue(available),
      ]);
      return (prefs, sink);
    }

    testWidgets('the box is ticked by default and moving on shares the '
        'setup steps from the first one', (tester) async {
      final extra = <Override>[];
      final (prefs, sink) = await analyticsOverrides(extra);
      await _pump(tester, extra: extra);
      expect(
        find.text('Share anonymous usage data to help improve setup'),
        findsOneWidget,
      );
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      expect(sink.sent, isEmpty, reason: 'nothing before the user moves on');

      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(prefs.getBool('analytics_consent'), isTrue);
      expect(
        sink.sent.map((e) => e['step']),
        containsAllInOrder(['started', 'scan_found', 'review']),
      );
    });

    testWidgets('unticking it is a no, and nothing is sent', (tester) async {
      final extra = <Override>[];
      final (prefs, sink) = await analyticsOverrides(extra);
      await _pump(tester, extra: extra);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      await tester.tap(find.text('Find my setup'));
      await tester.pump();
      await tester.pump();
      expect(prefs.getBool('analytics_consent'), isFalse);
      expect(sink.sent, isEmpty);
    });

    testWidgets('a build without a key asks nothing', (tester) async {
      final extra = <Override>[];
      await analyticsOverrides(extra, available: false);
      await _pump(tester, extra: extra);
      expect(find.byType(CheckboxListTile), findsNothing);
    });
  });
}

class _FakeReminder implements SetupReminder {
  int scheduled = 0;
  int cancelled = 0;

  @override
  Future<bool> schedule(Locale locale, {ReminderKind kind = ReminderKind.setup}) async {
    scheduled++;
    return true;
  }

  @override
  Future<void> cancel() async => cancelled++;

  @override
  Future<bool> openedFromReminder() async => false;
}

class _SinkSpy implements AnalyticsSink {
  bool running = false;
  final sent = <Map<String, String>>[];

  @override
  Future<void> start() async => running = true;

  @override
  Future<void> stop() async {
    running = false;
    sent.clear();
  }

  @override
  void send(String name, Map<String, String> props) {
    if (running) sent.add(props);
  }
}

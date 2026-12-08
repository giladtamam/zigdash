import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/network_map/network_map_model.dart';
import 'package:zigdash/features/network_map/network_map_providers.dart';
import 'package:zigdash/features/network_map/network_map_request.dart';
import 'package:zigdash/features/network_map/network_map_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';

class _Sink implements AnalyticsSink {
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) {}
}

/// Keeps maps in memory: widget tests can't wait on real files.
class _Store extends NetworkMapStore {
  _Store(this.kept) : super(Directory('/nonexistent'));
  NetMap? kept;
  @override
  Future<NetMap?> read(String homeId) async => kept;
  @override
  Future<void> save(String homeId, NetMap map) async => kept = map;
  @override
  Future<void> deleteHome(String homeId) async => kept = null;
}

const hub = '0x0000000000000001';
const lamp = '0x0000000000000011';
const garden = '0x0000000000000021';
const attic = '0x0000000000000022';
const plug = '0x0000000000000012';

NetMap sample({DateTime? at}) => NetMap(
  takenAt: at ?? DateTime.now().subtract(const Duration(minutes: 12)),
  nodes: const [
    NetNode(ieee: hub, name: 'Coordinator', kind: NetNodeKind.hub),
    NetNode(ieee: lamp, name: 'Bedroom lamp', kind: NetNodeKind.router, parent: hub, lqi: 180),
    NetNode(
      ieee: plug,
      name: 'Hall plug',
      kind: NetNodeKind.router,
      parent: hub,
      lqi: 90,
      failed: true,
    ),
    NetNode(
      ieee: garden,
      name: 'Garden sensor',
      kind: NetNodeKind.endDevice,
      parent: lamp,
      lqi: 22,
    ),
    NetNode(ieee: attic, name: 'Attic sensor', kind: NetNodeKind.endDevice, seen: false),
  ],
);

void main() {
  late List<Completer<NetworkMapAnswer>> answers;
  var asks = 0;

  Future<void> pump(
    WidgetTester tester, {
    NetMap? kept,
    NetworkMapHome home = (demo: false, away: false),
    Locale locale = const Locale('en'),
    bool routed = false,
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const NetworkMapScreen(connectionId: 'h'),
        ),
        GoRoute(
          path: '/connections/:id/devices/:ieee',
          builder: (_, s) => Text(
            'page of ${s.pathParameters['id']} ${s.pathParameters['ieee']}',
          ),
        ),
      ],
    );
    answers = [];
    asks = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsProvider.overrideWithValue(Analytics(_Sink(), enabled: true)),
          homeBaseTopicProvider.overrideWith((ref, id) => null),
          networkMapStoreProvider.overrideWith((ref) async => _Store(kept)),
          networkMapHomeProvider.overrideWithValue((_) async => home),
          networkMapDevicesProvider.overrideWith((ref, id) => const []),
          networkMapAskProvider.overrideWithValue((id, {asked, onSent}) {
            asks++;
            onSent?.call();
            final c = Completer<NetworkMapAnswer>();
            answers.add(c);
            return c.future;
          }),
        ],
        child: routed
            ? MaterialApp.router(
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: router,
              )
            : MaterialApp(
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: const NetworkMapScreen(connectionId: 'h'),
              ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('nothing kept: says it is reading, then shows the map', (tester) async {
    await pump(tester);
    expect(find.text('Reading your Zigbee network'), findsOneWidget);
    expect(find.text('This can take a few minutes.'), findsOneWidget);
    expect(find.text('Refresh'), findsNothing);
    answers.single.complete(
      const NetworkMapData({
        'nodes': [
          {'ieeeAddr': hub, 'type': 'Coordinator'},
          {'ieeeAddr': lamp, 'type': 'Router', 'friendlyName': 'Bedroom lamp'},
        ],
        'links': [
          {'source': {'ieeeAddr': lamp}, 'target': {'ieeeAddr': hub}, 'lqi': 90},
        ],
      }),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Reading your Zigbee network'), findsNothing);
    expect(find.text('1 device'), findsOneWidget);
    expect(find.text('Just now'), findsOneWidget);
    expect(find.byKey(const ValueKey('net-$lamp')), findsOneWidget);
  });

  testWidgets('a kept map shows at once with its age, and asks nothing', (tester) async {
    await pump(tester, kept: sample());
    expect(asks, 0);
    expect(find.text('4 devices'), findsOneWidget);
    expect(find.text('12 min ago'), findsOneWidget);
    expect(find.text('Weak signal'), findsOneWidget);
    expect(find.text('Attic sensor'), findsOneWidget, reason: 'never hidden');
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
  });

  testWidgets('Refresh keeps the old map and is off while it runs', (tester) async {
    await pump(tester, kept: sample());
    await tester.tap(find.text('Refresh'));
    await tester.pump();
    expect(asks, 1);
    expect(find.text('4 devices'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    answers.single.complete(const NetworkMapNoAnswer());
    await tester.pump();
    await tester.pump();
    expect(find.text("Couldn't read the network. Try again."), findsOneWidget);
    expect(find.text('4 devices'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
  });

  testWidgets('a first scan that fails says so and offers one button', (tester) async {
    await pump(tester);
    answers.single.complete(const NetworkMapFailed());
    await tester.pump();
    await tester.pump();
    expect(find.text("Couldn't read the network. Try again."), findsOneWidget);
    await tester.tap(find.text('Refresh'));
    await tester.pump();
    expect(asks, 2);
    expect(find.text('Reading your Zigbee network'), findsOneWidget);
  });

  testWidgets('away with nothing kept: says to open it at home', (tester) async {
    await pump(tester, home: (demo: false, away: true));
    expect(asks, 0);
    expect(find.text('Open this at home to read the network.'), findsOneWidget);
    expect(find.text('Refresh'), findsNothing);
  });

  testWidgets('away with a kept map: the map, Refresh off', (tester) async {
    await pump(tester, kept: sample(), home: (demo: false, away: true));
    expect(find.text('4 devices'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  testWidgets('the demo home: a map, no Refresh, no age', (tester) async {
    await pump(tester, home: (demo: true, away: false));
    expect(asks, 0);
    expect(find.text('0 devices'), findsOneWidget);
    expect(find.text('Refresh'), findsNothing);
    expect(find.text('Just now'), findsNothing);
  });

  testWidgets('tapping a device opens its sheet', (tester) async {
    await pump(tester, kept: sample());
    await tester.tap(find.byKey(const ValueKey('net-$garden')));
    await tester.pumpAndSettle();
    expect(find.text('Garden sensor'), findsOneWidget);
    expect(find.text('Connects through'), findsOneWidget);
    expect(find.text('Bedroom lamp'), findsOneWidget);
    expect(find.text('Signal'), findsOneWidget);
    expect(find.text('22'), findsOneWidget);
    expect(find.text('Weak signal'), findsNWidgets(2), reason: 'legend and sheet');
    expect(find.text('Open device'), findsOneWidget);
  });

  testWidgets('a device the scan did not return says so in its sheet', (tester) async {
    await pump(tester, kept: sample());
    await tester.tap(find.byKey(const ValueKey('net-$attic')));
    await tester.pumpAndSettle();
    expect(find.text('Not seen in this scan'), findsOneWidget);
    expect(find.text('Connects through'), findsNothing);
  });

  testWidgets('a router that did not answer says so in its sheet', (tester) async {
    await pump(tester, kept: sample());
    await tester.tap(find.byKey(const ValueKey('net-$plug')));
    await tester.pumpAndSettle();
    expect(find.text("Didn't answer"), findsOneWidget);
  });

  testWidgets('Open device closes the sheet and opens the device page', (tester) async {
    await pump(tester, kept: sample(), routed: true);
    await tester.tap(find.byKey(const ValueKey('net-$garden')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open device'));
    await tester.pumpAndSettle();
    expect(find.text('Open device'), findsNothing);
    expect(find.text('page of h $garden'), findsOneWidget);
  });

  testWidgets('the hub is named for a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, kept: sample());
    expect(find.bySemanticsLabel('Hub'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a router on the hub reads "Connects through Hub"', (tester) async {
    await pump(tester, kept: sample());
    await tester.tap(find.byKey(const ValueKey('net-$lamp')));
    await tester.pumpAndSettle();
    expect(find.text('Hub'), findsOneWidget);
    expect(find.text('180'), findsOneWidget);
  });

  testWidgets('every device is a named button for a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, kept: sample());
    expect(
      find.bySemanticsLabel('Garden sensor, Connects through Bedroom lamp, Weak signal'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Bedroom lamp, Connects through Hub'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Hebrew: the screen builds right to left', (tester) async {
    await pump(tester, kept: sample(), locale: const Locale('he'));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('net-$garden')), findsOneWidget);
  });

  testWidgets('150 devices draw without an error', (tester) async {
    String id(int n) => '0x${n.toRadixString(16).padLeft(16, '0')}';
    final big = NetMap(
      takenAt: DateTime.now(),
      nodes: [
        const NetNode(ieee: hub, name: 'Coordinator', kind: NetNodeKind.hub),
        for (var i = 0; i < 30; i++)
          NetNode(
            ieee: id(0x100 + i),
            name: 'Router $i',
            kind: NetNodeKind.router,
            parent: i < 10 ? hub : id(0x100 + i - 10),
            lqi: 100,
          ),
        for (var i = 0; i < 119; i++)
          NetNode(
            ieee: id(0x1000 + i),
            name: 'Sensor $i',
            kind: NetNodeKind.endDevice,
            parent: id(0x100 + i % 30),
            lqi: i % 7 == 0 ? 20 : 90,
          ),
      ],
    );
    await pump(tester, kept: big);
    expect(tester.takeException(), isNull);
    expect(find.text('149 devices'), findsOneWidget);
  });
}

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'package:zigdash/core/analytics/analytics.dart';
import 'package:zigdash/features/devices/devices_providers.dart';
import 'package:zigdash/features/network_map/network_map_model.dart';
import 'package:zigdash/features/network_map/network_map_providers.dart';
import 'package:zigdash/features/network_map/network_map_request.dart';
import 'package:zigdash/features/network_map/network_map_screen.dart';
import 'package:zigdash/features/network_map/network_map_share.dart';
import 'package:zigdash/l10n/app_localizations.dart';

import 'dart:io';

String id(int n) => '0x${n.toRadixString(16).padLeft(16, '0')}';
final hub = id(1);
final en = lookupAppLocalizations(const Locale('en'));
final he = lookupAppLocalizations(const Locale('he'));
final address = RegExp(r'0x[0-9a-fA-F]{4,}|\b[0-9a-f]{4}\b');

NetMap mapOf(List<NetNode> nodes) =>
    NetMap(nodes: nodes, takenAt: DateTime.utc(2026, 12, 8));

/// A hub, [routers] routers and [leaves] battery devices, all named.
NetMap big(int routers, int leaves, {int weak = 0}) => mapOf([
  NetNode(ieee: hub, name: 'Coordinator', kind: NetNodeKind.hub),
  for (var i = 0; i < routers; i++)
    NetNode(
      ieee: id(0x100 + i),
      name: 'Router $i',
      kind: NetNodeKind.router,
      parent: i < 10 ? hub : id(0x100 + i - 10),
      lqi: 120,
    ),
  for (var i = 0; i < leaves; i++)
    NetNode(
      ieee: id(0x1000 + i),
      name: 'Sensor $i',
      kind: NetNodeKind.endDevice,
      parent: routers == 0 ? hub : id(0x100 + i % routers),
      lqi: i < weak ? 20 : 90,
    ),
]);

class _Sink implements AnalyticsSink {
  final sent = <(String, Map<String, String>)>[];
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  @override
  void send(String name, Map<String, String> props) => sent.add((name, props));
}

class _Store extends NetworkMapStore {
  _Store(this.kept) : super(Directory('/nonexistent'));
  NetMap? kept;
  @override
  Future<NetMap?> read(String homeId) async => kept;
  @override
  Future<void> save(String homeId, NetMap map) async => kept = map;
}

void main() {
  group('the picture model', () {
    test('title, counts and footer', () {
      final m = buildSharePicture(big(5, 10, weak: 1), en, demo: false);
      expect(m.title, 'My Zigbee network');
      expect(m.kicker, 'ZIGBEE2MQTT');
      expect(m.demo, isFalse);
      expect(m.tiles.map((t) => (t.value, t.label, t.kind)), [
        ('15', 'devices', ShareTileKind.plain),
        ('5', 'routers', ShareTileKind.amber),
        ('1', 'weak link', ShareTileKind.weak),
      ]);
      expect(m.footerName, 'ZigDash');
      expect(m.footerLink, 'zigdash.app');
      expect(m.hubLabel, 'Hub');
    });

    test('no weak link: no weak tile', () {
      final m = buildSharePicture(big(2, 3), en, demo: false);
      expect(m.tiles, hasLength(2));
    });

    test('the demo home says Demo', () {
      final m = buildSharePicture(big(2, 3), en, demo: true);
      expect(m.demo, isTrue);
      expect(m.kicker, contains('DEMO'));
    });

    test('unconnected devices are counted, not drawn', () {
      final map = mapOf([
        ...big(1, 1).nodes,
        const NetNode(
          ieee: '0x00000000000000aa',
          name: 'Attic sensor',
          kind: NetNodeKind.endDevice,
          seen: false,
        ),
      ]);
      final m = buildSharePicture(map, en, demo: false);
      expect(m.tiles.first.value, '3');
      expect(m.labels.values, isNot(contains('Attic sensor')));
      expect(m.layout.at.containsKey('0x00000000000000aa'), isFalse);
    });

    test('up to 40 on the map every device has a name; above, only routers', () {
      final small = buildSharePicture(big(9, 30), en, demo: false); // 40 placed
      expect(small.labels, hasLength(39));
      final large = buildSharePicture(big(9, 31), en, demo: false); // 41 placed
      expect(large.labels, hasLength(9));
      expect(large.labels.values, everyElement(startsWith('Router')));
    });

    test('a crowded map drawn small names nothing but the hub', () {
      final roomy = buildSharePicture(big(30, 20), en, demo: false);
      expect(shareMapScale(roomy.layout) * (96 - 8), greaterThanOrEqualTo(shareLabelRoom));
      expect(roomy.labels, hasLength(30));
      final crowded = buildSharePicture(big(60, 240), en, demo: false);
      expect(shareMapScale(crowded.layout) * (96 - 8), lessThan(shareLabelRoom));
      expect(crowded.labels, isEmpty);
      expect(crowded.hubLabel, 'Hub');
    });

    test('a device never renamed is drawn as what it is, without digits', () {
      final map = mapOf([
        NetNode(ieee: hub, name: 'Coordinator', kind: NetNodeKind.hub),
        NetNode(
          ieee: id(0x11),
          name: 'Smart plug 0011',
          kind: NetNodeKind.router,
          parent: hub,
          named: false,
          what: 'Smart plug',
        ),
        NetNode(
          ieee: id(0x12),
          name: id(0x12),
          kind: NetNodeKind.router,
          parent: hub,
          named: false,
        ),
        NetNode(
          ieee: id(0x21),
          name: '0x1a2b',
          kind: NetNodeKind.endDevice,
          parent: id(0x11),
          named: false,
        ),
        NetNode(
          ieee: id(0x22),
          name: 'Lamp cafe',
          kind: NetNodeKind.endDevice,
          parent: id(0x11),
        ),
        // Marked as named, yet the name is an address: still not drawn.
        NetNode(
          ieee: id(0x23),
          name: id(0x23),
          kind: NetNodeKind.endDevice,
          parent: id(0x11),
        ),
      ]);
      final m = buildSharePicture(map, en, demo: false);
      expect(m.labels, {
        id(0x11): 'Smart plug',
        id(0x12): 'Router',
        id(0x21): 'Device',
        id(0x22): 'Lamp cafe',
        id(0x23): 'Device',
      });
    });

    test('no word in the picture is an address or part of one', () {
      final map = mapOf([
        NetNode(ieee: hub, name: 'Coordinator', kind: NetNodeKind.hub),
        for (var i = 0; i < 12; i++)
          NetNode(
            ieee: id(0xa100 + i),
            name: i.isEven ? id(0xa100 + i) : 'Motion sensor ${id(0xa100 + i).substring(14)}',
            kind: i < 4 ? NetNodeKind.router : NetNodeKind.endDevice,
            parent: i < 4 ? hub : id(0xa100 + i % 4),
            named: false,
            what: i.isEven ? null : 'Motion sensor',
          ),
      ]);
      final m = buildSharePicture(map, en, demo: false);
      for (final text in m.texts) {
        expect(address.hasMatch(text), isFalse, reason: text);
      }
      // Nothing of the home either: only these kinds of words exist.
      expect(m.texts.toSet().difference({...m.labels.values}), {
        'ZIGBEE2MQTT', 'My Zigbee network', '12', 'devices', '4', 'routers',
        'Hub', 'ZigDash', 'zigdash.app',
      });
    });

    test('the text that goes with it carries the link whole, in every language', () {
      for (final locale in AppLocalizations.supportedLocales) {
        final text = lookupAppLocalizations(locale).networkMapShareText(sharePictureLink);
        expect(text, endsWith(sharePictureLink), reason: '$locale');
      }
    });
  });

  group('drawing', () {
    for (final (name, map) in [
      ('1', big(0, 0)),
      ('16', big(5, 10, weak: 1)),
      ('150', big(30, 119, weak: 3)),
    ]) {
      testWidgets('$name devices draw at 1080 x 1350, Hebrew title', (tester) async {
        final model = buildSharePicture(map, he, demo: name == '16');
        final png = await tester.runAsync(() => renderSharePicture(model));
        expect(png, isNotNull);
        final image = await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(png!);
          return (await codec.getNextFrame()).image;
        });
        expect((image!.width, image.height), (1080, 1350));
      });
    }
  });

  group('the screen', () {
    late _Sink sink;
    late List<(Uint8List, String)> shared;
    var shareOk = true;
    final realShare = shareNetworkPicture, realCan = canShareNetworkPicture;
    final realStar = starAfterShare;

    late SharedPreferences prefs;
    var opened = 0;
    final realOpen = openStarPage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      opened = 0;
      openStarPage = () async => opened++;
      sink = _Sink();
      shared = [];
      shareOk = true;
      canShareNetworkPicture = () => true;
      starAfterShare = () => true;
      shareNetworkPicture = (png, text) async {
        shared.add((png, text));
        return shareOk;
      };
    });
    tearDown(() {
      openStarPage = realOpen;
      shareNetworkPicture = realShare;
      canShareNetworkPicture = realCan;
      starAfterShare = realStar;
    });

    Future<void> pump(WidgetTester tester, {NetMap? kept, bool demo = false}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsProvider.overrideWithValue(Analytics(sink, enabled: true)),
            sharedPreferencesProvider.overrideWithValue(prefs),
            homeBaseTopicProvider.overrideWith((ref, id) => null),
            networkMapStoreProvider.overrideWith((ref) async => _Store(kept)),
            networkMapHomeProvider.overrideWithValue(
              (_) async => (demo: demo, away: false),
            ),
            networkMapDevicesProvider.overrideWith((ref, id) => const []),
            networkMapAskProvider.overrideWithValue(
              (id, {asked, onSent}) => Future<NetworkMapAnswer>.delayed(
                const Duration(days: 1),
                () => const NetworkMapNoAnswer(),
              ),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const NetworkMapScreen(connectionId: 'h'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    Future<void> tapShare(WidgetTester tester) async {
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Share picture'));
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await tester.pump();
    }

    testWidgets('no Share while the first scan runs', (tester) async {
      await pump(tester);
      expect(find.byTooltip('Share picture'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(days: 2));
    });

    testWidgets('no Share where the platform has no shareImage', (tester) async {
      canShareNetworkPicture = () => false;
      await pump(tester, kept: big(3, 4));
      expect(find.byTooltip('Share picture'), findsNothing);
    });

    testWidgets('Share sends one PNG with the text and the link', (tester) async {
      await pump(tester, kept: big(3, 4));
      await tapShare(tester);
      expect(shared, hasLength(1));
      expect(shared.single.$1.sublist(1, 4), [0x50, 0x4E, 0x47], reason: 'a PNG');
      expect(shared.single.$2, 'My Zigbee network, made with ZigDash $sharePictureLink');
      expect(sink.sent.last.$1, 'network_map');
      expect(sink.sent.last.$2, {'step': 'shared', 'result': 'opened'});
      expect(find.text("Couldn't share the picture."), findsNothing);
    });

    testWidgets('a share that fails says so in one line', (tester) async {
      shareOk = false;
      await pump(tester, kept: big(3, 4));
      await tapShare(tester);
      await tester.pump();
      expect(find.text("Couldn't share the picture."), findsOneWidget);
      expect(sink.sent.last.$1, 'network_map');
      expect(sink.sent.last.$2, {'step': 'shared', 'result': 'failed'});
    });

    testWidgets('a share that throws is a failed share', (tester) async {
      shareNetworkPicture = (png, text) async => throw StateError('boom');
      await pump(tester, kept: big(3, 4));
      await tapShare(tester);
      await tester.pump();
      expect(find.text("Couldn't share the picture."), findsOneWidget);
    });

    testWidgets('Share is off while a picture is being made', (tester) async {
      await pump(tester, kept: big(3, 4));
      await tester.tap(find.byTooltip('Share picture'));
      await tester.pump();
      final button = tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip('Share picture'),
          matching: find.byType(IconButton),
        ).first,
      );
      expect(button.onPressed, isNull);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await tester.pump();
    });

    const ask = 'Like ZigDash? Give it a star on GitHub.';
    Future<void> leaveAndReturn(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
    }

    List<String?> steps() => [for (final e in sink.sent) e.$2['step']];

    testWidgets('star ask: after a share, once the app left and came back', (tester) async {
      await pump(tester, kept: big(3, 4));
      await tapShare(tester);
      // The share call returned with the app still in front: nothing yet.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text(ask), findsNothing);
      await leaveAndReturn(tester);
      expect(find.text(ask), findsOneWidget);
      expect(prefs.getBool(starAskedKey), isTrue);
      expect(steps().last, 'star_shown');
      await tester.tap(find.text('Star'));
      await tester.pump();
      expect(opened, 1);
      expect(steps().last, 'star_opened');
    });

    testWidgets('star ask: leaving the screen while it shows is fine', (tester) async {
      await pump(tester, kept: big(3, 4));
      await tapShare(tester);
      await leaveAndReturn(tester);
      expect(find.text(ask), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(days: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('star ask: never a second time', (tester) async {
      await prefs.setBool(starAskedKey, true);
      await pump(tester, kept: big(3, 4));
      await tapShare(tester);
      await leaveAndReturn(tester);
      expect(find.text(ask), findsNothing);
      expect(steps(), isNot(contains('star_shown')));
    });

    testWidgets('star ask: once, also for two shares in a row', (tester) async {
      await pump(tester, kept: big(3, 4));
      await tapShare(tester);
      await leaveAndReturn(tester);
      // The line goes away by itself after 8 seconds.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text(ask), findsNothing);
      await tapShare(tester);
      await leaveAndReturn(tester);
      expect(find.text(ask), findsNothing);
      expect(steps().where((s) => s == 'star_shown'), hasLength(1));
    });

    testWidgets('star ask: not in the demo home', (tester) async {
      await pump(tester, kept: big(3, 4), demo: true);
      await tapShare(tester);
      await leaveAndReturn(tester);
      expect(find.text(ask), findsNothing);
      expect(prefs.getBool(starAskedKey), isNull);
    });

    testWidgets('star ask: not on iPhone, where the share sheet stays in the app', (tester) async {
      starAfterShare = () => false;
      await pump(tester, kept: big(3, 4));
      await tapShare(tester);
      await leaveAndReturn(tester);
      expect(shared, hasLength(1));
      expect(find.text(ask), findsNothing);
      expect(prefs.getBool(starAskedKey), isNull);
      expect(steps(), isNot(contains('star_shown')));
    });

    testWidgets('star ask: not after a failed share, not without a share', (tester) async {
      await pump(tester, kept: big(3, 4));
      await leaveAndReturn(tester);
      expect(find.text(ask), findsNothing);
      shareOk = false;
      await tapShare(tester);
      await leaveAndReturn(tester);
      expect(find.text(ask), findsNothing);
      expect(prefs.getBool(starAskedKey), isNull);
    });
  });
}

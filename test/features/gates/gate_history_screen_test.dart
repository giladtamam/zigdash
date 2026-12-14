import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/core/theme/app_theme.dart';
import 'package:zigdash/core/theme/signal_colors.dart';
import 'package:zigdash/core/theme/tokens.dart';
import 'package:zigdash/engine/engine_status.dart';
import 'package:zigdash/features/gates/gate_history.dart';
import 'package:zigdash/features/gates/gate_history_screen.dart';
import 'package:zigdash/features/gates/gate_live.dart';
import 'package:zigdash/features/gates/gates_providers.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/mqtt/providers/mqtt_manager_provider.dart';

import 'fake_hub.dart';

final _example =
    (jsonDecode(File('test/fixtures/gate_contract.json').readAsStringSync())
            as Map)['example']
        as Map;

GateEngineHeard _heard(int gates, {bool live = true}) => GateEngineHeard(
  report: EngineReport.decode(jsonEncode({'engine': '3.10.0', 'gates': gates})),
  reportLive: live,
  live: live,
);

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> show(
    WidgetTester tester, {
    GateLog? log,
    Map<String, GatePhone> phones = const {},
    GateEngineHeard heard = const GateEngineHeard(),
    bool atHomeOnly = false,
    String ieee = '0xgate',
    Locale locale = const Locale('en'),
    double textScale = 1,
    bool h24 = true,
    FakeHub? liveHub,
    bool peopleOnly = false,
  }) async {
    final hub = liveHub ?? FakeHub();
    addTearDown(hub.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mqttManagerProvider.overrideWith((ref, _) async => hub),
          gateEngineHeardProvider.overrideWith((ref, _) => Stream.value(heard)),
          // With [liveHub], the log and phones as the broker hands them.
          if (liveHub == null) ...[
            gateLogProvider.overrideWith(
              (ref, _) => log == null
                  ? Completer<GateLog>().future.asStream()
                  : Stream.value(log),
            ),
            gatePhonesProvider.overrideWith((ref, _) => Stream.value(phones)),
          ],
          gateAtHomeOnlyProvider.overrideWith((ref, _) => atHomeOnly),
          gateAtHomeProvider.overrideWith((ref, _) => true),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              alwaysUse24HourFormat: h24,
            ),
            child: child!,
          ),
          home: GateHistoryScreen(
            connectionId: 'c1',
            ieee: ieee,
            peopleOnly: peopleOnly,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  final log = GateLog.decode(jsonEncode(_example['log']))!;
  final phones = GatePhone.decodeMap(jsonEncode(_example['phones']));

  testWidgets('the example log: one row per entry the hub kept, merged, '
      'under its days', (tester) async {
    await show(tester, log: log, phones: phones, heard: _heard(2));
    final rows = tester
        .widgetList<GateHistoryRowTile>(
          find.byType(GateHistoryRowTile, skipOffstage: false),
        )
        .map((t) => t.row.kind)
        .toList();
    expect(rows, [
      GateRowKind.closed,
      GateRowKind.notPressed,
      GateRowKind.opened,
      GateRowKind.notResponding,
      GateRowKind.closed,
      GateRowKind.opened,
      GateRowKind.closed,
      GateRowKind.leftOpen,
      GateRowKind.opened,
      GateRowKind.closed,
      GateRowKind.opened,
    ]);
    expect(find.text('Eli · Gate may be open'), findsOneWidget);
    expect(find.text('Eli · away'), findsOneWidget);
    expect(find.text('Dana'), findsWidgets);
    expect(find.textContaining('NFC'), findsNothing);
    expect(find.text('Not responding'), findsOneWidget);
    expect(find.text('Not pressed'), findsOneWidget);
    // Two days in the log: a header each, newest first.
    final days = {
      for (final e in log.entries)
        if (e.g == '0xgate')
          DateUtils.dateOnly(DateTime.fromMillisecondsSinceEpoch(e.t)),
    }.toList()..sort((a, b) => b.compareTo(a));
    for (final d in days) {
      expect(
        find.text(
          '${DateFormat.MMMd('en').format(d)} '
          '(${DateFormat.EEEE('en').format(d)})',
          skipOffstage: false,
        ),
        findsOneWidget,
      );
    }
    expect(days, hasLength(2));
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('300 entries (the log\'s bound): built as they scroll in, '
      'down to the oldest', (tester) async {
    final t0 = DateTime(2026, 11, 1, 8).millisecondsSinceEpoch;
    final full = GateLog([
      for (var i = 0; i < 300; i++)
        GateLogEntry(
          t: t0 + i * 3 * 3600000, // eight a day: about 38 days
          g: '0xgate',
          k: i.isEven ? 'o' : 'c',
          z: i.isEven,
        ),
    ]);
    await show(tester, log: full, heard: _heard(2));
    final built = tester
        .widgetList(find.byType(GateHistoryRowTile, skipOffstage: false))
        .length;
    expect(built, greaterThan(0));
    expect(built, lessThan(40), reason: 'only what is on screen and near');
    final oldest = DateTime.fromMillisecondsSinceEpoch(t0);
    await tester.scrollUntilVisible(
      find.text(gateDayHeader(DateUtils.dateOnly(oldest), 'en')),
      2000,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a sensorless gate: its Pressed rows only', (tester) async {
    await show(
      tester,
      log: log,
      phones: phones,
      heard: _heard(2),
      ieee: '0xtwo',
    );
    expect(find.byType(GateHistoryRowTile), findsOneWidget);
    expect(find.text('Pressed'), findsOneWidget);
    expect(find.text('Dana'), findsOneWidget);
  });

  for (final h24 in [true, false]) {
    testWidgets("times as the phone writes them: ${h24 ? '24' : '12'} h", (
      tester,
    ) async {
      final t = DateTime(2026, 12, 1, 18, 21);
      await show(
        tester,
        log: GateLog([
          GateLogEntry(t: t.millisecondsSinceEpoch, g: '0xgate', k: 'c'),
        ]),
        heard: _heard(2),
        h24: h24,
      );
      expect(find.text(h24 ? '18:21' : '6:21 PM'), findsOneWidget);
    });
  }

  testWidgets("People's presses: alone with peopleOnly, and marked among the "
      'rest in the whole History', (tester) async {
    final mixed = GateLog.decode(
      jsonEncode({
        'v': 1,
        'e': [
          {'t': 1000, 'g': '0xgate', 'k': 'p', 'i': 1, 'n': 'Noa', 'p': 1},
          {'t': 2000, 'g': '0xgate', 'k': 'p', 'i': 2, 'n': 'Dana'},
          {'t': 3000, 'g': '0xgate', 'k': 'c'},
          {'t': 4000, 'g': '0xgate', 'k': 'p', 'i': 3, 'p': 1},
        ],
      }),
    )!;
    await show(tester, log: mixed, heard: _heard(2), peopleOnly: true);
    expect(find.byType(GateHistoryRowTile), findsNWidgets(2));
    expect(find.text('Noa · People'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('Dana'), findsNothing);
    // The whole History, the only way in since People's Presses row went:
    // People's presses are there, still marked.
    await show(tester, log: mixed, heard: _heard(2));
    expect(find.byType(GateHistoryRowTile), findsNWidgets(4));
    expect(find.text('Dana'), findsOneWidget);
    expect(find.text('Noa · People'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
  });

  testWidgets('nothing for this gate yet: Nothing yet', (tester) async {
    await show(tester, log: const GateLog([]), heard: _heard(2));
    expect(find.text('Nothing yet'), findsOneWidget);
  });

  testWidgets('an Engine without the log, heard live: Nothing yet, no hub '
      'words, no endless wait', (tester) async {
    await show(tester, heard: _heard(1));
    expect(find.text('Nothing yet'), findsOneWidget);
    expect(find.textContaining('Engine'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('no log yet: a wait', (tester) async {
    await show(tester, heard: _heard(2));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('no log, out of reach with no remote: At home only', (
    tester,
  ) async {
    await show(tester, atHomeOnly: true);
    expect(find.text('At home only'), findsOneWidget);
  });

  group('a log saved by an earlier session is never shown', () {
    final stale = jsonEncode(_example['log']);

    testWidgets('away with no way home: At home only', (tester) async {
      final hub = FakeHub()..connected = false;
      await show(tester, heard: _heard(2), atHomeOnly: true, liveHub: hub);
      hub.send('zigdash/gate/log', stale, gen: -1);
      await tester.pump();
      await tester.pump();
      expect(find.text('At home only'), findsOneWidget);
      expect(find.byType(GateHistoryRowTile), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('at home: a wait, then only the copy the broker hands over', (
      tester,
    ) async {
      final hub = FakeHub();
      await show(tester, heard: _heard(2), liveHub: hub);
      hub.send('zigdash/gate/log', stale, gen: -1);
      await tester.pump();
      await tester.pump();
      expect(find.byType(GateHistoryRowTile), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      hub.send('zigdash/gate/log', {
        'v': 1,
        'at': 1,
        'e': [
          {'t': 1796127684502, 'g': '0xgate', 'k': 'c'},
        ],
      });
      await tester.pump();
      await tester.pump();
      expect(find.byType(GateHistoryRowTile), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  });

  // Material You: a wallpaper scheme with the roles harmonized to it.
  ColorScheme wallpaper(Color seed, Brightness b) =>
      ColorScheme.fromSeed(seedColor: seed, brightness: b);
  for (final (dark, seed) in [
    (false, null),
    (true, null),
    (false, const Color(0xFF3B82F6)),
    (true, const Color(0xFF3B82F6)),
    (false, const Color(0xFF2E7D32)),
    (true, const Color(0xFF2E7D32)),
  ]) {
    testWidgets(
      'every kind\'s title reads on its card '
      '(${dark ? 'dark' : 'light'}'
      '${seed == null ? '' : ', Material You ${seed.toARGB32().toRadixString(16)}'})',
      (tester) async {
        final at = DateTime(2026, 12, 1, 12, 15);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(
              dynamic: seed == null ? null : wallpaper(seed, Brightness.light),
            ),
            darkTheme: AppTheme.dark(
              dynamic: seed == null ? null : wallpaper(seed, Brightness.dark),
            ),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ListView(
                children: [
                  for (final kind in GateRowKind.values)
                    GateHistoryRowTile(GateRow(kind, at, who: 'Dana')),
                ],
              ),
            ),
          ),
        );
        final context = tester.element(find.byType(ListView));
        final theme = Theme.of(context);
        final roles = SignalColors.of(context);
        final card = theme.colorScheme.surfaceContainer;
        double luminance(Color c) => c.computeLuminance();
        double contrast(Color a, Color b) {
          final (hi, lo) = luminance(a) > luminance(b)
              ? (luminance(a), luminance(b))
              : (luminance(b), luminance(a));
          return (hi + 0.05) / (lo + 0.05);
        }

        for (final kind in GateRowKind.values) {
          final tile = find.byWidgetPredicate(
            (w) => w is GateHistoryRowTile && w.row.kind == kind,
          );
          final fill =
              ((tester
                          .widgetList<Container>(
                            find.descendant(
                              of: tile,
                              matching: find.byType(Container),
                            ),
                          )
                          .first
                          .decoration!
                      as BoxDecoration)
                  .color)!;
          final title = tester
              .widgetList<Text>(
                find.descendant(of: tile, matching: find.byType(Text)),
              )
              .first;
          final color =
              title.style?.color ?? DefaultTextStyle.of(context).style.color!;
          expect(color, isNot(fill), reason: '$kind title in its icon fill');
          expect(
            contrast(color, card),
            greaterThanOrEqualTo(4.5),
            reason: '$kind title on its card',
          );
        }
        final leftOpen = tester
            .widgetList<Text>(
              find.descendant(
                of: find.byWidgetPredicate(
                  (w) =>
                      w is GateHistoryRowTile &&
                      w.row.kind == GateRowKind.leftOpen,
                ),
                matching: find.byType(Text),
              ),
            )
            .first;
        expect(leftOpen.style?.color, roles.onAttention);
        // Opened shows an open door, not the closed front door.
        expect(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) =>
                  w is GateHistoryRowTile && w.row.kind == GateRowKind.opened,
            ),
            matching: find.byIcon(Icons.meeting_room),
          ),
          findsOneWidget,
        );
        if (seed == null) {
          expect(
            leftOpen.style?.color,
            dark
                ? SignalPalette.onAttentionDark
                : SignalPalette.onAttentionLight,
          );
        }
      },
    );
  }

  testWidgets('Hebrew at text size 2: right to left, nothing overflows', (
    tester,
  ) async {
    await show(
      tester,
      log: log,
      phones: phones,
      heard: _heard(2),
      locale: const Locale('he'),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('נפתח'), findsWidgets);
    final tile = find.byType(GateHistoryRowTile).first;
    expect(Directionality.of(tester.element(tile)), TextDirection.rtl);
    // The icon sits at the start: on the right.
    final icon = tester.getRect(
      find.descendant(of: tile, matching: find.byType(Icon)).first,
    );
    final card = tester.getRect(tile);
    expect(icon.right, closeTo(card.right, 1));
  });
}

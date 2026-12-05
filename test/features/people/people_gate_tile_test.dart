import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/gates/gate_tile.dart' show GateHoldButton;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_gate_state.dart';
import 'package:zigdash/features/people/people_gate_tile.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _home = '0123456789abcdef';

/// The verifier's press and state routes.
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  final presses = <String>[];
  final asks = <String>[];
  final answers = <PeoplePress>[];
  String? state = 'closed';

  /// Set: the press waits for it.
  Completer<void>? hold;

  @override
  Future<PeoplePress> press(String home, String gate, String id) async {
    presses.add(id);
    await hold?.future;
    return answers.isEmpty ? PeoplePress.ok : answers.removeAt(0);
  }

  var homesAsked = 0;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    homesAsked++;
    return (PeopleCall.unreachable, const <PeopleHome>[], 0);
  }

  @override
  Future<String?> gateState(String home, String gate) async {
    asks.add(gate);
    return state;
  }
}

void main() {
  late _Verifier verifier;
  late SharedPreferences prefs;

  setUp(() async {
    verifier = _Verifier();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> pump(WidgetTester tester, {List<String> gates = const ['g1'], bool offline = false}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        peopleClientProvider.overrideWithValue(verifier),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListView(children: [
            for (final g in gates)
              PeopleGateTile(key: ValueKey(g), home: _home, gate: PeopleGate(key: g, name: 'Gate $g'), offline: offline),
          ]),
        ),
      ),
    ));
    await tester.pump();
  }

  Future<void> tapOpen(WidgetTester tester) async {
    await tester.tap(find.text('Open gate').first);
    await tester.pump();
  }

  /// Lets every timer run out, so none is left pending.
  Future<void> drain(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 2));
  }

  testWidgets('a tap presses at once (no hold), shows Pressed, then Open gate again', (tester) async {
    await pump(tester);
    expect(find.byType(GateHoldButton), findsNothing);
    await tapOpen(tester);
    expect(verifier.presses, hasLength(1));
    expect(find.text('Pressed'), findsWidgets);
    await tester.pump(peoplePressedFor);
    expect(find.text('Open gate'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('waiting for the answer: Pressing…, never Pressed', (tester) async {
    await pump(tester);
    verifier.hold = Completer<void>();
    await tapOpen(tester);
    expect(find.text('Pressing…'), findsOneWidget);
    expect(find.text('Pressed'), findsNothing);
    expect(find.text('Closed'), findsOneWidget);
    verifier.answers.add(PeoplePress.busy);
    verifier.hold!.complete();
    await tester.pump();
    expect(find.text('Busy. Try again'), findsOneWidget);
    expect(find.text('Pressed'), findsNothing);
    await drain(tester);
  });

  testWidgets('a state ask with no answer keeps the last state', (tester) async {
    await pump(tester);
    expect(find.text('Closed'), findsOneWidget);
    verifier.state = null;
    await tapOpen(tester);
    await tester.pump(peoplePressedFor);
    await tester.pump(peopleStateGap);
    expect(verifier.asks.length, greaterThan(1));
    expect(find.text('Closed'), findsOneWidget);
    verifier.state = 'unavailable';
    await tester.pump(peopleStateGap);
    expect(find.text('Closed'), findsNothing);
    await drain(tester);
  });

  testWidgets('a fresh id per tap, the same id on a retry', (tester) async {
    await pump(tester);
    verifier.answers.addAll([PeoplePress.unreachable, PeoplePress.ok, PeoplePress.busy]);
    await tapOpen(tester);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(verifier.presses[1], verifier.presses[0]);
    await tester.pump(peoplePressedFor);
    await tapOpen(tester);
    expect(verifier.presses, hasLength(3));
    expect(verifier.presses[2], isNot(verifier.presses[1]));
    expect(RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(verifier.presses[2]), isTrue);
    await drain(tester);
  });

  testWidgets('answers map to their short texts', (tester) async {
    const texts = {
      PeoplePress.busy: 'Busy. Try again',
      PeoplePress.mayBeOpen: 'May be open already',
      PeoplePress.late: 'Too late. Try again',
      PeoplePress.limit: 'Too many presses for now',
      PeoplePress.notPeople: 'Not open to you',
      PeoplePress.refused: 'Not pressed',
      PeoplePress.notPressed: "Couldn't confirm, check the gate",
      PeoplePress.tooMany: 'Wait a moment',
    };
    await pump(tester);
    for (final MapEntry(:key, :value) in texts.entries) {
      verifier.answers.add(key);
      await tapOpen(tester);
      expect(find.text(value), findsOneWidget, reason: '$key');
    }
    // Not open to this person any more: the Homes are asked again.
    expect(verifier.homesAsked, 1);
    await drain(tester);
  });

  testWidgets('offline: the offline state; an offline answer too', (tester) async {
    await pump(tester, offline: true);
    expect(find.text("Can't reach the gate"), findsOneWidget);
    expect(find.text('Open gate'), findsNothing);
    expect(verifier.asks, isEmpty);
    await drain(tester);

    await pump(tester);
    verifier.answers.add(PeoplePress.offline);
    await tapOpen(tester);
    expect(find.text("Can't reach the gate"), findsOneWidget);
    await drain(tester);
  });

  testWidgets('state: asked when shown, one ask per 10 s for all tiles', (tester) async {
    await pump(tester, gates: ['g1', 'g2']);
    expect(verifier.asks, ['g1']);
    expect(find.text('Closed'), findsOneWidget);
    await tester.pump(peopleStateGap - const Duration(seconds: 1));
    expect(verifier.asks, ['g1']);
    await tester.pump(const Duration(seconds: 1));
    expect(verifier.asks, ['g1', 'g2']);
    // Shown once each: nothing more is asked.
    await tester.pump(const Duration(minutes: 5));
    expect(verifier.asks, ['g1', 'g2']);
    await drain(tester);
  });

  testWidgets('state: every 10 s for 60 s after a press, then no more', (tester) async {
    await pump(tester);
    await tester.pump(peopleStateGap);
    verifier.asks.clear();
    await tapOpen(tester);
    expect(verifier.asks, ['g1']);
    for (var i = 0; i < 7; i++) {
      await tester.pump(peopleStateGap);
    }
    // At 0, 10 … 50 s; the minute is over before the 60 s ask.
    expect(verifier.asks, hasLength(6));
    final asked = verifier.asks.length;
    await tester.pump(const Duration(minutes: 5));
    expect(verifier.asks, hasLength(asked));
    await drain(tester);
  });

  testWidgets('state unavailable: no state shown, never an error', (tester) async {
    verifier.state = 'unavailable';
    await pump(tester);
    expect(verifier.asks, ['g1']);
    for (final t in ['Closed', 'Open', 'Unknown', "Can't reach the gate"]) {
      expect(find.text(t), findsNothing);
    }
    expect(find.byKey(const Key('people-press-answer')), findsNothing);
    await drain(tester);
  });

  test('press texts: ok and offline have none', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(peoplePressText(PeoplePress.ok, l10n), isNull);
    expect(peoplePressText(PeoplePress.offline, l10n), isNull);
  });
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:zigdash/core/router/app_router.dart' show peopleMoveRoute;
import 'package:zigdash/core/router/routes.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_move_screen.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/remote/remote_home.dart';

final _login = RemoteHome(
  homeId: '0123456789abcdef',
  url: 'wss://relay.example/mqtt',
  username: 'phone-0123-01',
  password: 'pw',
  key: Uint8List(32),
);

/// The verifier's move cancel, as the screen uses it.
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  final logins = <String>[];
  final effectives = <int?>[];
  PeopleMoveCancel answer = PeopleMoveCancel.cancelled;

  @override
  Future<PeopleMoveCancel> cancelMove(RemoteHome login, {int? effective}) async {
    logins.add(login.homeId);
    effectives.add(effective);
    return answer;
  }
}

void main() {
  late _Verifier verifier;
  final effective = DateTime(2026, 12, 9, 12).millisecondsSinceEpoch;

  setUpAll(() => initializeDateFormatting('en'));

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await RemoteHomeStore(const FlutterSecureStorage()).write('c1', _login);
    verifier = _Verifier();
  });

  Widget app({String connectionId = 'c1', String kind = 'peopleOwnerMove', String? masked = '+97250****123', int? at}) =>
      ProviderScope(
        overrides: [peopleClientProvider.overrideWithValue(verifier)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PeopleMoveScreen(connectionId: connectionId, kind: kind, masked: masked, effective: at ?? effective),
        ),
      );

  Future<void> cancel(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('people-move-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('people-move-cancel-yes')));
    await tester.pumpAndSettle();
  }

  testWidgets("the move's line and one button; Keep it sends nothing", (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Ownership moving to \u2066+97250****123\u2069 on Dec 9'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-move-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(verifier.logins, isEmpty);
  });

  testWidgets('a double tap opens one confirm and cancels once; Keep it frees the button', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('people-move-cancel'));
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'no spinner behind the confirm');
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull, reason: 'reset on No');
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-move-cancel-yes')));
    await tester.pumpAndSettle();
    expect(verifier.logins, hasLength(1));
  });

  testWidgets('a move to an email: its masked address in the line; a whole address never', (tester) async {
    await tester.pumpWidget(app(masked: 'n***@g***.com'));
    await tester.pumpAndSettle();
    expect(find.text('Ownership moving to \u2066n***@g***.com\u2069 on Dec 9'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(masked: 'noa@gmail.com'));
    await tester.pumpAndSettle();
    expect(find.textContaining('noa@gmail.com'), findsNothing);
    expect(find.textContaining('Ownership moving to'), findsNothing);
  });

  testWidgets('a date out of range never throws: the line without it', (tester) async {
    await tester.pumpWidget(app(at: 8640000000000001));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Ownership moving to \u2066+97250****123\u2069'), findsOneWidget);
  });

  testWidgets('an owner phone reads its own line', (tester) async {
    await tester.pumpWidget(app(kind: 'peopleOwnerPhone', masked: null));
    await tester.pumpAndSettle();
    expect(find.text('A new owner phone on Dec 9'), findsOneWidget);
  });

  for (final (answer, line, buttonStays) in [
    (PeopleMoveCancel.cancelled, 'Cancelled', false),
    (PeopleMoveCancel.nothing, 'Nothing to cancel', false),
    (PeopleMoveCancel.notPhone, 'Not a phone of this home', true),
    (PeopleMoveCancel.unreachable, "ZigDash can't be reached. Try again.", true),
  ]) {
    testWidgets('Cancel it, answered ${answer.name}: "$line"', (tester) async {
      verifier.answer = answer;
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await cancel(tester);
      expect(verifier.logins, ['0123456789abcdef'], reason: "the Home's relay login");
      expect(verifier.effectives, [effective], reason: "this screen's move only");
      expect(find.text(line), findsOneWidget);
      expect(find.byKey(const Key('people-move-cancel')), buttonStays ? findsOneWidget : findsNothing);
    });
  }

  // The route: the move only from a notification's `extra`; a link to the
  // address (any page can open zigdash://) lands on the Home's start.
  for (final (what, extra, opens) in [
    ('a link, no extra', null, 'dashboards c1'),
    ('a link with the move in its query', null, 'dashboards c1'),
    ('another kind', const PeopleMove('peopleMoveCancelled'), 'dashboards c1'),
    ('something else', 'peopleOwnerMove', 'dashboards c1'),
    ('a move with no date', const PeopleMove('peopleOwnerMove', masked: '+97250****123'), 'dashboards c1'),
    ('a date out of range', const PeopleMove('peopleOwnerPhone', effective: 8640000000000001), 'dashboards c1'),
    ('a notification tap', PeopleMove('peopleOwnerMove', masked: '+97250****123', effective: effective),
        'Ownership moving to \u2066+97250****123\u2069 on Dec 9'),
  ]) {
    testWidgets('the move route, from $what', (tester) async {
      final router = GoRouter(
        initialLocation: '/connections/c1/dashboards',
        routes: [
          GoRoute(
            path: '/connections',
            builder: (_, __) => const SizedBox(),
            routes: [
              GoRoute(path: ':id/dashboards', builder: (_, s) => Text('dashboards ${s.pathParameters['id']}')),
              peopleMoveRoute,
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [peopleClientProvider.overrideWithValue(verifier)],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ));
      await tester.pumpAndSettle();
      final to = what.contains('query')
          ? '${Routes.homePeopleMove('c1')}?kind=peopleOwnerMove&masked=%2B1****9&effective=$effective'
          : Routes.homePeopleMove('c1');
      router.push(to, extra: extra);
      await tester.pumpAndSettle();
      expect(find.text(opens), findsOneWidget);
      expect(find.byType(PeopleMoveScreen), opens.startsWith('dashboards') ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('a Home with no relay login is not a phone of it', (tester) async {
    await tester.pumpWidget(app(connectionId: 'c2'));
    await tester.pumpAndSettle();
    await cancel(tester);
    expect(verifier.logins, isEmpty);
    expect(find.text('Not a phone of this home'), findsOneWidget);
  });
}

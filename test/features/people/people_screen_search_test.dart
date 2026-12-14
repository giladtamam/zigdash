// The People list for a big home (docs/design/people-polish.md, change 1):
// the order and counts of its sections, names A→Z with apartment numbers
// first, a list built as it scrolls, and the search over it. Every name and
// address here is made up.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/repositories/connection_repo.dart' show connectionsStreamProvider;
import 'package:zigdash/features/gates/gates_providers.dart' show gateAtHomeProvider;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _home = '0123456789abcdef';

const _first = ['Dana', 'Avi', 'Noa', 'Yossi', 'Maya', 'Eitan', 'Tamar', 'Omer', 'Lior', 'Shira'];
const _firstHe = ['דנה', 'אבי', 'נועה', 'יוסי', 'מאיה', 'איתן', 'תמר', 'עומר', 'ליאור', 'שירה'];

/// [n] people: the owner, then residents with their apartment first, half
/// of them in Hebrew, in the order they joined (not by name).
List<PeopleMember> _people(int n) => [
      const PeopleMember(person: 'owner', name: 'Gil', role: 'owner'),
      for (var i = 1; i < n; i++)
        PeopleMember(
          person: 'p$i',
          name: '${(i * 37) % 120 + 1} ${i.isEven ? _first[i % 10] : _firstHe[i % 10]}',
        ),
    ];

class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  var memberList = _people(250);
  var inviteList = [
    for (var i = 0; i < 30; i++)
      PeopleInvite(id: 'i$i', name: '${i + 200} Guest ${_first[i % 10]}', contact: 'g***@m***.com', expires: DateTime(2026, 12, 20)),
  ];

  /// 5 live links, then 40 ended ones; newest first, as the verifier sends them.
  var linkList = [
    for (var i = 0; i < 5; i++)
      PeopleLink(id: 'live$i', gate: 'g1', label: 'Courier $i', expires: DateTime.now().add(Duration(days: 5 - i)), pressesLeft: 1),
    for (var i = 0; i < 40; i++)
      PeopleLink(id: 'ended$i', gate: 'g1', label: 'Cleaner $i', expires: DateTime.now().add(const Duration(days: 1)), pressesLeft: 0),
  ];

  @override
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async => (PeopleCall.ok, memberList);

  @override
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async => (PeopleCall.ok, inviteList);

  @override
  Future<(PeopleCall, List<PeopleLink>)> links(String home) async => (PeopleCall.ok, linkList);

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async =>
      (PeopleCall.ok, [const PeopleHome(home: _home, role: 'owner', name: 'Tower', gates: [PeopleGate(key: 'g1', name: 'Front')])], 0);
}

void main() {
  late SharedPreferences prefs;
  late _Verifier verifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    verifier = _Verifier();
  });

  Future<void> open(WidgetTester tester, {Locale locale = const Locale('en'), bool tall = false}) async {
    if (tall) {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleClientProvider.overrideWithValue(verifier),
        gateAtHomeProvider.overrideWith((ref, _) => false),
        connectionsStreamProvider.overrideWith((ref) => Stream.value(const [])),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const PeopleScreen(home: _home, connectionId: 'c1', name: 'Tower'),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final list = find.byKey(const Key('people-list'));
  final search = find.byKey(const Key('people-search'));
  Finder heading(String key) => find.byKey(ValueKey('people-heading-$key'));

  /// Scrolls the list until [finder] is built and on screen.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 300, maxScrolls: 200, scrollable: find.descendant(of: list, matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
  }

  /// The keys of the rows built in [section]'s order, by their place on screen.
  List<String> shownKeys(WidgetTester tester, String prefix) {
    final tiles = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix));
    final keyed = [for (final e in tiles.evaluate()) ((e.widget.key! as ValueKey<String>).value, tester.getTopLeft(find.byWidget(e.widget)).dy)];
    keyed.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final k in keyed) k.$1];
  }

  group('names A→Z, apartment numbers as numbers', () {
    test('"3 Avi" before "12 Dana", before "112 Avi"; case and digits read as a person reads them', () {
      final names = ['12 Dana', '112 Avi', '3 Avi', 'avi', 'Avi 2', 'Avi 10', '12 dana', 'דנה 4', '4 דנה'];
      names.sort(peopleNameOrder);
      expect(names, ['3 Avi', '4 דנה', '12 Dana', '12 dana', '112 Avi', 'avi', 'Avi 2', 'Avi 10', 'דנה 4']);
    });

    test('the owner first; equal names keep the verifier\'s order', () {
      final sorted = peopleSorted<(String, bool)>(
        const [('12 Dana', false), ('3 Avi', false), ('Zed', true), ('12 Dana', false)],
        (x) => x.$1,
        first: (x) => x.$2,
      );
      expect(sorted.map((x) => x.$1), ['Zed', '3 Avi', '12 Dana', '12 Dana']);
    });
  });

  testWidgets('250 people: a count in each heading; the owner first, then A→Z', (tester) async {
    await open(tester, tall: true);
    expect(heading('waiting'), findsNothing, reason: 'no phone waits');
    expect(find.text('Invited · 30'), findsOneWidget);
    await scrollTo(tester, heading('links'));
    expect(find.text('Links · 5'), findsOneWidget, reason: 'live links only; New link not counted');
    await scrollTo(tester, heading('members'));
    expect(find.text('Members · 250'), findsOneWidget);
    final members = shownKeys(tester, 'people-member-');
    expect(members.first, 'people-member-owner');
    // The rest by apartment: the first three residents shown are in apartments 1, 1 and 2…
    final names = [
      for (final k in members.skip(1))
        verifier.memberList.firstWhere((m) => 'people-member-${m.person}' == k).name!,
    ];
    final numbers = [for (final n in names) int.parse(n.split(' ').first)];
    expect(numbers, orderedEquals([...numbers]..sort()), reason: 'apartments in order: "3 …" before "12 …"');
    await scrollTo(tester, heading('ended'));
    expect(find.text('Ended links · 40'), findsOneWidget);
  });

  testWidgets('links newest first, as the verifier sends them; the ended ones last, counted', (tester) async {
    await open(tester, tall: true);
    await scrollTo(tester, heading('links'));
    expect(shownKeys(tester, 'people-link-live'), ['people-link-live0', 'people-link-live1', 'people-link-live2', 'people-link-live3', 'people-link-live4']);
    await scrollTo(tester, heading('ended'));
    final ended = shownKeys(tester, 'people-link-ended');
    expect(ended.length, greaterThan(5));
    expect(ended, [for (var i = 0; i < ended.length; i++) 'people-link-ended$i'], reason: 'newest first, as sent');
  });

  testWidgets('"Links" with no live link has no count, and New link is under it', (tester) async {
    verifier.linkList = [for (final l in verifier.linkList) if (l.pressesLeft == 0) l];
    await open(tester, tall: true);
    await scrollTo(tester, heading('links'));
    expect(find.text('Links'), findsOneWidget);
    expect(find.byKey(const Key('people-link-new')), findsOneWidget);
  });

  testWidgets('the list is built as it scrolls: the last person isn\'t built at first', (tester) async {
    await open(tester);
    final last = verifier.memberList.reduce((a, b) => peopleNameOrder(a.name!, b.name!) >= 0 ? a : b);
    expect(find.byKey(ValueKey('people-member-${last.person}')), findsNothing);
    expect(find.byKey(const ValueKey('people-member-p200')), findsNothing);
    await scrollTo(tester, find.byKey(ValueKey('people-member-${last.person}')));
    expect(find.byKey(ValueKey('people-member-${last.person}')), findsOneWidget);
  });

  testWidgets('Hebrew: the members heading is "אנשים", with its count', (tester) async {
    await open(tester, locale: const Locale('he'), tall: true);
    await scrollTo(tester, heading('members'));
    expect(find.text('אנשים · 250'), findsOneWidget);
    expect(find.text('חיפוש'), findsOneWidget, reason: 'the search hint');
  });

  group('the search field', () {
    testWidgets('hidden at 10 rows, shown at 11; New link doesn\'t count', (tester) async {
      verifier
        ..memberList = _people(5)
        ..inviteList = verifier.inviteList.take(2).toList()
        ..linkList = [...verifier.linkList.take(2), ...verifier.linkList.skip(5).take(1)];
      await open(tester);
      expect(find.byKey(const Key('people-link-new')), findsOneWidget);
      expect(search, findsNothing, reason: '5 + 2 + 2 + 1 = 10 rows');
      verifier.inviteList = [
        ...verifier.inviteList,
        PeopleInvite(id: 'x', name: '7 Extra', contact: 'e***@m***.com', expires: DateTime(2026, 12, 20)),
      ];
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(search, findsOneWidget, reason: '11 rows');
    });

    testWidgets('it stays on screen while the list scrolls', (tester) async {
      await open(tester);
      final at = tester.getTopLeft(search);
      await tester.drag(list, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(search), at);
      expect(find.byKey(const Key('people-home-name')), findsNothing, reason: 'the list did scroll');
    });

    testWidgets('"12" filters every section: people, invites and links by their names; New link hides', (tester) async {
      verifier.linkList = [
        ...verifier.linkList,
        PeopleLink(id: 'l12', gate: 'g1', label: 'Plumber 12', expires: DateTime.now().add(const Duration(days: 1)), pressesLeft: 1),
      ];
      await open(tester, tall: true);
      await tester.enterText(search, '12');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-link-new')), findsNothing);
      expect(find.byKey(const ValueKey('people-link-l12')), findsOneWidget);
      expect(find.byKey(const ValueKey('people-link-live0')), findsNothing);
      expect(find.text('Links · 1'), findsOneWidget, reason: 'the count of what matched');
      // Invites named "212 Guest …" only.
      expect(shownKeys(tester, 'people-invite-i'), ['people-invite-i12']);
      for (final k in shownKeys(tester, 'people-member-')) {
        final name = verifier.memberList.firstWhere((m) => 'people-member-${m.person}' == k).name!;
        expect(name, contains('12'), reason: '"12" anywhere: "12 Dana", "112 Avi"');
      }
      expect(shownKeys(tester, 'people-link-ended'), ['people-link-ended12'], reason: '"Cleaner 12"');
      expect(find.text('Ended links · 1'), findsOneWidget);
    });

    testWidgets('waiting phones: A→Z with apartment numbers as numbers, and "12" filters them too', (tester) async {
      PeopleMember waits(String id, String name) => PeopleMember(person: id, name: name, phones: [PeopleMemberPhone(phone: 'ph-$id', approved: false)]);
      verifier.memberList = [...verifier.memberList, waits('w1', '40 Rina'), waits('w2', '112 Dov'), waits('w3', '3 Rina'), waits('w4', '12 Dov')];
      await open(tester, tall: true);
      expect(find.text('Waiting · 4'), findsOneWidget);
      expect(shownKeys(tester, 'people-waiting-'), ['people-waiting-ph-w3', 'people-waiting-ph-w4', 'people-waiting-ph-w1', 'people-waiting-ph-w2']);
      await tester.enterText(search, '12');
      await tester.pumpAndSettle();
      expect(shownKeys(tester, 'people-waiting-'), ['people-waiting-ph-w4', 'people-waiting-ph-w2'], reason: '"12 Dov" and "112 Dov"');
      expect(find.text('Waiting · 2'), findsOneWidget, reason: 'the count of what matched');
      await tester.enterText(search, 'rina');
      await tester.pumpAndSettle();
      expect(shownKeys(tester, 'people-waiting-'), ['people-waiting-ph-w3', 'people-waiting-ph-w1']);
      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(heading('waiting'), findsNothing);
    });

    testWidgets('an invite by its name, never its masked address; no case', (tester) async {
      await open(tester, tall: true);
      await tester.enterText(search, 'm***');
      await tester.pumpAndSettle();
      expect(shownKeys(tester, 'people-invite-i'), isEmpty);
      expect(find.byKey(const Key('people-search-none')), findsOneWidget);
      await tester.enterText(search, 'guest NOA');
      await tester.pumpAndSettle();
      expect(shownKeys(tester, 'people-invite-i'), ['people-invite-i2', 'people-invite-i12', 'people-invite-i22']);
      expect(heading('members'), findsNothing);
      expect(heading('links'), findsNothing, reason: 'Links hides too when nothing under it matches');
    });

    testWidgets('a link by its label', (tester) async {
      await open(tester, tall: true);
      await tester.enterText(search, 'courier 3');
      await tester.pumpAndSettle();
      expect(shownKeys(tester, 'people-link-live'), ['people-link-live3']);
      expect(shownKeys(tester, 'people-link-ended'), isEmpty);
      expect(find.text('Links · 1'), findsOneWidget);
    });

    testWidgets('nothing matches: one line, Nobody found; × brings the whole list back', (tester) async {
      await open(tester, tall: true);
      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Nobody found'), findsOneWidget);
      for (final key in ['waiting', 'invited', 'links', 'members', 'ended']) {
        expect(heading(key), findsNothing);
      }
      await tester.tap(find.byKey(const Key('people-search-clear')));
      await tester.pumpAndSettle();
      expect(find.text('Nobody found'), findsNothing);
      expect(find.text('Invited · 30'), findsOneWidget);
      expect(find.byKey(const Key('people-search-clear')), findsNothing);
      await scrollTo(tester, heading('links'));
      expect(find.byKey(const Key('people-link-new')), findsOneWidget);
    });
  });
}

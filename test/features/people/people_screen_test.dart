import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/data/database/database.dart';
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/data/repositories/connection_repo.dart' show connectionsStreamProvider;
import 'package:zigdash/features/gates/gates_providers.dart' show gateAtHomeProvider;
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_link_screen.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _home = '0123456789abcdef';

final _stamp = DateTime(2026, 12, 13);

/// The hub as ZigDash has it: its name is the one offered for the Home.
Connection _hub(String id, String name) => Connection(
      transport: ConnectionTransport.mqtt,
      id: id,
      name: name,
      host: 'h',
      port: 1883,
      protocol: MqttProtocol.tcp,
      keepAliveSeconds: 60,
      autoConnect: true,
      createdAt: _stamp,
      updatedAt: _stamp,
    );

/// The verifier's owner routes, as the screen uses them.
class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  final calls = <String>[];
  var memberList = <PeopleMember>[
    const PeopleMember(person: 'p1', name: 'Gil', role: 'owner'),
    PeopleMember(person: 'p2', name: 'Dana', phones: [
      const PeopleMemberPhone(phone: 'a1', model: 'Pixel 8', approved: true),
      PeopleMemberPhone(phone: 'a2', model: 'Galaxy S24', signedInAt: DateTime(2026, 12, 4, 9, 30), approved: false),
    ]),
  ];
  var inviteList = <PeopleInvite>[
    PeopleInvite(id: 'i1', name: 'Noa', contact: 'n***@g***.com', expires: DateTime(2026, 12, 6, 18, 0)),
  ];
  PeopleCall answer = PeopleCall.ok;
  PeopleCall list = PeopleCall.ok;

  /// Set: the next members call answers with the list as it was asked, once this completes.
  Completer<void>? holdNextMembers;

  @override
  Future<(PeopleCall, List<PeopleMember>)> members(String home) async {
    calls.add('members $home');
    final (r, asked) = (list, list == PeopleCall.ok ? memberList : const <PeopleMember>[]);
    final hold = holdNextMembers;
    holdNextMembers = null;
    await hold?.future;
    return (r, asked);
  }

  @override
  Future<(PeopleCall, List<PeopleInvite>)> invites(String home) async =>
      (list, list == PeopleCall.ok ? inviteList : const <PeopleInvite>[]);

  /// The Home's People gates, as `GET /v1/people/home` lists them.
  var gateList = const [PeopleGate(key: 'g1', name: 'Front'), PeopleGate(key: 'g2', name: 'Back')];

  /// The Home's name as the verifier lists it; a name it takes is listed,
  /// unless [listsName] is false (a list asked before the name landed).
  String? homeName;
  var listsName = true;

  /// The name as the verifier keeps it (cleaned).
  String Function(String) keepsAs = (name) => name;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    calls.add('homes');
    return (PeopleCall.ok, [PeopleHome(home: _home, role: 'owner', name: homeName, gates: gateList)], 0);
  }

  var linkList = <PeopleLink>[
    PeopleLink(id: 'l1', gate: 'g1', label: 'Courier', expires: DateTime.now().add(const Duration(days: 1)), pressesLeft: 1),
    PeopleLink(id: 'l2', gate: 'g2', label: 'Cleaner', expires: DateTime.now().add(const Duration(days: 1)), pressesLeft: 2, revoked: true),
  ];

  @override
  Future<(PeopleCall, List<PeopleLink>)> links(String home) async =>
      (list, list == PeopleCall.ok ? linkList : const <PeopleLink>[]);

  PeopleLinkMade made = PeopleLinkMade.made;

  /// Set: making a link waits for it.
  Completer<void>? holdLink;

  @override
  Future<(PeopleLinkMade, String?)> makeLink(String home,
      {required String gate, required String label, required int days, required int presses}) async {
    calls.add('link $home $gate $label $days $presses');
    await holdLink?.future;
    if (made != PeopleLinkMade.made) return (made, null);
    linkList = [
      PeopleLink(id: 'l3', gate: gate, label: label, expires: DateTime.now().add(Duration(days: days)), pressesLeft: presses),
      ...linkList,
    ];
    return (made, 'https://relay.zigdash.app/l/abc');
  }

  /// Set: a revoke is refused for too many this hour.
  var revokeHourly = false;

  @override
  Future<(PeopleCall, bool)> revokeLink(String id) async {
    calls.add('revoke $id');
    if (revokeHourly) return (PeopleCall.tooMany, true);
    if (answer == PeopleCall.ok) {
      linkList = [
        for (final l in linkList)
          l.id == id ? PeopleLink(id: l.id, gate: l.gate, label: l.label, expires: l.expires, pressesLeft: l.pressesLeft, revoked: true) : l,
      ];
    }
    return (answer, false);
  }

  /// Set: a Home rename waits for it.
  Completer<void>? holdName;

  /// Set: a Home rename fails on this phone.
  Object? nameError;

  @override
  Future<PeopleCall> setHomeName(String home, String name) async {
    calls.add('home name $home $name');
    await holdName?.future;
    if (nameError case final e?) throw e;
    if (answer == PeopleCall.ok && listsName) homeName = keepsAs(name);
    return answer;
  }

  /// Set: decisions wait for it.
  Completer<void>? hold;

  @override
  Future<PeopleCall> decidePhone(String home, String phone, {required bool approve}) async {
    calls.add('${approve ? 'approve' : 'reject'} $home $phone');
    await hold?.future;
    if (answer == PeopleCall.ok) {
      memberList = [
        for (final m in memberList)
          PeopleMember(person: m.person, name: m.name, role: m.role, phones: [
            for (final p in m.phones)
              if (p.phone != phone) p else if (approve) PeopleMemberPhone(phone: p.phone, model: p.model, approved: true),
          ]),
      ];
    }
    return answer;
  }

  @override
  Future<PeopleCall> renameMember(String home, String person, String name) async {
    calls.add('rename $home $person $name');
    if (answer == PeopleCall.ok) {
      memberList = [for (final m in memberList) m.person == person ? PeopleMember(person: m.person, name: name, role: m.role, phones: m.phones) : m];
    }
    return answer;
  }

  @override
  Future<PeopleCall> removeMember(String home, String person) async {
    calls.add('remove $home $person');
    if (answer == PeopleCall.ok) memberList = [for (final m in memberList) if (m.person != person) m];
    return answer;
  }

  PeopleInvited invited = PeopleInvited.sent;

  /// Set: an invite waits for it.
  Completer<void>? holdInvite;

  @override
  Future<PeopleInvited> invite(String home, String name, String contact, {bool byNumber = false}) async {
    calls.add('invite $home $name $contact${byNumber ? ' number' : ''}');
    await holdInvite?.future;
    if (invited == PeopleInvited.sent) {
      inviteList = [...inviteList, PeopleInvite(id: 'i2', name: name, contact: 'y***@m***.com', expires: DateTime(2026, 12, 7))];
    }
    return invited;
  }

  @override
  Future<PeopleCall> cancelInvite(String id) async {
    calls.add('cancel $id');
    if (answer == PeopleCall.ok) inviteList = [for (final i in inviteList) if (i.id != id) i];
    return answer;
  }
}

void main() {
  late SharedPreferences prefs;
  late _Verifier verifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    verifier = _Verifier();
  });

  Future<void> open(
    WidgetTester tester, {
    String? name = 'Beach house',
    String? hub = 'Home hub',
    Future<void>? hubRead,
    Stream<List<Connection>>? hubs,
    bool tall = false,
  }) async {
    if (tall) {
      // Every list on screen at once, the links last.
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleClientProvider.overrideWithValue(verifier),
        // Away: no line about gates that can't be shared (people_screen_no_gate_test).
        gateAtHomeProvider.overrideWith((ref, _) => false),
        connectionsStreamProvider.overrideWith(
          (ref) =>
              hubs ??
              () async* {
                await hubRead;
                yield [if (hub != null) _hub('c1', hub), _hub('c2', 'Next door')];
              }(),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PeopleScreen(home: _home, connectionId: 'c1', name: name),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the Home\'s name, then Waiting, Invited, Links, Members and Ended links, with counts', (tester) async {
    await open(tester, tall: true);
    expect(find.text('Beach house'), findsOneWidget);
    double top(String key) => tester.getTopLeft(find.byKey(ValueKey('people-heading-$key'))).dy;
    final order = ['waiting', 'invited', 'links', 'members', 'ended'];
    for (var i = 1; i < order.length; i++) {
      expect(top(order[i - 1]), lessThan(top(order[i])), reason: '${order[i - 1]} before ${order[i]}');
    }
    expect(find.text('Waiting · 1'), findsOneWidget);
    expect(find.text('Invited · 1'), findsOneWidget);
    expect(find.text('Links · 1'), findsOneWidget, reason: 'live links only; New link not counted');
    expect(find.text('Members · 2'), findsOneWidget);
    expect(find.text('Ended links · 1'), findsOneWidget);
    expect(find.byKey(const Key('people-search')), findsNothing, reason: 'a short list has no search');
    final waiting = find.byKey(const ValueKey('people-waiting-a2'));
    expect(find.descendant(of: waiting, matching: find.text('Dana')), findsOneWidget);
    expect(find.descendant(of: waiting, matching: find.text('Says: Galaxy S24')), findsOneWidget);
    expect(find.descendant(of: waiting, matching: find.text(DateFormat.MMMd('en').add_Hm().format(DateTime(2026, 12, 4, 9, 30)))),
        findsOneWidget, reason: 'next to the sign-in time');
    expect(find.byKey(const ValueKey('people-waiting-a1')), findsNothing, reason: 'approved already');
    expect(find.byKey(const ValueKey('people-member-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('people-member-p2')), findsOneWidget);
    expect(find.text('Owner'), findsOneWidget);
    final invite = find.byKey(const ValueKey('people-invite-i1'));
    expect(find.descendant(of: invite, matching: find.text('Noa')), findsOneWidget);
    expect(find.descendant(of: invite, matching: find.textContaining('n***@g***.com')), findsOneWidget);
  });

  testWidgets('no name yet: asked for', (tester) async {
    await open(tester, name: null);
    expect(find.text('Name this home'), findsOneWidget);
  });

  testWidgets('rename the Home', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('people-home-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-name-field')), ' Sea house ');
    await tester.tap(find.byKey(const Key('people-name-save')));
    await tester.pumpAndSettle();
    expect(verifier.calls, contains('home name $_home Sea house'));
    expect(find.text('Sea house'), findsOneWidget);
  });

  testWidgets('rename the Home on its way: no other change until it\'s answered', (tester) async {
    await open(tester);
    verifier.holdName = Completer<void>();
    await tester.tap(find.byKey(const Key('people-home-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-name-field')), 'Sea house');
    await tester.tap(find.byKey(const Key('people-name-save')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('people-approve-a2'))).onPressed, isNull);
    expect(tester.widget<TextButton>(find.byKey(const ValueKey('people-reject-a2'))).onPressed, isNull);
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('people-invite-cancel-i1'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('people-home-name')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-name-field')), findsNothing, reason: 'no second rename');
    verifier.holdName!.complete();
    await tester.pumpAndSettle();
    expect(verifier.calls.where((c) => c.startsWith('home name')), ['home name $_home Sea house']);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('people-approve-a2'))).onPressed, isNotNull);
  });

  testWidgets('rename the Home refused: the old name stays, said', (tester) async {
    await open(tester);
    verifier.answer = PeopleCall.refused;
    await tester.tap(find.byKey(const Key('people-home-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-name-field')), 'Sea house');
    await tester.tap(find.byKey(const Key('people-name-save')));
    await tester.pumpAndSettle();
    expect(find.text('Beach house'), findsOneWidget);
    expect(find.text("That didn't work. Try again."), findsOneWidget);
  });

  testWidgets('a long model: one line, cut, the time still shown', (tester) async {
    verifier.memberList = [
      PeopleMember(person: 'p3', name: 'Tal', phones: [
        PeopleMemberPhone(phone: 'b1', model: 'Your bank ' * 4, signedInAt: DateTime(2026, 12, 4, 9, 30), approved: false),
      ]),
    ];
    await open(tester);
    final model = tester.widget<Text>(find.byKey(const ValueKey('people-waiting-model-b1')));
    expect(model.data, 'Says: ${'Your bank ' * 4}');
    expect((model.maxLines, model.softWrap, model.overflow), (1, false, TextOverflow.ellipsis));
    expect(find.text(DateFormat.MMMd('en').add_Hm().format(DateTime(2026, 12, 4, 9, 30))), findsOneWidget);
  });

  testWidgets('approve a waiting phone: asked first, naming the person and the model', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('people-approve-a2')));
    await tester.pumpAndSettle();
    expect(find.text("Let Dana's phone (Galaxy S24) open your gates?"), findsOneWidget);
    expect(verifier.calls.where((c) => c.startsWith('approve')), isEmpty, reason: 'not before yes');
    await tester.tap(find.byKey(const Key('people-approve-yes')));
    await tester.pumpAndSettle();
    expect(verifier.calls, contains('approve $_home a2'));
    expect(find.byKey(const ValueKey('people-waiting-a2')), findsNothing);
    expect(find.text('Waiting'), findsNothing);
  });

  testWidgets('approve, then cancel: nothing sent, the phone still waits', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('people-approve-a2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(verifier.calls.where((c) => c.startsWith('approve')), isEmpty);
    expect(find.byKey(const ValueKey('people-waiting-a2')), findsOneWidget);
  });

  testWidgets('a phone with no model: asked without one', (tester) async {
    verifier.memberList = [
      const PeopleMember(person: 'p3', name: 'Tal', phones: [PeopleMemberPhone(phone: 'b1', approved: false)]),
    ];
    await open(tester);
    expect(find.textContaining('Says'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('people-approve-b1')));
    await tester.pumpAndSettle();
    expect(find.text("Let Tal's phone open your gates?"), findsOneWidget);
  });

  testWidgets('a double tap sends once', (tester) async {
    await open(tester);
    verifier.hold = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('people-approve-a2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('people-approve-yes')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('people-approve-a2')), warnIfMissed: false);
    await tester.tap(find.byKey(const ValueKey('people-reject-a2')), warnIfMissed: false);
    verifier.hold!.complete();
    await tester.pumpAndSettle();
    expect(verifier.calls.where((c) => c.startsWith('approve') || c.startsWith('reject')), ['approve $_home a2']);
  });

  testWidgets('a change on its way: a person isn\'t opened', (tester) async {
    await open(tester, tall: true);
    verifier.hold = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('people-reject-a2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('people-member-p2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-name-field')), findsNothing);
    verifier.hold!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('reject a waiting phone: one tap', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('people-reject-a2')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(verifier.calls, contains('reject $_home a2'));
    expect(find.byKey(const ValueKey('people-waiting-a2')), findsNothing);
  });

  testWidgets('approve not reached: said, the phone still waits', (tester) async {
    await open(tester);
    verifier.answer = PeopleCall.unreachable;
    await tester.tap(find.byKey(const ValueKey('people-approve-a2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('people-approve-yes')));
    await tester.pumpAndSettle();
    expect(find.text("ZigDash can't be reached. Try again."), findsOneWidget);
    expect(find.byKey(const ValueKey('people-waiting-a2')), findsOneWidget);
  });

  testWidgets('rename a person', (tester) async {
    await open(tester, tall: true);
    await tester.tap(find.byKey(const ValueKey('people-member-p2')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-name-field')), 'Dana R');
    await tester.tap(find.byKey(const Key('people-name-save')));
    await tester.pumpAndSettle();
    expect(verifier.calls, contains('rename $_home p2 Dana R'));
    expect(find.descendant(of: find.byKey(const ValueKey('people-member-p2')), matching: find.text('Dana R')), findsOneWidget);
  });

  testWidgets('remove a person: asked first', (tester) async {
    await open(tester, tall: true);
    await tester.tap(find.byKey(const ValueKey('people-member-p2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('people-remove')));
    await tester.pumpAndSettle();
    expect(find.text('Remove Dana?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('people-remove-yes')));
    await tester.pumpAndSettle();
    expect(verifier.calls, contains('remove $_home p2'));
    expect(find.byKey(const ValueKey('people-member-p2')), findsNothing);
  });

  testWidgets('remove, then no: nothing sent', (tester) async {
    await open(tester, tall: true);
    await tester.tap(find.byKey(const ValueKey('people-member-p2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('people-remove')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(verifier.calls.where((c) => c.startsWith('remove')), isEmpty);
    expect(find.byKey(const ValueKey('people-member-p2')), findsOneWidget);
  });

  testWidgets('the owner can\'t be removed', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('people-member-p1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-name-field')), findsOneWidget);
    expect(find.byKey(const Key('people-remove')), findsNothing);
  });

  testWidgets('cancel an invite', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('people-invite-cancel-i1')));
    await tester.pumpAndSettle();
    expect(verifier.calls, contains('cancel i1'));
    expect(find.byKey(const ValueKey('people-invite-i1')), findsNothing);
    expect(find.text('Invited'), findsNothing);
  });

  testWidgets('not reached: said; a pull asks again', (tester) async {
    verifier.list = PeopleCall.unreachable;
    await open(tester);
    expect(find.byKey(const Key('people-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('people-member-p1')), findsNothing);
    verifier.list = PeopleCall.ok;
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-error')), findsNothing);
    expect(find.byKey(const ValueKey('people-member-p1')), findsOneWidget);
    expect(verifier.calls.where((c) => c.startsWith('members')).length, 2);
  });

  testWidgets('the lists not reached on a pull: cleared, the error shown', (tester) async {
    await open(tester);
    verifier.list = PeopleCall.unreachable;
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('people-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('people-waiting-a2')), findsNothing);
    expect(find.byKey(const ValueKey('people-approve-a2')), findsNothing);
    expect(find.byKey(const ValueKey('people-member-p2')), findsNothing);
    expect(find.byKey(const ValueKey('people-invite-i1')), findsNothing);
  });

  testWidgets('an older answer never overwrites a newer one', (tester) async {
    await open(tester);
    // A pull asks; its answer (Dana still there) comes late.
    final stale = verifier.holdNextMembers = Completer<void>();
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(verifier.calls.where((c) => c.startsWith('members')).length, 2);
    // Meanwhile Dana leaves and a cancel asks again: that answer comes first.
    verifier.memberList = [for (final m in verifier.memberList) if (m.person != 'p2') m];
    await tester.tap(find.byKey(const ValueKey('people-invite-cancel-i1')));
    await tester.pump();
    await tester.pump();
    expect(verifier.calls.where((c) => c.startsWith('members')).length, 3);
    expect(find.byKey(const ValueKey('people-member-p2')), findsNothing);
    stale.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('people-member-p2')), findsNothing, reason: 'the late answer is dropped');
    expect(find.byKey(const ValueKey('people-waiting-a2')), findsNothing);
  });

  group('invite', () {
    Future<void> toEmail(WidgetTester tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('people-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-add-name')), ' Yael ');
      await tester.tap(find.byKey(const Key('people-add-next')));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byKey(const Key('people-add-email')));
      expect(field.keyboardType, TextInputType.emailAddress);
      expect(field.decoration?.hintText, isNull);
      await tester.enterText(find.byKey(const Key('people-add-email')), 'yael@mail.com');
    }

    testWidgets('sent: back to the list with the invite in it', (tester) async {
      await toEmail(tester);
      await tester.tap(find.byKey(const Key('people-add-send')));
      await tester.pumpAndSettle();
      expect(verifier.calls, contains('invite $_home Yael yael@mail.com'));
      expect(find.byKey(const Key('people-add-email')), findsNothing);
      expect(find.byKey(const ValueKey('people-invite-i2')), findsOneWidget);
    });

    testWidgets('a double tap on Send: one invite', (tester) async {
      await toEmail(tester);
      verifier.holdInvite = Completer<void>();
      await tester.tap(find.byKey(const Key('people-add-send')));
      // Again before the screen shows it busy, and from the keyboard.
      await tester.tap(find.byKey(const Key('people-add-send')));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      verifier.holdInvite!.complete();
      await tester.pumpAndSettle();
      expect(verifier.calls.where((c) => c.startsWith('invite')), ['invite $_home Yael yael@mail.com']);
    });

    testWidgets('no name: not on to the address', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('people-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-add-next')));
      await tester.pumpAndSettle();
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.byKey(const Key('people-add-email')), findsNothing);
    });

    const said = {
      PeopleInvited.member: 'Already in this home',
      PeopleInvited.tooMany: 'Too many invites today',
      PeopleInvited.later: 'Try again later',
      PeopleInvited.sendDown: "Can't send the invite right now",
      PeopleInvited.badEmail: 'Enter an email address',
      PeopleInvited.unreachable: "ZigDash can't be reached. Try again.",
    };
    for (final MapEntry(:key, :value) in said.entries) {
      testWidgets('$key: said under the address, which stays', (tester) async {
        verifier.invited = key;
        await toEmail(tester);
        await tester.tap(find.byKey(const Key('people-add-send')));
        await tester.pumpAndSettle();
        expect(find.text(value), findsOneWidget);
        expect(find.byKey(const Key('people-add-email')), findsOneWidget);
        expect(find.text('yael@mail.com'), findsOneWidget);
      });
    }

    testWidgets('a refused name: back to the name, said', (tester) async {
      verifier.invited = PeopleInvited.badName;
      await toEmail(tester);
      await tester.tap(find.byKey(const Key('people-add-send')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-add-name')), findsOneWidget);
      expect(find.text('Enter a name'), findsOneWidget);
    });

    testWidgets('back from the address: the name again, not out', (tester) async {
      await toEmail(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-add-name')), findsOneWidget);
      expect(verifier.calls.where((c) => c.startsWith('invite')), isEmpty);
    });
  });

  group('links', () {
    ListTile tile(WidgetTester tester, String id) => tester.widget<ListTile>(find.byKey(ValueKey('people-link-$id')));

    Future<void> toDetails(WidgetTester tester) async {
      await open(tester, tall: true);
      await tester.tap(find.byKey(const Key('people-link-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('people-link-gate-g2')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-link-label')), ' Courier 2 ');
    }

    testWidgets('listed: a live one with what\'s left, an ended one greyed', (tester) async {
      await open(tester, tall: true);
      expect(find.text('Links · 1'), findsOneWidget);
      expect(find.text('Ended links · 1'), findsOneWidget);
      final live = find.byKey(const ValueKey('people-link-l1'));
      expect(find.descendant(of: live, matching: find.text('Courier')), findsOneWidget);
      expect(find.descendant(of: live, matching: find.textContaining('Front · 1 press left · Until ')), findsOneWidget);
      expect(tile(tester, 'l1').enabled, isTrue);
      expect(find.byKey(const ValueKey('people-link-revoke-l1')), findsOneWidget);
      final ended = find.byKey(const ValueKey('people-link-l2'));
      expect(find.descendant(of: ended, matching: find.text('Back · Ended')), findsOneWidget);
      expect(tile(tester, 'l2').enabled, isFalse);
      expect(find.byKey(const ValueKey('people-link-revoke-l2')), findsNothing);
    });

    testWidgets('used up or expired: ended too', (tester) async {
      final past = DateTime.now().subtract(const Duration(minutes: 1));
      verifier.linkList = [
        PeopleLink(id: 'l4', gate: 'g1', label: 'Used', expires: DateTime.now().add(const Duration(days: 1)), pressesLeft: 0),
        PeopleLink(id: 'l5', gate: 'g1', label: 'Old', expires: past, pressesLeft: 1),
      ];
      await open(tester, tall: true);
      expect(tile(tester, 'l4').enabled, isFalse);
      expect(tile(tester, 'l5').enabled, isFalse);
      expect(find.byKey(const ValueKey('people-link-revoke-l4')), findsNothing);
      expect(find.byKey(const ValueKey('people-link-revoke-l5')), findsOneWidget,
          reason: 'expired by this phone\'s clock only: the verifier\'s may be behind');
    });

    testWidgets('revoke: asked first, then ended', (tester) async {
      await open(tester, tall: true);
      await tester.tap(find.byKey(const ValueKey('people-link-revoke-l1')));
      await tester.pumpAndSettle();
      expect(find.text('Revoke Courier?'), findsOneWidget);
      expect(verifier.calls.where((c) => c.startsWith('revoke')), isEmpty, reason: 'not before yes');
      await tester.tap(find.byKey(const Key('people-link-revoke-yes')));
      await tester.pumpAndSettle();
      expect(verifier.calls, contains('revoke l1'));
      expect(tile(tester, 'l1').enabled, isFalse);
    });

    testWidgets('revoke, then cancel: nothing sent', (tester) async {
      await open(tester, tall: true);
      await tester.tap(find.byKey(const ValueKey('people-link-revoke-l1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(verifier.calls.where((c) => c.startsWith('revoke')), isEmpty);
      expect(tile(tester, 'l1').enabled, isTrue);
    });

    const revokeSaid = {
      PeopleCall.refused: "That didn't work. Try again.",
      PeopleCall.unreachable: "ZigDash can't be reached. Try again.",
      PeopleCall.tooMany: 'Wait a moment',
      PeopleCall.signedOut: 'Signed out. Sign in again',
    };
    for (final MapEntry(:key, :value) in revokeSaid.entries) {
      testWidgets('revoke $key: said, the link still live', (tester) async {
        await open(tester, tall: true);
        verifier.answer = key;
        await tester.tap(find.byKey(const ValueKey('people-link-revoke-l1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('people-link-revoke-yes')));
        await tester.pumpAndSettle();
        expect(find.text(value), findsOneWidget);
        expect(tile(tester, 'l1').enabled, isTrue);
      });
    }

    testWidgets('revoke over the hour\'s limit: said so', (tester) async {
      await open(tester, tall: true);
      verifier.revokeHourly = true;
      await tester.tap(find.byKey(const ValueKey('people-link-revoke-l1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-link-revoke-yes')));
      await tester.pumpAndSettle();
      expect(find.text('Too many links this hour'), findsOneWidget);
      expect(tile(tester, 'l1').enabled, isTrue);
    });

    testWidgets('changes don\'t ask for the gates again; a pull and New link do', (tester) async {
      await open(tester, tall: true);
      expect(verifier.calls.where((c) => c == 'homes').length, 1);
      await tester.tap(find.byKey(const ValueKey('people-link-revoke-l1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-link-revoke-yes')));
      await tester.pumpAndSettle();
      expect(verifier.calls.where((c) => c == 'homes').length, 1);
      await tester.fling(find.byType(ListView), const Offset(0, 800), 1000);
      await tester.pumpAndSettle();
      expect(verifier.calls.where((c) => c == 'homes').length, 2);
      await tester.tap(find.byKey(const Key('people-link-new')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(verifier.calls.where((c) => c == 'homes').length, 3);
    });

    for (final (why, share) in [
      ('no share sheet', () async => false),
      ('the share sheet failing', () async => throw PlatformException(code: 'x')),
    ]) {
      testWidgets('$why: the link copied', (tester) async {
        final saved = shareLink;
        addTearDown(() => shareLink = saved);
        shareLink = (text, title) => share();
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
          return null;
        });
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
        await toDetails(tester);
        await tester.tap(find.byKey(const Key('people-link-make')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('people-link-share')));
        await tester.pumpAndSettle();
        expect(copied, 'https://relay.zigdash.app/l/abc');
        expect(find.text('Link copied'), findsOneWidget);
      });
    }

    testWidgets('no People gates and no links: no Links list', (tester) async {
      verifier.gateList = const [];
      verifier.linkList = [];
      await open(tester, tall: true);
      expect(find.text('Links'), findsNothing);
      expect(find.byKey(const Key('people-link-new')), findsNothing);
    });

    testWidgets('no People gates: the old links, no New link', (tester) async {
      verifier.gateList = const [];
      await open(tester, tall: true);
      expect(find.byKey(const ValueKey('people-link-l1')), findsOneWidget);
      expect(find.byKey(const Key('people-link-new')), findsNothing);
    });

    testWidgets('new: gate, label, days and presses; then the link to share', (tester) async {
      final shared = <(String, String)>[];
      final saved = shareLink;
      addTearDown(() => shareLink = saved);
      shareLink = (text, title) async {
        shared.add((text, title));
        return true;
      };
      await open(tester, tall: true);
      await tester.tap(find.byKey(const Key('people-link-new')));
      await tester.pumpAndSettle();
      expect(find.text('Which gate?'), findsOneWidget);
      expect(find.byKey(const ValueKey('people-link-gate-g1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('people-link-gate-g2')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-link-label')), ' Courier 2 ');
      final days1 = tester.widget<ChoiceChip>(find.byKey(const ValueKey('people-link-days-1')));
      final presses1 = tester.widget<ChoiceChip>(find.byKey(const ValueKey('people-link-presses-1')));
      expect((days1.selected, presses1.selected), (true, true), reason: 'one day, one press by default');
      expect(find.byKey(const ValueKey('people-link-days-8')), findsNothing);
      expect(find.byKey(const ValueKey('people-link-presses-10')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('people-link-days-3')));
      await tester.tap(find.byKey(const ValueKey('people-link-presses-2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('people-link-make')));
      await tester.pumpAndSettle();
      expect(verifier.calls, contains('link $_home g2 Courier 2 3 2'));
      expect(find.text('https://relay.zigdash.app/l/abc'), findsOneWidget);
      expect(find.text('Anyone with this link can open the gate'), findsOneWidget);
      expect(find.text('Send it by WhatsApp or SMS, not email'), findsOneWidget);
      await tester.tap(find.byKey(const Key('people-link-share')));
      await tester.pump();
      expect(shared, [('https://relay.zigdash.app/l/abc', 'Share')]);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('people-link-l3')), findsOneWidget, reason: 'back to the list with the link in it');
      expect(find.descendant(of: find.byKey(const ValueKey('people-link-l3')), matching: find.textContaining('Back · 2 presses left')),
          findsOneWidget);
    });

    testWidgets('one People gate: no choice', (tester) async {
      verifier.gateList = const [PeopleGate(key: 'g1', name: 'Front')];
      await open(tester, tall: true);
      await tester.tap(find.byKey(const Key('people-link-new')));
      await tester.pumpAndSettle();
      expect(find.text('Which gate?'), findsNothing);
      await tester.enterText(find.byKey(const Key('people-link-label')), 'Courier');
      await tester.tap(find.byKey(const Key('people-link-make')));
      await tester.pumpAndSettle();
      expect(verifier.calls, contains('link $_home g1 Courier 1 1'));
    });

    testWidgets('back from the details: the gates again, not out', (tester) async {
      await toDetails(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Which gate?'), findsOneWidget);
    });

    testWidgets('a label with other characters: said, not sent', (tester) async {
      await toDetails(tester);
      await tester.enterText(find.byKey(const Key('people-link-label')), 'Hi!');
      await tester.tap(find.byKey(const Key('people-link-make')));
      await tester.pumpAndSettle();
      expect(find.text('Letters, digits and spaces'), findsOneWidget);
      expect(verifier.calls.where((c) => c.startsWith('link')), isEmpty);
    });

    testWidgets('a double tap on Make link: one link', (tester) async {
      await toDetails(tester);
      verifier.holdLink = Completer<void>();
      await tester.tap(find.byKey(const Key('people-link-make')));
      await tester.tap(find.byKey(const Key('people-link-make')));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      verifier.holdLink!.complete();
      await tester.pumpAndSettle();
      expect(verifier.calls.where((c) => c.startsWith('link')).length, 1);
    });

    const said = {
      PeopleLinkMade.badLabel: 'Letters, digits and spaces',
      PeopleLinkMade.notPeopleGate: "This gate isn't open to People",
      PeopleLinkMade.offline: "The hub can't be reached",
      PeopleLinkMade.tooManyLive: 'Too many live links',
      PeopleLinkMade.tooMany: 'Too many links this hour',
      PeopleLinkMade.wait: 'Wait a moment',
      PeopleLinkMade.unreachable: "ZigDash can't be reached. Try again.",
      PeopleLinkMade.signedOut: 'Signed out. Sign in again',
      PeopleLinkMade.refused: "That didn't work. Try again.",
    };
    for (final MapEntry(:key, :value) in said.entries) {
      testWidgets('$key: said, the details stay', (tester) async {
        verifier.made = key;
        await toDetails(tester);
        await tester.tap(find.byKey(const Key('people-link-make')));
        await tester.pumpAndSettle();
        expect(find.text(value), findsOneWidget);
        expect(find.text(' Courier 2 '), findsOneWidget, reason: 'the label kept');
        expect(find.byKey(const Key('people-link-share')), findsNothing);
      });
    }
  });

  group("the Home's name at the first Invite (people-navigation.md, change 5)", () {
    final invite = find.byKey(const Key('people-add'));
    final ask = find.byType(AlertDialog);
    final field = find.byKey(const Key('people-name-field'));
    final save = find.byKey(const Key('people-name-save'));
    final form = find.byKey(const Key('people-add-name'));
    Finder cancel() => find.descendant(of: ask, matching: find.text('Cancel'));
    Iterable<String> named() => verifier.calls.where((c) => c.startsWith('home name'));

    Future<void> tapInvite(WidgetTester tester) async {
      await tester.tap(invite);
      await tester.pumpAndSettle();
    }

    /// Back from the form to People.
    Future<void> back(WidgetTester tester) async {
      Navigator.of(tester.element(form)).pop();
      await tester.pumpAndSettle();
    }

    testWidgets("no name: asked first, filled in with the hub's name cut at 40 characters, the emoji at the cut whole", (tester) async {
      await open(tester, name: null, hub: '${'a' * 39}🏠 by the sea');
      await tapInvite(tester);
      expect(find.descendant(of: ask, matching: find.text('Home name')), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, '${'a' * 39}🏠');
      expect(form, findsNothing, reason: 'not before the name');
      expect(named(), isEmpty, reason: 'nothing sent before Save');
      expect(prefs.getBool(peopleNameAskedKey(_home)), isTrue, reason: 'kept as asked');
    });

    testWidgets("the hub's name as ZigDash has it now: renamed since, the new name", (tester) async {
      final hubs = StreamController<List<Connection>>();
      addTearDown(hubs.close);
      await open(tester, name: null, hubs: hubs.stream);
      // Alive, as the app's home screen keeps it.
      ProviderScope.containerOf(tester.element(find.byType(PeopleScreen))).listen(connectionsStreamProvider, (_, _) {});
      hubs.add([_hub('c1', 'Old hub')]);
      await tester.pump();
      hubs.add([_hub('c1', 'Garden hub')]);
      await tester.pump();
      await tapInvite(tester);
      expect(tester.widget<TextField>(field).controller!.text, 'Garden hub');
    });

    testWidgets("no hub's name to offer: an empty field", (tester) async {
      await open(tester, name: null, hub: null);
      await tapInvite(tester);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    });

    testWidgets('Save: the name sent, then Invite; People shows it', (tester) async {
      await open(tester, name: null, hub: 'Beach house');
      await tapInvite(tester);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(named(), ['home name $_home Beach house']);
      expect(form, findsOneWidget);
      await back(tester);
      expect(find.text('Beach house'), findsOneWidget);
      expect(find.text('Name this home'), findsNothing);
    });

    testWidgets('Save: People then shows the name as the verifier kept it', (tester) async {
      verifier.keepsAs = (name) => name.replaceAll('\u200b', '');
      await open(tester, name: null);
      await tapInvite(tester);
      await tester.enterText(field, 'Beach\u200bhouse');
      await tester.tap(save);
      await tester.pumpAndSettle();
      await back(tester);
      expect(find.text('Beachhouse'), findsOneWidget);
    });

    testWidgets('the name on its way: + shows it, and nothing else starts', (tester) async {
      await open(tester, name: null);
      verifier.holdName = Completer<void>();
      await tapInvite(tester);
      await tester.tap(save);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('people-add-working')), findsOneWidget);
      expect(find.descendant(of: invite, matching: find.byIcon(Icons.add)), findsNothing, reason: 'the spinner takes the icon\'s place');
      expect(find.descendant(of: invite, matching: find.text('Invite')), findsOneWidget);
      expect(tester.widget<FloatingActionButton>(invite).onPressed, isNull);
      await tester.tap(find.byKey(const Key('people-home-name')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(field, findsNothing, reason: 'no rename while the name is on its way');
      verifier.holdName!.complete();
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
      expect(named(), ['home name $_home Home hub']);
    });

    testWidgets('a name the list brings while the ask is open stays: nothing sent', (tester) async {
      await open(tester, name: null);
      await tapInvite(tester);
      verifier.homeName = 'Sea house';
      await ProviderScope.containerOf(tester.element(find.byType(PeopleScreen))).read(peopleHomesProvider.notifier).refresh();
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(named(), isEmpty);
      expect(form, findsOneWidget);
      await back(tester);
      expect(find.text('Sea house'), findsOneWidget);
    });

    testWidgets('Back on the ask is Cancel: nothing sent, Invite all the same', (tester) async {
      await open(tester, name: null);
      await tapInvite(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(ask, findsNothing);
      expect(named(), isEmpty);
      expect(form, findsOneWidget);
    });

    testWidgets("the hubs' list not coming: the ask after 2 s, with an empty field", (tester) async {
      final never = StreamController<List<Connection>>();
      addTearDown(never.close);
      await open(tester, name: null, hubs: never.stream);
      await tester.tap(invite);
      await tester.pump(const Duration(seconds: 1));
      expect(ask, findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(ask, findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    });

    testWidgets('Cancel: nothing sent, Invite all the same', (tester) async {
      await open(tester, name: null);
      await tapInvite(tester);
      await tester.tap(cancel());
      await tester.pumpAndSettle();
      expect(named(), isEmpty);
      expect(form, findsOneWidget);
    });

    const said = {
      PeopleCall.refused: "That didn't work. Try again.",
      PeopleCall.unreachable: "ZigDash can't be reached. Try again.",
    };
    for (final MapEntry(:key, :value) in said.entries) {
      testWidgets('${key.name}: said, then Invite', (tester) async {
        verifier.answer = key;
        await open(tester, name: null);
        await tapInvite(tester);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(named(), ['home name $_home Home hub']);
        expect(find.text(value), findsOneWidget);
        expect(form, findsOneWidget);
      });
    }

    testWidgets('this phone failing on the way: said as refused, then Invite, and People not left busy', (tester) async {
      verifier.nameError = StateError('keystore');
      await open(tester, name: null);
      await tapInvite(tester);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text("That didn't work. Try again."), findsOneWidget);
      expect(form, findsOneWidget);
      await back(tester);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('people-approve-a2'))).onPressed, isNotNull);
    });

    testWidgets('asked once: a second Invite opens the form at once', (tester) async {
      await open(tester, name: null);
      await tapInvite(tester);
      await tester.tap(cancel());
      await tester.pumpAndSettle();
      await back(tester);
      await tapInvite(tester);
      expect(ask, findsNothing);
      expect(form, findsOneWidget);
      expect(named(), isEmpty);
    });

    testWidgets('asked before on this phone: a People screen opened later does not ask', (tester) async {
      await prefs.setBool(peopleNameAskedKey(_home), true);
      await open(tester, name: null);
      await tapInvite(tester);
      expect(ask, findsNothing);
      expect(form, findsOneWidget);
    });

    testWidgets('a named Home never asks', (tester) async {
      await open(tester);
      await tapInvite(tester);
      expect(ask, findsNothing);
      expect(form, findsOneWidget);
      expect(prefs.getBool(peopleNameAskedKey(_home)), isNull);
    });

    testWidgets('opened with no name: the name from the refreshed list, and no ask at Invite', (tester) async {
      verifier.homeName = 'Sea house';
      await open(tester, name: null);
      expect(find.text('Sea house'), findsOneWidget);
      await tapInvite(tester);
      expect(ask, findsNothing);
      expect(form, findsOneWidget);
    });

    testWidgets('opened with no name while this phone already lists one: that name, and no ask', (tester) async {
      await prefs.setString('people_homes', jsonEncode([const PeopleHome(home: _home, role: 'owner', name: 'Sea house').toJson()]));
      verifier.homeName = 'Sea house';
      await open(tester, name: null);
      expect(find.text('Sea house'), findsOneWidget);
      await tapInvite(tester);
      expect(ask, findsNothing);
      expect(form, findsOneWidget);
    });

    testWidgets('another screen over People while the name is on its way: no form over it', (tester) async {
      await open(tester, name: null);
      verifier.holdName = Completer<void>();
      await tapInvite(tester);
      await tester.tap(save);
      await tester.pump();
      Navigator.of(tester.element(find.byType(PeopleScreen))).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('elsewhere'))));
      await tester.pumpAndSettle();
      verifier.holdName!.complete();
      await tester.pumpAndSettle();
      expect(find.text('elsewhere'), findsOneWidget);
      expect(form, findsNothing);
    });

    testWidgets('Save: People shows the name before the list has it', (tester) async {
      verifier.listsName = false;
      await open(tester, name: null, hub: 'Beach house');
      await tapInvite(tester);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await back(tester);
      expect(find.text('Beach house'), findsOneWidget);
    });

    testWidgets('a second tap of +: one ask, which stays until answered', (tester) async {
      final hubRead = Completer<void>();
      await open(tester, name: null, hubRead: hubRead.future);
      await tester.tap(invite);
      await tester.pump();
      // Again while the hub's name is read, before the ask shows.
      await tester.tap(invite);
      await tester.pump();
      hubRead.complete();
      await tester.pumpAndSettle();
      expect(ask, findsOneWidget);
      // Where + was is the ask's barrier now.
      await tester.tapAt(tester.getCenter(invite));
      await tester.pumpAndSettle();
      expect(ask, findsOneWidget);
      expect(form, findsNothing);
      await tester.tap(cancel());
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
    });
  });
}

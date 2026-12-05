import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_screen.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations.dart';

const _home = '0123456789abcdef';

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
    PeopleInvite(id: 'i1', name: 'Noa', number: '+97250*****67', expires: DateTime(2026, 12, 6, 18, 0)),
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

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async => (PeopleCall.ok, const <PeopleHome>[], 0);

  /// Set: a Home rename waits for it.
  Completer<void>? holdName;

  @override
  Future<PeopleCall> setHomeName(String home, String name) async {
    calls.add('home name $home $name');
    await holdName?.future;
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
  Future<PeopleInvited> invite(String home, String name, String number) async {
    calls.add('invite $home $name $number');
    await holdInvite?.future;
    if (invited == PeopleInvited.sent) {
      inviteList = [...inviteList, PeopleInvite(id: 'i2', name: name, number: '+97250*****89', expires: DateTime(2026, 12, 7))];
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

  Future<void> open(WidgetTester tester, {String? name = 'Beach house'}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleClientProvider.overrideWithValue(verifier),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PeopleScreen(home: _home, name: name),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the Home\'s name, then Waiting, People and Invited', (tester) async {
    await open(tester);
    expect(find.text('Beach house'), findsOneWidget);
    expect(find.text('Waiting'), findsOneWidget);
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
    expect(find.descendant(of: invite, matching: find.textContaining('+97250*****67')), findsOneWidget);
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
    await open(tester);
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
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('people-member-p2')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('people-name-field')), 'Dana R');
    await tester.tap(find.byKey(const Key('people-name-save')));
    await tester.pumpAndSettle();
    expect(verifier.calls, contains('rename $_home p2 Dana R'));
    expect(find.descendant(of: find.byKey(const ValueKey('people-member-p2')), matching: find.text('Dana R')), findsOneWidget);
  });

  testWidgets('remove a person: asked first', (tester) async {
    await open(tester);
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
    await open(tester);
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
    Future<void> toNumber(WidgetTester tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('people-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-add-name')), ' Yael ');
      await tester.tap(find.byKey(const Key('people-add-next')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('people-add-number')), '052-9876543');
    }

    testWidgets('sent: back to the list with the invite in it', (tester) async {
      await toNumber(tester);
      await tester.tap(find.byKey(const Key('people-add-send')));
      await tester.pumpAndSettle();
      expect(verifier.calls, contains('invite $_home Yael 052-9876543'));
      expect(find.byKey(const Key('people-add-number')), findsNothing);
      expect(find.byKey(const ValueKey('people-invite-i2')), findsOneWidget);
    });

    testWidgets('a double tap on Send: one invite', (tester) async {
      await toNumber(tester);
      verifier.holdInvite = Completer<void>();
      await tester.tap(find.byKey(const Key('people-add-send')));
      // Again before the screen shows it busy, and from the keyboard.
      await tester.tap(find.byKey(const Key('people-add-send')));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      verifier.holdInvite!.complete();
      await tester.pumpAndSettle();
      expect(verifier.calls.where((c) => c.startsWith('invite')), ['invite $_home Yael 052-9876543']);
    });

    testWidgets('no name: not on to the number', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('people-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('people-add-next')));
      await tester.pumpAndSettle();
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.byKey(const Key('people-add-number')), findsNothing);
    });

    const said = {
      PeopleInvited.member: 'Already in this home',
      PeopleInvited.tooMany: 'Too many invites today',
      PeopleInvited.smsDown: "Can't send texts right now",
      PeopleInvited.badNumber: 'Enter an Israeli mobile number (05…).',
      PeopleInvited.unreachable: "ZigDash can't be reached. Try again.",
    };
    for (final MapEntry(:key, :value) in said.entries) {
      testWidgets('$key: said under the number, which stays', (tester) async {
        verifier.invited = key;
        await toNumber(tester);
        await tester.tap(find.byKey(const Key('people-add-send')));
        await tester.pumpAndSettle();
        expect(find.text(value), findsOneWidget);
        expect(find.byKey(const Key('people-add-number')), findsOneWidget);
        expect(find.text('052-9876543'), findsOneWidget);
      });
    }

    testWidgets('a refused name: back to the name, said', (tester) async {
      verifier.invited = PeopleInvited.badName;
      await toNumber(tester);
      await tester.tap(find.byKey(const Key('people-add-send')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-add-name')), findsOneWidget);
      expect(find.text('Enter a name'), findsOneWidget);
    });

    testWidgets('back from the number: the name again, not out', (tester) async {
      await toNumber(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('people-add-name')), findsOneWidget);
      expect(verifier.calls.where((c) => c.startsWith('invite')), isEmpty);
    });
  });
}

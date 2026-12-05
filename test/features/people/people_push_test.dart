import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/alerts/alert_push.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_notice.dart';
import 'package:zigdash/features/people/people_push.dart';
import 'package:zigdash/l10n/app_localizations.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';
import 'package:zigdash/l10n/app_localizations_en.dart';

const _a = '0123456789abcdef';
const _reg = PushRegistration(endpoint: 'https://fcm.googleapis.com/fcm/send/x', p256dh: 'pk', auth: 'au');

class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  PeopleSession? signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
  String? key = 'vapid1';
  (PeopleCall, List<PeopleHome>, int) homesAnswer = (PeopleCall.ok, const [], 0);
  final calls = <String>[];

  @override
  Future<PeopleSession?> session() async => signedIn;

  @override
  Future<String?> pushKey() async => key;

  @override
  Future<PeopleCall> registerPush({required String endpoint, required String p256dh, required String auth}) async {
    calls.add('register $endpoint $p256dh $auth');
    return PeopleCall.ok;
  }

  @override
  Future<PeopleCall> dropPush() async {
    calls.add('drop');
    return PeopleCall.ok;
  }

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async => homesAnswer;
}

/// UnifiedPush as People uses it: a registration arrives on [endpoints].
class _Channel extends PeoplePushChannel {
  _Channel(this.prefs);
  final SharedPreferences prefs;
  final calls = <String>[];
  final _endpoints = StreamController<PushRegistration>.broadcast();
  PushRegistration? held;
  var pushable = true;

  /// Set: no endpoint ever comes back (permission denied, no push service).
  var registerDrops = false;

  @override
  Future<bool> get usable async => pushable;

  @override
  Future<bool> askPermission() async {
    calls.add('permission');
    return true;
  }

  @override
  Future<void> register(String key) async {
    calls.add('register $key');
    if (registerDrops) return;
    held = _reg;
    _endpoints.add(_reg);
  }

  @override
  Future<void> unregister() async {
    calls.add('unregister');
    held = null;
  }

  @override
  PushRegistration? registration(SharedPreferences prefs) => held;

  @override
  Stream<PushRegistration> get endpoints => _endpoints.stream;
}

void main() {
  late SharedPreferences prefs;
  late _Verifier verifier;
  late _Channel channel;
  late ProviderContainer c;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    verifier = _Verifier();
    channel = _Channel(prefs);
    c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      peopleClientProvider.overrideWithValue(verifier),
      peoplePushChannelProvider.overrideWithValue(channel),
    ]);
  });
  tearDown(() => c.dispose());

  Future<void> idle() => Future<void>.delayed(Duration.zero);

  group('registration', () {
    test('signed in: registered with the verifier\'s key, then sent once', () async {
      await c.read(peoplePushProvider).sync();
      await idle();
      expect(channel.calls, ['permission', 'register vapid1']);
      expect(verifier.calls, ['register ${_reg.endpoint} pk au']);
      // The next start: the verifier holds it already.
      await c.read(peoplePushProvider).sync();
      await idle();
      expect(channel.calls, hasLength(2));
      expect(verifier.calls, hasLength(1));
    });

    test('approved again while a sync runs: still sent again after it', () async {
      final push = c.read(peoplePushProvider);
      await push.sync();
      await idle();
      expect(verifier.calls, hasLength(1));
      final first = push.sync();
      final second = push.sync(again: true);
      await Future.wait([first, second]);
      await idle();
      expect(verifier.calls, hasLength(2));
    });

    test('permission asked once, also when no registration came', () async {
      channel.registerDrops = true;
      await c.read(peoplePushProvider).sync();
      await c.read(peoplePushProvider).sync();
      await idle();
      expect(channel.calls, ['permission', 'register vapid1', 'register vapid1']);
    });

    test('not signed in, push off on the verifier, or no push here: nothing', () async {
      verifier.signedIn = null;
      await c.read(peoplePushProvider).sync();
      verifier.signedIn = const PeopleSession(phone: 'ph1', person: 'p1');
      verifier.key = null;
      await c.read(peoplePushProvider).sync();
      verifier.key = 'vapid1';
      channel.pushable = false;
      await c.read(peoplePushProvider).sync();
      await idle();
      expect(channel.calls, isEmpty);
      expect(verifier.calls, isEmpty);
    });

    test('the verifier\'s key changed: registered again, no second permission ask', () async {
      await c.read(peoplePushProvider).sync();
      await idle();
      verifier.key = 'vapid2';
      await c.read(peoplePushProvider).sync();
      await idle();
      expect(channel.calls, ['permission', 'register vapid1', 'register vapid2']);
      expect(verifier.calls, hasLength(2));
    });

    test('another phone id (signed in again): sent again', () async {
      await c.read(peoplePushProvider).sync();
      await idle();
      verifier.signedIn = const PeopleSession(phone: 'ph2', person: 'p1');
      await c.read(peoplePushProvider).sync();
      await idle();
      expect(verifier.calls, hasLength(2));
    });

    test('approved again where it waited: sent again', () async {
      SharedPreferences.setMockInitialValues({
        'people_homes': jsonEncode([const PeopleHome(home: _a, pending: true).toJson()]),
      });
      prefs = await SharedPreferences.getInstance();
      c.dispose();
      c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        peopleClientProvider.overrideWithValue(verifier),
        peoplePushChannelProvider.overrideWithValue(channel),
      ]);
      await c.read(peoplePushProvider).sync();
      await idle();
      expect(verifier.calls, hasLength(1));
      // Still waiting: nothing.
      verifier.homesAnswer = (PeopleCall.ok, const [PeopleHome(home: _a, pending: true)], 0);
      await c.read(peopleHomesProvider.notifier).refresh();
      await idle();
      expect(verifier.calls, hasLength(1));
      verifier.homesAnswer = (PeopleCall.ok, const [PeopleHome(home: _a)], 0);
      await c.read(peopleHomesProvider.notifier).refresh();
      await idle();
      expect(verifier.calls, hasLength(2));
    });

    test('forget: the verifier told when asked, the registration gone', () async {
      await c.read(peoplePushProvider).sync();
      await idle();
      await c.read(peoplePushProvider).forget(tell: true);
      expect(verifier.calls.last, 'drop');
      expect(channel.calls.last, 'unregister');
      // Signed in again later: registered anew.
      await c.read(peoplePushProvider).sync();
      await idle();
      expect(channel.calls.last, 'register vapid1');
      await c.read(peoplePushProvider).forget();
      expect(verifier.calls.where((v) => v == 'drop'), hasLength(1));
    });
  });

  group('notices', () {
    final l10n = AppLocalizationsEn();
    // As AlertPush.showPeople does before the text.
    setUpAll(initializeDateFormatting);
    String? text(Map<String, Object?> j) =>
        PeoplePushNotice.decode(jsonEncode({'v': 1, 'home': _a, 'at': 1700000000000, ...j}))?.text(l10n);

    test('the four kinds, short', () {
      expect(text({'kind': 'phone_waiting', 'name': 'Dana', 'model': 'Pixel 9'}), "Dana's new phone waits for approval");
      expect(text({'kind': 'phone_waiting', 'name': null}), 'A new phone waits for approval');
      expect(text({'kind': 'invite_accepted', 'name': 'Dana'}), 'Dana accepted your invite');
      expect(text({'kind': 'invite_accepted'}), 'Your invite was accepted');
      expect(text({'kind': 'link_used', 'label': 'Courier', 'gate': 'Front', 'result': 'ok'}), 'Courier opened Front');
      expect(text({'kind': 'link_used', 'label': 'Courier', 'gate': 'Front', 'result': 'unconfirmed'}),
          'Courier pressed Front, not confirmed');
      expect(text({'kind': 'link_used', 'result': 'refused'}), "A link couldn't open Gate");
      expect(text({'kind': 'move_pending', 'effective': DateTime(2026, 12, 12).millisecondsSinceEpoch}),
          "The home's owner changes on Dec 12");
      expect(text({'kind': 'move_pending'}), "The home's owner changes soon");
    });

    test('move_pending: an owner move and the owner\'s new phone worded apart', () {
      final effective = DateTime(2026, 12, 12).millisecondsSinceEpoch;
      expect(text({'kind': 'move_pending', 'move': 'owner', 'effective': effective}), "The home's owner changes on Dec 12");
      expect(text({'kind': 'move_pending', 'move': 'phone', 'effective': effective}),
          "A new phone is being added as the owner's on Dec 12");
      expect(text({'kind': 'move_pending', 'move': 'phone'}), "A new phone is being added as the owner's soon");
      expect(text({'kind': 'move_pending', 'move': 'other', 'effective': effective}), "The home's owner changes on Dec 12");
    });

    test('anything else is not shown', () {
      expect(text({'kind': 'gate_open'}), isNull);
      expect(PeoplePushNotice.decode(jsonEncode({'v': 2, 'kind': 'link_used', 'home': _a})), isNull);
      expect(PeoplePushNotice.decode('not json'), isNull);
    });

    test('titled by the people Home\'s kept name', () async {
      SharedPreferences.setMockInitialValues({
        'people_homes': jsonEncode([const PeopleHome(home: _a, name: 'Building').toJson()]),
      });
      final p = await SharedPreferences.getInstance();
      expect(peopleHomeName(p, _a), 'Building');
      expect(peopleHomeName(p, 'fedcba9876543210'), isNull);
      expect(peopleHomeName(null, _a), isNull);
    });
  });

  testWidgets('a notice field is capped; a Home id outside the safe set is dropped', (tester) async {
    late AppLocalizations l10n;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (c) {
        l10n = AppLocalizations.of(c);
        return const SizedBox();
      }),
    ));
    final n = PeoplePushNotice(kind: 'invite_accepted', home: 'h', at: DateTime(2026), fields: {'name': 'x' * 500});
    expect(n.text(l10n).length, lessThan(100));
    expect(PeopleHome.fromJson({'home': '../setup', 'role': 'member'}), isNull);
    expect(PeopleHome.fromJson({'home': 'a/b', 'role': 'member'}), isNull);
    expect(PeopleHome.fromJson({'home': '0123456789abcdef', 'role': 'member'}), isNotNull);
  });
}

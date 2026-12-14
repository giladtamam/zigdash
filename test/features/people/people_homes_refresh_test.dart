// PeopleHomes.refresh and push (docs/design/people-polish.md, change 4): the
// refresh that ends a wait with Homes asks push to register again, read
// after the answer; one refresh at start while the phone waits; refreshes
// never join each other.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zigdash/features/people/people_client.dart';
import 'package:zigdash/features/people/people_homes.dart';
import 'package:zigdash/features/people/people_push.dart';
import 'package:zigdash/features/settings/providers/settings_controller.dart';

const _home = PeopleHome(home: 'theirs', gates: [PeopleGate(key: 'g1', name: 'Front')]);

class _Verifier extends PeopleClient {
  _Verifier() : super(const FlutterSecureStorage());

  var calls = 0;
  List<PeopleHome> has = const [];
  int waiting = 0;
  PeopleCall answer = PeopleCall.ok;

  /// Set: the answer waits for it.
  Completer<void>? hold;

  @override
  Future<(PeopleCall, List<PeopleHome>, int)> homes() async {
    calls++;
    final (r, h, w) = (answer, has, waiting);
    await hold?.future;
    return (r, h, w);
  }
}

class _Push extends PeoplePush {
  _Push(super.ref);
  final syncs = <bool>[];

  @override
  Future<void> sync({bool again = false}) async => syncs.add(again);
}

void main() {
  late SharedPreferences prefs;
  late _Verifier verifier;
  late ProviderContainer container;
  _Push? push;

  Future<void> make({bool waiting = false}) async {
    SharedPreferences.setMockInitialValues({if (waiting) 'people_waiting': true});
    prefs = await SharedPreferences.getInstance();
    verifier = _Verifier();
    push = null;
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      peopleClientProvider.overrideWithValue(verifier),
      peoplePushProvider.overrideWith((ref) => push = _Push(ref)),
    ]);
    addTearDown(container.dispose);
  }

  PeopleHomes homes() => container.read(peopleHomesProvider.notifier);

  test('the wait ends with Homes: push registers again, created by the refresh if it wasn\'t yet', () async {
    await make(waiting: true);
    verifier.has = const [_home];
    expect(push, isNull, reason: 'a cold start: nothing made push yet');
    await homes().refresh();
    expect(homes().waiting, isFalse);
    expect(container.read(peopleHomesProvider).single.home, 'theirs');
    expect(push!.syncs, [true]);
  });

  test('a Home kept as waiting comes back approved: push registers again', () async {
    await make();
    await prefs.setString('people_homes', '[{"home":"theirs","role":"member","gates":[],"pending":true}]');
    container.invalidate(peopleHomesProvider);
    expect(container.read(peopleHomesProvider).single.pending, isTrue);
    verifier.has = const [_home];
    await homes().refresh();
    expect(push!.syncs, [true]);
  });

  test('no flag, still waiting, or the wait ending with no Home: no new registration', () async {
    await make();
    verifier.has = const [_home];
    await homes().refresh();
    expect(push?.syncs ?? const [], isEmpty, reason: 'nothing was waiting');

    await make(waiting: true);
    verifier.waiting = 1;
    await homes().refresh();
    expect(homes().waiting, isTrue);
    expect(push?.syncs ?? const [], isEmpty, reason: 'still waiting');

    await make(waiting: true);
    await homes().refresh();
    expect(homes().waiting, isFalse, reason: 'nothing to wait for any more');
    expect(push?.syncs ?? const [], isEmpty, reason: 'no Home found');
  });

  test('the flag is read after the answer: a sign-out during the call asks nothing', () async {
    await make(waiting: true);
    verifier
      ..has = const [_home]
      ..hold = Completer<void>();
    final asked = homes().refresh();
    await homes().clear();
    verifier.hold!.complete();
    await asked;
    expect(push?.syncs ?? const [], isEmpty);
  });

  test('a refresh never joins a running one: each asks the verifier', () async {
    await make();
    verifier.hold = Completer<void>();
    final first = homes().refresh();
    final second = homes().refresh();
    verifier.hold!.complete();
    await Future.wait([first, second]);
    expect(verifier.calls, 2);
  });

  test('a refresh not answered: the kept list and the flag stay, nothing asked of push', () async {
    await make(waiting: true);
    verifier.answer = PeopleCall.unreachable;
    await homes().refresh();
    expect(homes().waiting, isTrue);
    expect(push?.syncs ?? const [], isEmpty);
  });

  group('at start', () {
    test('the flag set: one refresh; the Homes come back and push registers again', () async {
      await make(waiting: true);
      verifier.has = const [_home];
      await homes().refreshIfWaiting();
      expect(verifier.calls, 1);
      expect(container.read(peopleHomesProvider).single.home, 'theirs');
      expect(homes().waiting, isFalse);
      expect(push!.syncs, [true]);
    });

    test('the flag unset: no refresh', () async {
      await make();
      verifier.has = const [_home];
      await homes().refreshIfWaiting();
      expect(verifier.calls, 0);
      expect(container.read(peopleHomesProvider), isEmpty);
    });

    test('a refresh that throws stays quiet', () async {
      await make(waiting: true);
      verifier.hold = Completer<void>()..completeError(StateError('down'));
      await homes().refreshIfWaiting();
      expect(homes().waiting, isTrue);
    });
  });
}

/// ZigGate people: this phone's notices from the verifier (people P15;
/// relay/verifier/notices.mjs). One Web Push registration, made the way
/// Alerts makes its own (lib/alerts/alert_push.dart) but with the
/// verifier's key, is sent to `POST /v1/people/push`: at the start, after
/// sign-in, and again when this phone is approved again (the verifier drops
/// a phone's subscription when it is made to wait).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../alerts/alert_push.dart';
import '../settings/providers/settings_controller.dart'
    show sharedPreferencesProvider;
import 'people_client.dart';
import 'people_homes.dart';

/// The verifier's key the registration was made with.
const _keyKey = 'people.push.key';

/// What the verifier holds: `<phone> <endpoint>`.
const _sentKey = 'people.push.sent';

/// Notifications permission asked once, not at every start.
const _askedKey = 'people.push.asked';

/// Where People's registration is made: [AlertPush] on a phone.
class PeoplePushChannel {
  const PeoplePushChannel();

  Future<bool> get usable async =>
      AlertPush.available && await AlertPush.availability() == PushAvailability.push;
  Future<bool> askPermission() => AlertPush.askPermission();
  Future<void> register(String key) => AlertPush.registerPeople(key);
  Future<void> unregister() => AlertPush.unregisterPeople();
  PushRegistration? registration(SharedPreferences prefs) => AlertPush.peopleRegistration(prefs);
  Stream<PushRegistration> get endpoints => AlertPush.peopleEndpoints.stream;
}

final peoplePushChannelProvider = Provider<PeoplePushChannel>((ref) => const PeoplePushChannel());

class PeoplePush {
  PeoplePush(this._ref) {
    final sub = _channel.endpoints.listen((reg) => unawaited(_send(reg)));
    _ref.onDispose(sub.cancel);
    // Approved again where it waited: the verifier has no subscription now.
    _ref.listen<List<PeopleHome>>(peopleHomesProvider, (before, now) {
      final waited = {for (final h in before ?? const <PeopleHome>[]) if (h.pending) h.home};
      if (now.any((h) => !h.pending && waited.contains(h.home))) unawaited(sync(again: true));
    });
  }

  final Ref _ref;
  PeoplePushChannel get _channel => _ref.read(peoplePushChannelProvider);
  PeopleClient get _client => _ref.read(peopleClientProvider);
  SharedPreferences get _prefs => _ref.read(sharedPreferencesProvider);

  Future<void>? _syncing;
  var _again = false;

  /// Registers when signed in and not yet registered (or the verifier's key
  /// changed), and sends the registration when the verifier may not hold
  /// it, or [again]. One at a time; an [again] asked meanwhile runs after.
  Future<void> sync({bool again = false}) {
    _again |= again;
    return _syncing ??= _run().whenComplete(() => _syncing = null);
  }

  Future<void> _run() async {
    do {
      final again = _again;
      _again = false;
      await _sync(again);
    } while (_again);
  }

  Future<void> _sync(bool again) async {
    if (await _client.session() == null || !await _channel.usable) return;
    final key = await _client.pushKey();
    if (key == null) return;
    final reg = _channel.registration(_prefs);
    if (reg == null || _prefs.getString(_keyKey) != key) {
      if (reg == null && !(_prefs.getBool(_askedKey) ?? false)) {
        await _channel.askPermission();
        await _prefs.setBool(_askedKey, true);
      }
      await _prefs.setString(_keyKey, key);
      // The endpoint comes back on [PeoplePushChannel.endpoints].
      return _channel.register(key);
    }
    final s = await _client.session();
    if (again || s == null || _prefs.getString(_sentKey) != '${s.phone} ${reg.endpoint}') await _send(reg);
  }

  Future<void> _send(PushRegistration reg) async {
    final s = await _client.session();
    if (s == null) return;
    final r = await _client.registerPush(endpoint: reg.endpoint, p256dh: reg.p256dh, auth: reg.auth);
    if (r == PeopleCall.ok) await _prefs.setString(_sentKey, '${s.phone} ${reg.endpoint}');
  }

  /// No more notices: the verifier told when [tell] (sign-out; given up on
  /// after [within]), the registration on the phone gone; [all] (an account
  /// deleted): the permission asked forgotten too.
  Future<void> forget({bool tell = false, bool all = false, Duration within = const Duration(seconds: 4)}) async {
    if (tell) await _client.dropPush().timeout(within, onTimeout: () => PeopleCall.unreachable);
    await _channel.unregister();
    await _prefs.remove(_keyKey);
    await _prefs.remove(_sentKey);
    if (all) await _prefs.remove(_askedKey);
  }
}

final peoplePushProvider = Provider<PeoplePush>(PeoplePush.new);

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;

import '../data/database/database.dart' show Connection;
import '../data/database/tables/connections.dart';
import '../data/repositories/connection_repo.dart';
import '../features/onboarding/demo_service.dart' show isDemoConnection;
import '../features/pro/pro.dart';
import '../mqtt/home_address.dart';
import '../mqtt/mqtt_manager.dart';
import '../mqtt/mqtt_status.dart';
import '../mqtt/providers/mqtt_manager_provider.dart';
import 'founder.dart';
import 'relay_wire.dart';
import 'remote_home.dart';
import 'remote_seal.dart';
import 'z2m_seen.dart';

/// The relay's API (`relay/verifier`). A test build points elsewhere with
/// `--dart-define=ZIGDASH_RELAY_API=http://<host>:8787`.
const relayApi = String.fromEnvironment('ZIGDASH_RELAY_API', defaultValue: 'https://relay.zigdash.app');

/// A test relay (not the production one) accepts "test-pro-…" tokens.
bool get relayIsTest => relayApi != 'https://relay.zigdash.app';

/// Topic ZigDash Engine takes its relay login from (never retained).
const engineRemoteTopic = 'zigdash/remote/set';

enum RemoteSetupResult {
  ready,
  noPro,
  notAtHome,
  refused,
  unreachable,

  /// 409 `home_in_use`: this purchase's Home already has a phone. Nothing
  /// was changed; the person is asked before it is started over.
  homeInUse,

  /// Remote control is on at the relay and on this phone, and ZigDash
  /// Engine didn't say it took its login (a home on Zigbee2MQTT's page,
  /// docs/design/plus-all-z2m.md §1): "Reconnect hub" sends it again.
  hubNotReached,
}

/// What the relay said to a founder's code (founders-pass.md, the wire
/// contract): `POST /v1/homes` with `store: "founder"`.
enum FounderRedeemResult {
  ready,

  /// 402 `no_pass`: no such code.
  wrongCode,

  /// 409 `code_used`: entered before (and not this phone's lost answer).
  /// Any other 409 (the Home's phone limit) is [refused].
  used,

  /// 402 `deadline`: not entered by its date.
  deadline,

  /// 402 `revoked`: withdrawn.
  revoked,

  /// 429: too many tries from this network.
  tooMany,
  notAtHome,
  unreachable,
  refused,

  /// As [RemoteSetupResult.hubNotReached]: the pass is in, the hub wasn't
  /// heard taking its login.
  hubNotReached,
}

/// What the relay said to moving a founder's Home to a Pro purchase
/// (`POST /v1/homes/<id>/upgrade`).
enum FounderUpgradeResult {
  done,

  /// No Pro purchase on this phone, or 402 `no_purchase`.
  noPurchase,

  /// 409 `purchase_has_home`: that purchase already has a Home.
  taken,

  /// 409 `home_has_plan`: the Home has a valid plan from another purchase.
  hasPlan,

  /// 401: the relay doesn't take this phone's login.
  login,

  /// 404: the relay doesn't know the Home.
  notFound,

  /// 410 `deleted`.
  deleted,

  /// No answer: the only one tried again.
  unreachable,
  refused,
}

/// What the relay said to binding a Home to this phone's Plus
/// (`POST /v1/homes/<id>/plan`, pro-subscription.md).
enum PlanPostResult {
  /// 200: the Home runs on this plan; its `{kind, expires_at}` are kept.
  done,

  /// 402 `no_plan` / `no_purchase`: the store says this purchase isn't valid.
  noPurchase,

  /// 409 `home_is_owner`: a Home of today's Pro, never changed.
  homeIsOwner,

  /// 409 `home_is_founder`: a founder's Home, never moved by the automatic post.
  homeIsFounder,

  /// 409 `home_has_plan`: the Home has a valid plan from another purchase.
  homeHasPlan,

  /// 409 `purchase_has_home`: this purchase already has another Home.
  purchaseHasHome,

  /// 401, 404 or 410: this phone's login, or the Home, is gone.
  gone,

  /// No answer, 503 (Plus switched off, or the store didn't answer the
  /// server) or another 5xx: try again later; never "locked".
  tryLater,
  refused,
}

/// The hash a purchase token is remembered by; the token itself is never
/// kept.
String planTokenHash(String token) => sha256.convert(utf8.encode(token)).toString();

/// One phone with remote access to a Home.
class RemotePhone {
  const RemotePhone({required this.username, required this.created, required this.thisPhone});
  final String username;
  final DateTime created;
  final bool thisPhone;
}

/// Sets remote control up for a Home, and turns it off (zigdash-3.0.md §5).
class RemoteSetup {
  RemoteSetup(
    this._store,
    this._managerOf, {
    HttpClient? http,
    Future<String?> Function()? purchaseToken,
    Future<ProPurchase?> Function()? purchase,
    String api = relayApi,
    String Function()? nonce,
    DateTime Function()? now,
  })  : _http = http ?? HttpClient(),
        _purchaseToken = purchaseToken,
        _purchase = purchase,
        _api = api,
        _nonce = nonce ?? newRedeemNonce,
        _now = now ?? DateTime.now;

  final RemoteHomeStore _store;
  final Future<MqttManager> Function(String connectionId) _managerOf;
  final HttpClient _http;
  final Future<String?> Function()? _purchaseToken;
  final Future<ProPurchase?> Function()? _purchase;
  final String _api;
  final String Function() _nonce;
  final DateTime Function() _now;

  Future<ProPurchase?> _askPurchase(String connectionId) async {
    ProPurchase? got;
    if (_purchase != null) {
      got = await _purchase();
    } else if (_purchaseToken != null) {
      final t = await _purchaseToken();
      got = t == null ? null : (token: t, product: null);
    } else {
      got = await proPurchase();
    }
    return got ?? (relayIsTest && kDebugMode ? (token: 'test-pro-$connectionId', product: null) : null);
  }

  Future<(int, Map<String, Object?>?)> _call(String method, String path,
      {Map<String, Object?>? body, RemoteHome? auth}) async {
    try {
      final req = await _http.openUrl(method, Uri.parse('$_api$path')).timeout(const Duration(seconds: 15));
      req.headers.contentType = ContentType.json;
      if (auth != null) {
        req.headers.set('Authorization', 'Basic ${base64.encode(utf8.encode('${auth.username}:${auth.password}'))}');
      }
      if (body != null) req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await res.transform(utf8.decoder).join();
      Map<String, Object?>? json;
      try {
        final d = jsonDecode(text);
        json = d is Map<String, Object?> ? d : {'list': d};
      } catch (_) {}
      return (res.statusCode, json);
    } catch (_) {
      return (0, null);
    }
  }

  /// At home, with Pro: the relay admits the Home, ZigDash Engine on the hub
  /// gets its login and a new key over the home network, this phone keeps
  /// its own login and the key. A new key cuts off every phone paired
  /// before, so the relay refuses ([RemoteSetupResult.homeInUse]) when the
  /// purchase's Home has one, until [startOver] says the person agreed
  /// (remote-setup-fix.md).
  Future<RemoteSetupResult> setUp(String connectionId, {bool startOver = false}) async {
    final mgr = await _managerOf(connectionId);
    if (!_mayHandOver(mgr)) return RemoteSetupResult.notAtHome;
    final bought = await _askPurchase(connectionId);
    if (bought == null) return RemoteSetupResult.noPro;
    final (status, body) = await _call(
      'POST',
      RelayRoute.homes,
      body: {
        RelayField.purchaseToken: bought.token,
        RelayField.store: proStore,
        if (bought.product != null) RelayField.product: bought.product,
        RelayField.startOver: startOver,
      },
    );
    // 503: Plus is switched off on the server, or the store didn't answer
    // it. "Try again later", never "you have no Plus".
    if (status == 0 || status == RelayStatus.tryLater) return RemoteSetupResult.unreachable;
    if (status == 402) return RemoteSetupResult.noPro;
    if (status == 409 && body?[RelayField.error] == RelayError.homeInUse) return RemoteSetupResult.homeInUse;
    if (status != 200 || body == null) return RemoteSetupResult.refused;
    final hub = body['hub'] as Map?;
    final phone = body['phone'] as Map?;
    final homeId = body['homeId'] as String?;
    if (hub == null || phone == null || homeId == null) return RemoteSetupResult.refused;
    final key = RemoteSeal.newKey();
    // Kept here first: if the message to the hub is lost, "Reconnect the
    // hub" sends this key again. The other way round, the hub could hold a
    // key no phone has.
    await _store.write(connectionId, RemoteHome(
      homeId: homeId, url: '${phone['url']}', username: '${phone['username']}', password: '${phone['password']}', key: key,
    ));
    await _keepAnswer(connectionId, body, bought.token);
    final told = await _handOver(mgr, jsonEncode({
      'url': hub['url'], 'homeId': homeId, 'username': hub['username'], 'password': hub['password'],
      'key': base64.encode(key),
    }));
    return told ? RemoteSetupResult.ready : RemoteSetupResult.hubNotReached;
  }

  /// Connected, and over a connection the Home's key may cross
  /// ([handOverAllowed]).
  static bool _mayHandOver(MqttManager mgr) =>
      mgr.isConnected && handOverAllowed(mgr.config, mgr.activeEndpoint);

  /// Hands a login with the Home's key to the hub, after the relay was
  /// asked: the connection is looked at again, since it can have dropped
  /// or moved to the relay meanwhile, where the key must not go (and where
  /// a page home has no door). False then, as when the hub didn't answer.
  static Future<bool> _handOver(MqttManager mgr, String payload) async =>
      _mayHandOver(mgr) && await _tellHub(mgr, payload);

  /// Hands [payload] to ZigDash Engine on [engineRemoteTopic]. On a page
  /// connection it goes through the door and the Engine's `ok` is waited
  /// for (2 s): the caller drops the connection right after. Elsewhere the
  /// broker has it (QoS 1). False when the page's Engine didn't answer.
  static Future<bool> _tellHub(MqttManager mgr, String payload) async {
    final door = mgr.pageDoor;
    if (door != null) return door.send(engineRemoteTopic, payload);
    mgr.publishRaw(engineRemoteTopic, payload, qos: mc.MqttQos.atLeastOnce);
    return true;
  }

  /// Keeps the `{kind, expires_at}` the relay answered a purchase with
  /// (`POST /v1/homes`, `/plan`, `/upgrade`), and for a plus Home that this
  /// phone itself bound it, with which token. False when the answer names
  /// no kind (a server from before Plus): nothing is guessed then.
  Future<bool> _keepAnswer(String connectionId, Map<String, Object?> body, String token) async {
    if (!body.containsKey(RelayField.kind)) return false;
    final s = FounderStatus.fromRelay(body, _now());
    try {
      await _store.writeFounder(connectionId, s);
      if (s.plus) {
        await _store.writePlanSent(connectionId, planTokenHash(token));
      } else {
        await _store.deletePlanSent(connectionId);
      }
    } catch (_) {
      // The status is a convenience: the relay is asked again later.
    }
    return true;
  }

  /// At home: a founder's code instead of a Pro purchase. The relay admits
  /// the Home for the pass, and the rest is [setUp]'s. The `redeem_nonce`
  /// is kept until the relay says yes, so a retry after a lost answer gets
  /// fresh logins for the same Home instead of "code already used". With
  /// [FounderRedeemResult.ready], the day the pass ends.
  Future<(FounderRedeemResult, DateTime?)> redeem(String connectionId, String code) async {
    final r = await _redeem(connectionId, code);
    if (r != FounderRedeemResult.ready && r != FounderRedeemResult.hubNotReached) return (r, null);
    return (r, (await _store.readFounder(connectionId))?.expiresAt);
  }

  Future<FounderRedeemResult> _redeem(String connectionId, String code) async {
    final mgr = await _managerOf(connectionId);
    if (!_mayHandOver(mgr)) return FounderRedeemResult.notAtHome;
    var nonce = await _store.readRedeemNonce(connectionId);
    if (nonce == null) {
      nonce = _nonce();
      await _store.writeRedeemNonce(connectionId, nonce);
    }
    final (status, body) = await _call('POST', '/v1/homes', body: {
      'store': 'founder',
      'purchaseToken': normaliseFounderCode(code),
      'redeem_nonce': nonce,
    });
    final error = body?['error'];
    switch (status) {
      case 0:
        return FounderRedeemResult.unreachable;
      case 402:
        return switch (error) {
          'deadline' => FounderRedeemResult.deadline,
          'revoked' => FounderRedeemResult.revoked,
          _ => FounderRedeemResult.wrongCode,
        };
      case 409:
        // `code_used`, or the Home is at its phone limit: the code is fine.
        return error == 'code_used' ? FounderRedeemResult.used : FounderRedeemResult.refused;
      case 429:
        return FounderRedeemResult.tooMany;
    }
    final hub = body?['hub'] as Map?;
    final phone = body?['phone'] as Map?;
    final homeId = body?['homeId'] as String?;
    if (status != 200 || hub == null || phone == null || homeId == null) return FounderRedeemResult.refused;
    final key = RemoteSeal.newKey();
    // Kept here first, as in [setUp].
    await _store.write(connectionId, RemoteHome(
      homeId: homeId, url: '${phone['url']}', username: '${phone['username']}', password: '${phone['password']}', key: key,
    ));
    await _store.writeFounder(connectionId, FounderStatus.fromRelay({...body!, 'kind': 'founder'}, _now()));
    final told = await _handOver(mgr, jsonEncode({
      'url': hub['url'], 'homeId': homeId, 'username': hub['username'], 'password': hub['password'],
      'key': base64.encode(key),
    }));
    // The relay said yes: the nonce goes, heard by the hub or not.
    await _store.deleteRedeemNonce(connectionId);
    return told ? FounderRedeemResult.ready : FounderRedeemResult.hubNotReached;
  }

  /// Asks the relay what the Home is (`GET /v1/homes/<id>`) and keeps the
  /// answer with the login. 410 is a deleted Home. Null without a login or
  /// an answer; a stored status then stands.
  Future<FounderStatus?> founderStatus(String connectionId) async {
    final home = await _store.read(connectionId);
    if (home == null) return null;
    final (status, body) = await _call('GET', RelayRoute.home(home.homeId), auth: home);
    if (status == 410) return _noteEnd(connectionId, deleted: true);
    if (status != 200 || body == null) return null;
    final s = FounderStatus.fromRelay(body, _now());
    await _store.writeFounder(connectionId, s);
    return s;
  }

  /// A 402 `pass_ended` / `plan_ended` or a 410 from a phone route: kept,
  /// so the Remote and Chat screens say so before asking again. A phone
  /// that kept nothing about the Home (a second phone, a restored login)
  /// asks the relay what the Home is instead of assuming a founder's pass;
  /// when the relay can't say, nothing is kept and the next call asks again.
  Future<FounderStatus?> _noteEnd(String connectionId, {bool deleted = false}) async {
    final old = await _store.readFounder(connectionId);
    if (old == null && !deleted) {
      final asked = await founderStatus(connectionId);
      if (asked == null || asked.deleted || asked.ended || !asked.timed) return asked;
      // The route said ended a moment before the status did: the route wins.
      final s = asked.copyWith(ended: true);
      await _store.writeFounder(connectionId, s);
      return s;
    }
    // A deleted Home is never kept as one People is offered for.
    final s = old == null
        ? FounderStatus(deleted: true, fetchedAt: _now())
        : old.copyWith(
            ended: deleted ? old.ended : true,
            deleted: deleted ? true : old.deleted,
            people: deleted ? false : null,
            fetchedAt: _now(),
          );
    await _store.writeFounder(connectionId, s);
    return s;
  }

  Future<void> _noteRefusal(String connectionId, int status, Map<String, Object?>? body) async {
    final error = body?[RelayField.error];
    if (status == 402 && (error == RelayError.passEnded || error == RelayError.planEnded)) {
      await _noteEnd(connectionId);
    }
    if (status == 410) await _noteEnd(connectionId, deleted: true);
  }

  /// Moves a founder's Home, or an ended plus Home, to this phone's
  /// purchase (today's Pro, or Plus): same Home, phones and Chat links.
  /// Only ever called after the person said so. A founder's Home goes
  /// through `/upgrade` as before; a plus Home through `/plan` (the server
  /// keeps the first as an alias of the second). What the relay answers
  /// the Home now is (`{kind, expires_at}`) is kept; an answer without a
  /// kind asks the relay, and only when that fails too is the Home taken
  /// for one of today's Pro, as it always was before Plus.
  Future<FounderUpgradeResult> upgrade(String connectionId) async {
    final home = await _store.read(connectionId);
    if (home == null) return FounderUpgradeResult.notFound;
    final bought = await _askPurchase(connectionId);
    if (bought == null) return FounderUpgradeResult.noPurchase;
    FounderStatus? kept;
    try {
      kept = await _store.readFounder(connectionId);
    } catch (_) {}
    final isPlan = kept?.plus == true;
    final route = isPlan ? RelayRoute.plan(home.homeId) : RelayRoute.upgrade(home.homeId);
    final (status, body) = await _call(
      'POST',
      route,
      body: {
        RelayField.purchaseToken: bought.token,
        RelayField.store: proStore,
        if (bought.product != null) RelayField.product: bought.product,
        if (isPlan) RelayField.upgrade: true,
      },
      auth: home,
    );
    switch (status) {
      case 200:
        if (body == null || !await _keepAnswer(connectionId, body, bought.token)) {
          if (await founderStatus(connectionId) == null) {
            await _store.writeFounder(connectionId, FounderStatus(people: kept?.people ?? false, fetchedAt: _now()));
          }
        }
        return FounderUpgradeResult.done;
      case 0:
        return FounderUpgradeResult.unreachable;
      case 401:
        return FounderUpgradeResult.login;
      case 402:
        return FounderUpgradeResult.noPurchase;
      case 404:
        return FounderUpgradeResult.notFound;
      case 409:
        switch (body?[RelayField.error]) {
          case RelayError.homeIsOwner:
            // Already a Home of today's Pro: nothing to move, nothing lost.
            await founderStatus(connectionId);
            return FounderUpgradeResult.done;
          case RelayError.homeHasPlan:
            // The Home runs on another purchase's plan: what the relay says
            // now replaces the ended plan this phone kept.
            await founderStatus(connectionId);
            return FounderUpgradeResult.hasPlan;
        }
        return FounderUpgradeResult.taken;
      case 410:
        await _noteEnd(connectionId, deleted: true);
        return FounderUpgradeResult.deleted;
    }
    // 429: the relay's hourly limit for this Home. Later, not refused.
    return status >= 500 || status == 429 ? FounderUpgradeResult.unreachable : FounderUpgradeResult.refused;
  }

  /// Binds the Home to this phone's Plus [token] (`POST /v1/homes/<id>/plan`).
  /// The automatic post ([PlanKeeper]) only: the caller has checked that
  /// the token is a Plus one and that this phone bound the Home before.
  Future<PlanPostResult> postPlan(String connectionId, String token) async {
    final home = await _store.read(connectionId);
    if (home == null) return PlanPostResult.gone;
    final (status, body) = await _call(
      'POST',
      RelayRoute.plan(home.homeId),
      body: {
        RelayField.store: RelayStore.play,
        RelayField.purchaseToken: token,
        RelayField.product: RelayProduct.plus,
      },
      auth: home,
    );
    switch (status) {
      case 200:
        if (body == null || !await _keepAnswer(connectionId, body, token)) await founderStatus(connectionId);
        return PlanPostResult.done;
      case 402:
        return PlanPostResult.noPurchase;
      case 409:
        return switch (body?[RelayField.error]) {
          RelayError.homeIsOwner => PlanPostResult.homeIsOwner,
          RelayError.homeIsFounder => PlanPostResult.homeIsFounder,
          RelayError.homeHasPlan => PlanPostResult.homeHasPlan,
          RelayError.purchaseHasHome => PlanPostResult.purchaseHasHome,
          _ => PlanPostResult.refused,
        };
      case 401 || 404:
        return PlanPostResult.gone;
      case 410:
        await _noteEnd(connectionId, deleted: true);
        return PlanPostResult.gone;
    }
    // 429: the relay's hourly limit for this Home. Later, not refused.
    return status == 0 || status == 429 || status >= 500 ? PlanPostResult.tryLater : PlanPostResult.refused;
  }

  /// The Home's phones on the relay, as this phone sees them; null when the
  /// relay can't be asked.
  Future<List<RemotePhone>?> phones(String connectionId) async {
    final home = await _store.read(connectionId);
    if (home == null) return null;
    final (status, body) = await _call('GET', '/v1/homes/${home.homeId}/phones', auth: home);
    await _noteRefusal(connectionId, status, body);
    if (status != 200 || body == null) return null;
    return [
      for (final p in (body['list'] as List? ?? const []))
        if (p is Map) RemotePhone(username: '${p['username']}', created: DateTime.fromMillisecondsSinceEpoch((p['created'] as num).toInt()), thisPhone: p['username'] == home.username),
    ]..sort((a, b) => a.created.compareTo(b.created));
  }

  /// A login for another phone of this Home, with the Home's key, for the
  /// QR code. Null when the relay refused (limit reached) or can't be asked.
  Future<RemoteHome?> newPhone(String connectionId) async {
    final home = await _store.read(connectionId);
    if (home == null) return null;
    final (status, body) = await _call('POST', '/v1/homes/${home.homeId}/phones', auth: home);
    await _noteRefusal(connectionId, status, body);
    final phone = body?['phone'] as Map?;
    if (status != 200 || phone == null) return null;
    return RemoteHome(homeId: home.homeId, url: '${phone['url']}', username: '${phone['username']}', password: '${phone['password']}', key: home.key);
  }

  /// Removes another phone from the relay (a lost or sold phone).
  Future<bool> removePhone(String connectionId, String username) async {
    final home = await _store.read(connectionId);
    if (home == null) return false;
    final (status, _) = await _call('DELETE', '/v1/homes/${home.homeId}/phones/$username', auth: home);
    return status == 200;
  }

  /// At home: a fresh hub login from the relay, handed to ZigDash Engine with
  /// the Home's existing key, so every paired phone keeps working.
  Future<RemoteSetupResult> reconnectHub(String connectionId) async {
    final home = await _store.read(connectionId);
    if (home == null) return RemoteSetupResult.refused;
    final mgr = await _managerOf(connectionId);
    if (!_mayHandOver(mgr)) return RemoteSetupResult.notAtHome;
    final (status, body) = await _call('POST', '/v1/homes/${home.homeId}/hub', auth: home);
    await _noteRefusal(connectionId, status, body);
    if (status == 0) return RemoteSetupResult.unreachable;
    final hub = body?['hub'] as Map?;
    if (status != 200 || hub == null) return RemoteSetupResult.refused;
    final told = await _handOver(mgr, jsonEncode({
      'url': hub['url'], 'homeId': home.homeId, 'username': hub['username'], 'password': hub['password'],
      'key': base64.encode(home.key),
    }));
    return told ? RemoteSetupResult.ready : RemoteSetupResult.hubNotReached;
  }

  /// A ticket for ZigDash Chat (chat-linking.md §2): the relay checks this
  /// phone's login and asks Google Play about the Pro purchase again (for a
  /// founder's Home, the pass: no purchase is sent), and signs what the
  /// chat service may do for this Home for 10 minutes. A plus Home sends
  /// no purchase either: the relay asks whether the Home's plan stands, so
  /// Chat works on a second phone of the Home. [extra] names the
  /// Chat client being linked, when there is one. The status is the
  /// relay's (401 a wrong login, 402 the purchase isn't valid or isn't this
  /// Home's, or `pass_ended`, 0 unreachable) with its `error`; the ticket is
  /// null unless 200.
  Future<(int, String?, String?)> chatTicket(String connectionId, {Map<String, Object?> extra = const {}}) async {
    final home = await _store.read(connectionId);
    if (home == null) return (401, null, null);
    FounderStatus? founder;
    try {
      // A phone that never asked (a second phone, a restored login) asks
      // now: a founder's Home sends no purchase.
      founder = await _store.readFounder(connectionId) ?? await founderStatus(connectionId);
    } catch (_) {}
    String? token;
    if (founder?.timed != true) {
      token = (await _askPurchase(connectionId))?.token;
      if (token == null) return (402, null, null);
    }
    final (status, body) = await _call('POST', RelayRoute.chatTicket(home.homeId),
        body: {'purchase_token': ?token, ...extra}, auth: home);
    await _noteRefusal(connectionId, status, body);
    final ticket = body?['ticket'];
    final error = body?['error'];
    return (
      status,
      status == 200 && ticket is String && ticket.isNotEmpty ? ticket : null,
      error is String ? error : null,
    );
  }

  /// Keeps a login brought from another phone (QR code or backup file).
  Future<void> adopt(String connectionId, RemoteHome home) => _store.write(connectionId, home);

  /// Removes this phone from the relay and forgets the Home's login here;
  /// with [everywhere], also tells ZigDash Engine on the hub to disconnect.
  /// The relay and this phone always finish. Whether the hub was told:
  /// false when not connected, or when the Engine on Zigbee2MQTT's page
  /// didn't answer; true when nothing was to be told.
  Future<bool> turnOff(String connectionId, {bool everywhere = true}) async {
    final home = await _store.read(connectionId);
    if (home != null) {
      await _call('DELETE', '/v1/homes/${home.homeId}/phones/${home.username}', auth: home);
    }
    var told = true;
    if (everywhere) {
      try {
        final mgr = await _managerOf(connectionId);
        told = mgr.isConnected && await _tellHub(mgr, jsonEncode({'off': true}));
      } finally {
        await _store.delete(connectionId);
      }
      return told;
    }
    await _store.delete(connectionId);
    return told;
  }
}

final remoteSetupProvider = Provider<RemoteSetup>((ref) => RemoteSetup(
      ref.watch(remoteHomeStoreProvider),
      (id) => ref.read(mqttManagerProvider(id).future),
    ));

/// This phone's relay login for a Home, or null.
final remoteHomeProvider = FutureProvider.autoDispose.family<RemoteHome?, String>(
    (ref, connectionId) => ref.watch(remoteHomeStoreProvider).read(connectionId));

/// Whether this build sells Pro, and so remote control: the Settings row's
/// rule ([proShownProvider]): the Play build, Pro live, and Play hasn't
/// refused. Before Play answers, its last refusal stands, so the door
/// doesn't flash at every start where Play can't sell Pro.
final remoteSoldProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(proShownProvider),
);

/// Whether remote control can work for [home] at all
/// (docs/design/plus-all-z2m.md §3): a real home connected to its own
/// broker or through Zigbee2MQTT's page, and a Home Assistant home once
/// Zigbee2MQTT has been seen on it ([z2mSeen], [haZ2mSeenProvider]'s
/// homes). A Home Assistant home on its own Zigbee (ZHA) has no hub for
/// ZigDash Engine, so offering it remote control would sell something
/// that can't work.
bool remoteFits(Connection home, Set<String> z2mSeen) {
  if (isDemoConnection(home.host)) return false;
  return switch (transportOf(home.transport)) {
    ConnectionTransport.mqtt || ConnectionTransport.z2mPage => true,
    ConnectionTransport.homeAssistant => z2mSeen.contains(home.id),
  };
}

/// Whether People, gates' sharing and Chat can work for [home]: a real home
/// connected to its own broker (docs/design/plus-all-z2m.md, Scope). They
/// stay there when remote control reaches the other homes.
bool peopleFits(Connection home) =>
    !isDemoConnection(home.host) &&
    transportOf(home.transport) == ConnectionTransport.mqtt;

/// [peopleFits] for a stored home; false while it loads or when it's gone.
final peopleFitsProvider = Provider.autoDispose.family<bool, String>((
  ref,
  connectionId,
) {
  final home = ref.watch(connectionByIdProvider(connectionId)).valueOrNull;
  return home != null && peopleFits(home);
});

/// [remoteFits] for a stored home; false while it loads or when it's gone.
final remoteFitsProvider = Provider.autoDispose.family<bool, String>((
  ref,
  connectionId,
) {
  final home = ref.watch(connectionByIdProvider(connectionId)).valueOrNull;
  return home != null && remoteFits(home, ref.watch(haZ2mSeenProvider));
});

/// Whether this phone is at [connectionId]'s home right now: connected
/// over a connection the Home's key may be handed to the hub on
/// ([handOverAllowed]), where remote control can be turned on. Never
/// through the relay; for a home on its broker, never its remote address.
final atHomeProvider = Provider.autoDispose.family<bool, String>((
  ref,
  connectionId,
) {
  final status = ref.watch(connectionStatusProvider(connectionId)).valueOrNull;
  final mgr = ref.watch(mqttManagerProvider(connectionId)).valueOrNull;
  return status == MqttStatus.connected &&
      mgr != null &&
      handOverAllowed(mgr.config, mgr.activeEndpoint);
});

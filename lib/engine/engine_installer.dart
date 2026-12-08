import 'dart:async';
import 'dart:convert';

import 'engine_status.dart';

/// What the installer needs from a Home's broker connection, so it is
/// tested without one. Backed by MqttManager in the app.
abstract interface class HubLink {
  Stream<String> listen(String topic);
  void publish(String topic, String payload, {bool retain = false});

  /// The broker connection is up now.
  bool get connected;

  /// Completes true once [topic]'s subscription (made by [listen] first) is
  /// acknowledged on the current connection, so an answer to a request
  /// sent after it can't be missed; false when it is refused or doesn't
  /// come in time (docs/design/automation-reliability.md 1.4).
  Future<bool> ready(String topic);
}

/// How a Zigbee2MQTT request ended.
enum HubAnswer {
  ok,

  /// Zigbee2MQTT answered with an error.
  refused,

  /// No answer in time. For an extension save this means Zigbee2MQTT
  /// blocks extensions (2.11+ fresh installs never answer then).
  noAnswer,
}

/// How giving Zigbee2MQTT a broker login ended
/// ([EngineInstaller.setBrokerLogin]).
enum BrokerLoginSave {
  /// Back online with the login.
  ok,

  /// Zigbee2MQTT didn't take the options: nothing changed.
  refused,

  /// Not back online with new info in time.
  restartTimedOut,

  /// Back, but with another user (a read-only config, an override).
  userNotSaved,
}

/// Installs, starts and removes the Engine through Zigbee2MQTT's own
/// bridge requests (zigdash-3.0.md §2). The extension loads at once; no
/// restart.
class EngineInstaller {
  EngineInstaller(this._link,
      {required this.base,
      this.answerWithin = const Duration(seconds: 10),
      this.saveWithin = const Duration(seconds: 30)});

  final HubLink _link;
  final String base;
  final Duration answerWithin;

  /// How long [install] waits: Zigbee2MQTT writes and loads the ~225 KB
  /// Engine before it answers (automation-reliability.md 1.4).
  final Duration saveWithin;

  int _tx = 0;

  /// The link is connected and [topic]'s subscription is acknowledged, and
  /// still connected after: only then is a request sent.
  Future<bool> _readyFor(String topic) async =>
      _link.connected && await _link.ready(topic) && _link.connected;

  /// Sends a bridge request and waits for its response (matched by
  /// transaction id: an answer without ours is someone else's). [noAnswer]
  /// without sending when the broker isn't connected or the response
  /// topic's subscription isn't acknowledged.
  Future<(HubAnswer, String?)> request(String name, Map<String, Object?> payload,
      {Duration? within}) async {
    final tx = 'zigdash-${DateTime.now().millisecondsSinceEpoch}-${_tx++}';
    final done = Completer<(HubAnswer, String?)>();
    final responseTopic = '$base/bridge/response/$name';
    final sub = _link.listen(responseTopic).listen((raw) {
      if (done.isCompleted || raw.isEmpty) return;
      try {
        final j = jsonDecode(raw) as Map;
        if (j['transaction'] != tx) return;
        done.complete(j['status'] == 'ok'
            ? (HubAnswer.ok, null)
            : (HubAnswer.refused, '${j['error'] ?? ''}'));
      } catch (_) {}
    });
    try {
      if (!await _readyFor(responseTopic)) return (HubAnswer.noAnswer, null);
      _link.publish('$base/bridge/request/$name', jsonEncode({...payload, 'transaction': tx}));
      return await done.future.timeout(within ?? answerWithin,
          onTimeout: () => (HubAnswer.noAnswer, null));
    } finally {
      // Not awaited: a cancel may wait on the manager's stream (the answer
      // is in either way).
      unawaited(sub.cancel());
    }
  }

  /// Saves (installs or updates) the Engine.
  Future<(HubAnswer, String?)> install(String source) =>
      request('extension/save', {'name': engineExtensionName, 'code': source}, within: saveWithin);

  Future<(HubAnswer, String?)> remove() =>
      request('extension/remove', {'name': engineExtensionName});

  /// The consent step: allow external JavaScript, then restart Zigbee2MQTT
  /// and wait for it to come back online (about 30 s of no Zigbee).
  Future<HubAnswer> allowExtensionsAndRestart({Duration backWithin = const Duration(seconds: 120)}) async {
    final (opt, _) = await request('options', {
      'options': {
        'advanced': {'enable_external_js': true},
      },
    });
    if (opt != HubAnswer.ok) return opt;
    final back = Completer<void>();
    var wentOffline = false;
    final stateTopic = '$base/bridge/state';
    final sub = _link.listen(stateTopic).listen((raw) {
      final online = raw.contains('online');
      if (!online) wentOffline = true;
      if (online && wentOffline && !back.isCompleted) back.complete();
    });
    try {
      // Subscribed before the restart, or its offline/online is missed.
      if (!await _readyFor(stateTopic)) return HubAnswer.noAnswer;
      _link.publish('$base/bridge/request/restart', '{}');
      await back.future.timeout(backWithin);
      return HubAnswer.ok;
    } on TimeoutException {
      return HubAnswer.noAnswer;
    } finally {
      await sub.cancel();
    }
  }

  /// Gives Zigbee2MQTT the broker login [user] / [password], restarts it,
  /// and checks it came back with that user (People's broker-login guide).
  /// Subscribed to the bridge's state and info before anything is sent;
  /// only info that came after the restart's offline counts, never the
  /// retained copy a subscribe replays.
  Future<BrokerLoginSave> setBrokerLogin(String user, String password,
      {Duration backWithin = const Duration(seconds: 120)}) async {
    var wentOffline = false;
    var online = false;
    Map<Object?, Object?>? info;
    final back = Completer<void>();
    void check() {
      if (wentOffline && online && info != null && !back.isCompleted) back.complete();
    }

    final subs = [
      _link.listen('$base/bridge/state').listen((raw) {
        final on = bridgeOnline(raw);
        if (on == false) {
          wentOffline = true;
          online = false;
          info = null;
        } else if (on == true && wentOffline) {
          online = true;
        }
        check();
      }),
      _link.listen('$base/bridge/info').listen((raw) {
        if (!wentOffline) return;
        try {
          final j = jsonDecode(raw);
          if (j is Map) info = j;
        } catch (_) {}
        check();
      }),
    ];
    try {
      final (opt, _) = await request('options', {
        'options': {
          'mqtt': {'user': user, 'password': password},
        },
      });
      if (opt != HubAnswer.ok) return BrokerLoginSave.refused;
      _link.publish('$base/bridge/request/restart', '{}');
      try {
        await back.future.timeout(backWithin);
      } on TimeoutException {
        return BrokerLoginSave.restartTimedOut;
      }
      return bridgeUser(info) == user ? BrokerLoginSave.ok : BrokerLoginSave.userNotSaved;
    } finally {
      // Not awaited: a cancel may wait on the manager's stream.
      for (final s in subs) {
        unawaited(s.cancel());
      }
    }
  }

  /// `bridge/state`: true online, false offline, null neither (Zigbee2MQTT
  /// sends `{"state":"online"}`, older ones the bare word).
  static bool? bridgeOnline(String raw) {
    Object? state = raw.trim();
    try {
      final j = jsonDecode(raw);
      if (j is Map) state = j['state'];
    } catch (_) {}
    return switch (state) {
      'online' => true,
      'offline' => false,
      _ => null,
    };
  }

  /// The broker user in a `bridge/info` (`config.mqtt.user`), or null.
  static Object? bridgeUser(Map<Object?, Object?>? info) => switch (info) {
        {'config': {'mqtt': final Map<Object?, Object?> mqtt}} => mqtt['user'],
        _ => null,
      };

  /// "Start again" after the Engine stopped itself.
  void startAgain() =>
      _link.publish(EngineTopics.control, jsonEncode({'cmd': 'start'}));
}

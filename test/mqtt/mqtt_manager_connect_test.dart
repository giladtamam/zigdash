import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:typed_data/typed_data.dart' as typed;
import 'package:zigdash/data/database/tables/connections.dart';
import 'package:zigdash/engine/engine_providers.dart' show MqttHubLink;
import 'package:zigdash/mqtt/broker_config.dart';
import 'package:zigdash/mqtt/connection_failure.dart';
import 'package:zigdash/mqtt/endpoint.dart';
import 'package:zigdash/remote/remote_home.dart';
import 'dart:typed_data';
import 'package:zigdash/mqtt/mqtt_manager.dart';
import 'package:zigdash/mqtt/mqtt_status.dart';
import 'package:zigdash/mqtt/net_switch.dart';

/// How a fake client's [connect] behaves — the three cases a candidate hits.
enum _Behavior {
  /// TCP connect never answers (the real-world hang that motivated the fix).
  hang,

  /// Connects and reports `connected`.
  succeed,

  /// Connect throws synchronously (refused / unreachable).
  fail,

  /// The TLS handshake meets a certificate the phone doesn't trust (3.8.5).
  tlsUntrusted,

  /// The TLS handshake fails with no certificate complaint (3.8.5).
  tlsFailed,

  /// The broker refuses the login (CONNACK 5).
  refuseLogin,

  /// Connects after 4 s (unless disconnected first).
  slow,

  /// Lands at 7 s, after a try's 5 s limit.
  slower,
}

/// Minimal [mc.MqttClient] that overrides only what [MqttManager] touches during
/// a connect attempt. Lets us drive connect/timeout/fallback paths under
/// [fakeAsync] without a live broker.
class _FakeClient extends mc.MqttClient {
  _FakeClient(String server, this.behavior)
    : super.withPort(server, 'cid', 1883);

  final _Behavior behavior;
  final mc.MqttClientConnectionStatus _status = mc.MqttClientConnectionStatus();
  final StreamController<List<mc.MqttReceivedMessage<mc.MqttMessage>>>
  _updates = StreamController.broadcast();

  bool disconnectCalled = false;

  /// What watchBadCert would call, set by the manager's watcher.
  void Function()? onBad;

  void emit(String topic, String payload, {bool retain = false}) {
    final message = mc.MqttPublishMessage();
    message.payload.message.addAll(utf8.encode(payload));
    if (retain) message.setRetain(state: true);
    _updates.add([mc.MqttReceivedMessage(topic, message)]);
  }

  @override
  Future<mc.MqttClientConnectionStatus?> connect([String? u, String? p]) {
    switch (behavior) {
      case _Behavior.hang:
        // Never completes — mqtt_client's Socket.connect has no timeout, so this
        // is exactly the future MqttManager must bound with .timeout().
        return Completer<mc.MqttClientConnectionStatus?>().future;
      case _Behavior.succeed:
        _status.state = mc.MqttConnectionState.connected;
        return Future.value(_status);
      case _Behavior.fail:
        return Future.error(Exception('connection refused'));
      case _Behavior.tlsUntrusted:
        onBad?.call();
        return Future.error(
          const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
        );
      case _Behavior.tlsFailed:
        return Future.error(const HandshakeException('WRONG_VERSION_NUMBER'));
      case _Behavior.refuseLogin:
        _status.returnCode = mc.MqttConnectReturnCode.notAuthorized;
        return Future.error(Exception('not authorized'));
      case _Behavior.slow:
      case _Behavior.slower:
        // Like a socket mid-connect: an earlier disconnect doesn't stop it.
        return Future.delayed(Duration(seconds: behavior == _Behavior.slow ? 4 : 7), () {
          _status.state = mc.MqttConnectionState.connected;
          return _status;
        });
    }
  }

  /// What was published, as text; [publishFails]: the socket is gone.
  final sent = <(String, String)>[];
  bool publishFails = false;

  @override
  int publishMessage(String topic, mc.MqttQos qualityOfService, typed.Uint8Buffer data, {bool retain = false}) {
    if (publishFails) throw StateError('socket closed');
    sent.add((topic, utf8.decode(data)));
    return 1;
  }

  @override
  mc.MqttClientConnectionStatus? get connectionStatus => _status;

  @override
  void disconnect() {
    disconnectCalled = true;
    _status.state = mc.MqttConnectionState.disconnected;
    // Faithful to mqtt_client: a solicited disconnect fires onDisconnected.
    // This is what would trigger a phantom reconnect if the manager wired the
    // callback before a candidate actually reached `connected`.
    onDisconnected?.call();
  }

  @override
  Stream<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? get updates =>
      _updates.stream;

  /// Acknowledges a SUBSCRIBE inside the call, as the relay client does.
  bool ackAtOnce = false;

  @override
  mc.Subscription? subscribe(String topic, mc.MqttQos qosLevel) {
    if (ackAtOnce) onSubscribed?.call(topic);
    return null;
  }

  final unsubscribed = <String>[];

  /// Protocol version in effect while unsubscribe ran (decides the header).
  final unsubscribeProtocol = <int>[];

  @override
  void unsubscribe(String topic, {expectAcknowledge = false}) {
    unsubscribed.add(topic);
    unsubscribeProtocol.add(mc.Protocol.version);
  }
}

void main() {
  const localHost = '192.168.1.50';
  const remoteHost = '100.64.0.1';

  BrokerConfig configWithRemote() => const BrokerConfig(
    id: 'conn-1',
    host: localHost,
    port: 1883,
    protocol: MqttProtocol.tcp,
    remoteHost: remoteHost,
  );

  /// Factory that returns a fake whose behavior is chosen per host.
  MqttClientFactory factoryFor(Map<String, _Behavior> byHost) {
    return (BrokerConfig config, String clientId, {String? host}) {
      final h = host ?? config.host;
      return _FakeClient(h, byHost[h]!);
    };
  }

  test('connect() completes (does not hang) and ends in error when every '
      'candidate socket hangs', () {
    fakeAsync((async) {
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        clientFactory: factoryFor({
          localHost: _Behavior.hang,
          remoteHost: _Behavior.hang,
        }),
      );

      var completed = false;
      manager.connect().then((_) => completed = true);

      // Local probe (3s) then remote (5s) must each time out instead of
      // blocking forever. Before the fix, the awaited connect never returned
      // and `completed` would stay false.
      async.elapse(const Duration(milliseconds: 8100));

      expect(
        completed,
        isTrue,
        reason: 'connect() must terminate once both candidates time out',
      );
      expect(manager.status, MqttStatus.error);

      manager.dispose();
      async.flushMicrotasks();
    });
  });

  group('ensureConnected (shortcut taps and app resume, ticket 07)', () {
    const local = BrokerConfig(
      id: 'conn-1',
      host: localHost,
      port: 1883,
      protocol: MqttProtocol.tcp,
      keepAliveSeconds: 60,
    );

    /// Hands out clients in [behaviors] order and records them.
    MqttClientFactory sequence(List<_Behavior> behaviors, List<_FakeClient> made) =>
        (BrokerConfig c, String id, {String? host}) {
          final client = _FakeClient(host ?? c.host, behaviors.removeAt(0));
          made.add(client);
          return client;
        };

    test('a fresh connection is used as is', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
            config: local,
            password: '',
            clientFactory: sequence([_Behavior.succeed], made));
        m.connect();
        async.flushMicrotasks();
        bool? ok;
        m.ensureConnected().then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(made, hasLength(1));
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a connection silent for longer than keep-alive is replaced at once',
        () {
      fakeAsync((async) {
        var now = DateTime(2026, 10, 10, 12);
        final made = <_FakeClient>[];
        final m = MqttManager(
            config: local,
            password: '',
            now: () => now,
            clientFactory: sequence([_Behavior.succeed, _Behavior.succeed], made));
        m.connect();
        async.flushMicrotasks();
        expect(m.connectionGeneration, 1);
        // The app idled (frozen): no message, no PINGRESP for 2 minutes.
        now = now.add(const Duration(minutes: 2));
        bool? ok;
        m.ensureConnected().then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 50));
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(made, hasLength(2));
        expect(made.first.disconnectCalled, isTrue);
        expect(m.connectionGeneration, 2);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a live attempt is waited for, so the remote try isn\'t cut short',
        () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
            config: configWithRemote(),
            password: '',
            clientFactory: sequence([_Behavior.hang, _Behavior.succeed], made));
        m.connect();
        // 1.5 s into the 3 s local probe: still within the attempt's budget.
        async.elapse(const Duration(milliseconds: 1500));
        bool? ok;
        m.ensureConnected().then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 2000));
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(made, hasLength(2), reason: 'local probe, then remote: no restart');
        expect(m.activeEndpoint, MqttEndpoint.remote);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('when every candidate fails, waiters hear it at once', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
            config: local,
            password: '',
            clientFactory: sequence([_Behavior.fail], made));
        bool? ok;
        m.ensureConnected().then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 50));
        async.flushMicrotasks();
        expect(ok, isFalse, reason: 'not after the 8 s timeout');
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a young attempt is waited for, not doubled', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
            config: local,
            password: '',
            clientFactory: sequence([_Behavior.hang, _Behavior.succeed], made));
        m.connect();
        async.elapse(const Duration(milliseconds: 100));
        m.ensureConnected();
        m.ensureConnected();
        async.elapse(const Duration(milliseconds: 100));
        expect(made, hasLength(1));
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('every attempt sends a fresh client id', () {
      fakeAsync((async) {
        final ids = <String>[];
        final behaviors = [_Behavior.fail, _Behavior.succeed];
        final m = MqttManager(
          config: local,
          password: '',
          clientFactory: (c, id, {host}) {
            ids.add(id);
            return _FakeClient(host ?? c.host, behaviors.removeAt(0));
          },
        );
        m.connect();
        async.flushMicrotasks();
        m.ensureConnected();
        async.elapse(const Duration(milliseconds: 50));
        expect(ids, hasLength(2));
        expect(ids[0], startsWith('zd-conn1'));
        expect(ids[1], startsWith('zd-conn1'));
        expect(ids[0], isNot(ids[1]),
            reason: 'a late abandoned attempt must not take over the session');
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a tap\'s short silence limit replaces a quiet connection', () {
      fakeAsync((async) {
        var now = DateTime(2026, 10, 10, 12);
        final made = <_FakeClient>[];
        final m = MqttManager(
            config: local,
            password: '',
            now: () => now,
            clientFactory: sequence([_Behavior.succeed, _Behavior.succeed], made));
        m.connect();
        async.flushMicrotasks();
        now = now.add(const Duration(seconds: 5));
        m.ensureConnected();
        async.flushMicrotasks();
        expect(made, hasLength(1), reason: '5 s is fine by the keep-alive rule');
        m.ensureConnected(maxSilence: const Duration(seconds: 3));
        async.elapse(const Duration(milliseconds: 50));
        expect(made, hasLength(2));
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a pending backoff is skipped', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
            config: local,
            password: '',
            clientFactory: sequence([_Behavior.fail, _Behavior.succeed], made));
        m.connect();
        async.flushMicrotasks();
        expect(m.status, MqttStatus.error);
        bool? ok;
        m.ensureConnected().then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 50));
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(made, hasLength(2));
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('gives up after its timeout when nothing answers', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
            config: local,
            password: '',
            clientFactory:
                sequence(List.filled(10, _Behavior.hang), made));
        bool? ok;
        m.ensureConnected(timeout: const Duration(seconds: 3))
            .then((v) => ok = v);
        async.elapse(const Duration(seconds: 4));
        expect(ok, isFalse);
        m.dispose();
        async.flushMicrotasks();
      });
    });
  });

  test('lastFailure keeps the local failure kind, then clears on connect', () {
    fakeAsync((async) {
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        clientFactory: factoryFor({
          localHost: _Behavior.hang,
          remoteHost: _Behavior.fail,
        }),
      );
      expect(manager.lastFailure, isNull);
      manager.connect();
      async.elapse(const Duration(milliseconds: 8100));
      expect(manager.status, MqttStatus.error);
      // The remote refusal doesn't overwrite why the local address failed.
      expect(manager.lastFailure, FailureKind.timedOut);
      manager.dispose();
      async.flushMicrotasks();
    });
    fakeAsync((async) {
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        clientFactory: factoryFor({
          localHost: _Behavior.succeed,
          remoteHost: _Behavior.succeed,
        }),
      );
      manager.connect();
      async.elapse(const Duration(milliseconds: 100));
      expect(manager.status, MqttStatus.connected);
      expect(manager.lastFailure, isNull);
      manager.dispose();
      async.flushMicrotasks();
    });
  });

  // 3.8.5: an encrypted broker the phone can't use was "unknown".
  group('TLS failures', () {
    void watch(mc.MqttClient client, BrokerConfig _, void Function() onBad) =>
        (client as _FakeClient).onBad = onBad;

    FailureKind? failureOf(Map<String, _Behavior> byHost, {bool remote = true}) {
      FailureKind? kind;
      fakeAsync((async) {
        final manager = MqttManager(
          config: remote
              ? configWithRemote()
              : const BrokerConfig(
                  id: 'conn-1',
                  host: localHost,
                  port: 8883,
                  protocol: MqttProtocol.tcpSsl,
                ),
          password: '',
          clientFactory: factoryFor(byHost),
          watchCert: watch,
        );
        manager.connect();
        async.elapse(const Duration(milliseconds: 8100));
        kind = manager.lastFailure;
        manager.dispose();
        async.flushMicrotasks();
      });
      return kind;
    }

    test('an untrusted certificate, another TLS failure, anything else', () {
      expect(
        failureOf({localHost: _Behavior.tlsUntrusted}, remote: false),
        FailureKind.tlsUntrusted,
      );
      expect(
        failureOf({localHost: _Behavior.tlsFailed}, remote: false),
        FailureKind.tlsFailed,
      );
      expect(
        failureOf({localHost: _Behavior.fail}, remote: false),
        FailureKind.unknown,
      );
    });

    test('the flag is per candidate: a local TLS failure, then the remote '
        'broker connects and the failure clears', () {
      fakeAsync((async) {
        final manager = MqttManager(
          config: configWithRemote(),
          password: '',
          clientFactory: factoryFor({
            localHost: _Behavior.tlsUntrusted,
            remoteHost: _Behavior.succeed,
          }),
          watchCert: watch,
        );
        manager.connect();
        async.elapse(const Duration(milliseconds: 100));
        expect(manager.status, MqttStatus.connected);
        expect(manager.lastFailure, isNull);
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('a TLS failure doesn\'t stick: the next try that is refused says '
        'refused', () {
      fakeAsync((async) {
        final behaviors = [_Behavior.tlsUntrusted, _Behavior.fail];
        final manager = MqttManager(
          config: const BrokerConfig(
            id: 'conn-1',
            host: localHost,
            port: 8883,
            protocol: MqttProtocol.tcpSsl,
          ),
          password: '',
          clientFactory: (config, clientId, {host}) => _FakeClient(
            host ?? config.host,
            behaviors.isEmpty ? _Behavior.fail : behaviors.removeAt(0),
          ),
          watchCert: watch,
        );
        manager.connect();
        async.flushMicrotasks();
        expect(manager.lastFailure, FailureKind.tlsUntrusted);
        manager.connect();
        async.flushMicrotasks();
        expect(behaviors, isEmpty);
        expect(
          manager.lastFailure,
          isNot(anyOf(FailureKind.tlsUntrusted, FailureKind.tlsFailed)),
        );
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('a local timeout, then a remote TLS failure: the timeout is kept, '
        'as the local try is the one that matters at home', () {
      expect(
        failureOf({
          localHost: _Behavior.hang,
          remoteHost: _Behavior.tlsUntrusted,
        }),
        FailureKind.timedOut,
      );
    });

    test('a local refusal, then a remote TLS failure: not called TLS', () {
      expect(
        failureOf({localHost: _Behavior.fail, remoteHost: _Behavior.tlsFailed}),
        isNot(anyOf(FailureKind.tlsUntrusted, FailureKind.tlsFailed)),
      );
    });
  });

  test('dispose() tolerates listeners unsubscribing during subject close', () {
    fakeAsync((async) {
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        clientFactory: factoryFor({
          localHost: _Behavior.succeed,
          remoteHost: _Behavior.succeed,
        }),
      );

      // No connect() — _client stays null, so unsubscribe takes the
      // ref-count-only path (no wire UNSUBSCRIBE) and still mutates _subs.
      // This mirrors panelValueProvider's autoDispose teardown: closing a
      // subject runs onDone → unsubscribe → _subs.remove while dispose() is
      // iterating _subs. Before the fix that crashed with
      // ConcurrentModificationError on shutdown / broker switch.
      manager
          .subscribe('a/b')
          .listen((_) {}, onDone: () => manager.unsubscribe('a/b'));

      var disposed = false;
      manager.dispose().then((_) => disposed = true);
      async.flushMicrotasks();

      expect(
        disposed,
        isTrue,
        reason: 'dispose() must complete without concurrent-modification',
      );
    });
  });

  test('falls back to the remote host when the local probe times out', () {
    fakeAsync((async) {
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        clientFactory: factoryFor({
          localHost: _Behavior.hang,
          remoteHost: _Behavior.succeed,
        }),
      );

      manager.connect();
      // Past the 3s local-probe budget; the remote candidate then succeeds.
      async.elapse(const Duration(milliseconds: 3100));

      expect(manager.status, MqttStatus.connected);
      expect(manager.activeEndpoint, MqttEndpoint.remote);

      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('a failed candidate does not emit a phantom reconnect before the next '
      'candidate connects', () {
    fakeAsync((async) {
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        clientFactory: factoryFor({
          localHost: _Behavior.fail,
          remoteHost: _Behavior.succeed,
        }),
      );

      final statuses = <MqttStatus>[];
      final sub = manager.status$.listen(statuses.add);

      manager.connect();
      async.elapse(const Duration(seconds: 1));

      // The local candidate fails and is disconnected, but onDisconnected is
      // wired only after a candidate reaches `connected`, so no `reconnecting`
      // should ever be emitted on the way to a successful remote connect.
      expect(statuses, isNot(contains(MqttStatus.reconnecting)));
      expect(manager.status, MqttStatus.connected);
      expect(manager.activeEndpoint, MqttEndpoint.remote);

      sub.cancel();
      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('received publish has the receive time and connection generation', () {
    fakeAsync((async) {
      final receivedAt = DateTime.utc(2026, 8, 14, 10, 30);
      late _FakeClient client;
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        now: () => receivedAt,
        clientFactory: (config, clientId, {host}) =>
            client = _FakeClient(host ?? config.host, _Behavior.succeed),
      );
      MqttRxMessage? received;
      manager.subscribe('devices/+').listen((message) => received = message);

      manager.connect();
      async.flushMicrotasks();
      client.emit('devices/lamp', '{"state":"ON"}');
      async.flushMicrotasks();

      expect(manager.connectionGeneration, 1);
      expect(received?.topic, 'devices/lamp');
      expect(received?.payload, '{"state":"ON"}');
      expect(received?.receivedAt, receivedAt);
      expect(received?.connectionGeneration, 1);

      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('a retained message says so; a live one does not (gate-press §4)', () {
    fakeAsync((async) {
      late _FakeClient client;
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        clientFactory: (config, clientId, {host}) =>
            client = _FakeClient(host ?? config.host, _Behavior.succeed),
      );
      final received = <MqttRxMessage>[];
      manager.subscribe('zigdash/automations/state').listen(received.add);
      manager.connect();
      async.flushMicrotasks();
      client.emit('zigdash/automations/state', '{"gates":1}', retain: true);
      client.emit('zigdash/automations/state', '{"gates":1}');
      async.flushMicrotasks();
      expect([for (final m in received) m.retained], [true, false]);
      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('lastLive keeps the newest live message: a kept copy handed over '
      'later never replaces it (a gate page\'s Last seen)', () {
    fakeAsync((async) {
      late _FakeClient client;
      var now = DateTime.utc(2026, 12, 1, 9);
      final manager = MqttManager(
        config: configWithRemote(),
        password: '',
        now: () => now,
        clientFactory: (config, clientId, {host}) =>
            client = _FakeClient(host ?? config.host, _Behavior.succeed),
      );
      manager.subscribe('z2m/Gate door').listen((_) {});
      manager.connect();
      async.flushMicrotasks();
      client.emit('z2m/Gate door', '{"contact":true}', retain: true);
      async.flushMicrotasks();
      expect(manager.lastLive('z2m/Gate door'), isNull, reason: 'kept only');
      final liveAt = now;
      client.emit('z2m/Gate door', '{"contact":false}');
      async.flushMicrotasks();
      now = now.add(const Duration(minutes: 5));
      client.emit('z2m/Gate door', '{"contact":false}', retain: true);
      async.flushMicrotasks();
      expect(manager.lastLive('z2m/Gate door')?.receivedAt, liveAt);
      expect(manager.lastLive('z2m/Gate door')?.connectionGeneration, 1);
      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test(
    'failed reconnect candidate does not increment connection generation',
    () {
      fakeAsync((async) {
        final clients = <_FakeClient>[];
        final behaviors = <_Behavior>[
          _Behavior.succeed,
          _Behavior.fail,
          _Behavior.succeed,
        ];
        final manager = MqttManager(
          config: configWithRemote(),
          password: '',
          clientFactory: (config, clientId, {host}) {
            final client = _FakeClient(
              host ?? config.host,
              behaviors.removeAt(0),
            );
            clients.add(client);
            return client;
          },
        );

        manager.connect();
        async.flushMicrotasks();
        expect(manager.connectionGeneration, 1);

        clients.first._updates.close();
        async.flushMicrotasks();
        clients.first.onDisconnected?.call();
        manager.reconnectNow();
        async.elapse(const Duration(seconds: 1));

        expect(clients, hasLength(3));
        expect(clients[1].disconnectCalled, isTrue);
        expect(
          clients[2].connectionStatus?.state,
          mc.MqttConnectionState.connected,
        );
        expect(manager.connectionGeneration, 2);

        manager.dispose();
        async.flushMicrotasks();
      });
    },
  );

  test('reconnectNow twice while connecting creates only one new client', () {
    fakeAsync((async) {
      final clients = <_FakeClient>[];
      final behaviors = <_Behavior>[_Behavior.succeed, _Behavior.hang];
      final manager = MqttManager(
        config: const BrokerConfig(
          id: 'conn-1',
          host: localHost,
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
        clientFactory: (config, clientId, {host}) {
          final client = _FakeClient(
            host ?? config.host,
            behaviors.removeAt(0),
          );
          clients.add(client);
          return client;
        },
      );

      manager.connect();
      async.flushMicrotasks();
      clients.first.onDisconnected?.call();

      manager.reconnectNow();
      manager.reconnectNow();
      async.flushMicrotasks();

      expect(manager.status, MqttStatus.reconnecting);
      expect(clients, hasLength(2));

      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('scheduled retry after connection loss stays reconnecting', () {
    fakeAsync((async) {
      final clients = <_FakeClient>[];
      final behaviors = <_Behavior>[_Behavior.succeed, _Behavior.hang];
      final manager = MqttManager(
        config: const BrokerConfig(
          id: 'conn-1',
          host: localHost,
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
        clientFactory: (config, clientId, {host}) {
          final client = _FakeClient(
            host ?? config.host,
            behaviors.removeAt(0),
          );
          clients.add(client);
          return client;
        },
      );
      final statuses = <MqttStatus>[];
      manager.status$.listen(statuses.add);

      manager.connect();
      async.flushMicrotasks();
      clients.first.onDisconnected?.call();
      async.elapse(const Duration(seconds: 1));

      expect(clients, hasLength(2));
      expect(manager.status, MqttStatus.reconnecting);
      expect(statuses, [
        MqttStatus.disconnected,
        MqttStatus.connecting,
        MqttStatus.connected,
        MqttStatus.reconnecting,
      ]);

      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('initial connection attempt stays connecting', () {
    fakeAsync((async) {
      final manager = MqttManager(
        config: const BrokerConfig(
          id: 'conn-1',
          host: localHost,
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
        clientFactory: (config, clientId, {host}) =>
            _FakeClient(host ?? config.host, _Behavior.hang),
      );

      manager.connect();
      async.flushMicrotasks();

      expect(manager.status, MqttStatus.connecting);
      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('late disconnect from an old client does not reconnect again', () {
    fakeAsync((async) {
      final clients = <_FakeClient>[];
      final manager = MqttManager(
        config: const BrokerConfig(
          id: 'conn-1',
          host: localHost,
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
        clientFactory: (config, clientId, {host}) {
          final client = _FakeClient(host ?? config.host, _Behavior.succeed);
          clients.add(client);
          return client;
        },
      );

      manager.connect();
      async.flushMicrotasks();
      final oldDisconnect = clients.first.onDisconnected!;

      manager.disconnect();
      manager.connect();
      async.flushMicrotasks();
      expect(manager.status, MqttStatus.connected);
      expect(manager.connectionGeneration, 2);
      expect(clients, hasLength(2));

      oldDisconnect();
      async.elapse(const Duration(seconds: 2));

      expect(manager.status, MqttStatus.connected);
      expect(manager.connectionGeneration, 2);
      expect(clients, hasLength(2));

      manager.dispose();
      async.flushMicrotasks();
    });
  });

  MqttManager connectedManager(void Function(_FakeClient) onClient) =>
      MqttManager(
        config: const BrokerConfig(
          id: 'conn-1',
          host: localHost,
          port: 1883,
          protocol: MqttProtocol.tcp,
        ),
        password: '',
        clientFactory: (config, clientId, {host}) {
          final c = _FakeClient(host ?? config.host, _Behavior.succeed);
          onClient(c);
          return c;
        },
      );

  // Regression: mqtt_client sends UNSUBSCRIBE without the QoS 1 flag in MQTT
  // 3.1 mode and Mosquitto 2 drops the connection for it. The UNSUBSCRIBE
  // also waits out the release grace period (aedes race).
  test('last release sends UNSUBSCRIBE after the grace, in 3.1.1 framing', () {
    fakeAsync((async) {
      late _FakeClient client;
      final manager = connectedManager((c) => client = c);
      manager.connect();
      async.flushMicrotasks();
      final before = mc.Protocol.version;

      final sub = manager.subscribe('zigbee2mqtt/lamp').listen((_) {});
      manager.subscribe('zigbee2mqtt/lamp').listen((_) {});
      manager.unsubscribe('zigbee2mqtt/lamp');
      sub.cancel();
      manager.unsubscribe('zigbee2mqtt/lamp');

      async.elapse(MqttManager.releaseGrace - const Duration(milliseconds: 1));
      expect(client.unsubscribed, isEmpty, reason: 'still in the grace period');

      async.elapse(const Duration(milliseconds: 2));
      expect(client.unsubscribed, ['zigbee2mqtt/lamp']);
      expect(client.unsubscribeProtocol,
          [mc.MqttClientConstants.mqttV311ProtocolVersion]);
      expect(mc.Protocol.version, before);
      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('a watcher returning within the grace reuses the subscription', () {
    fakeAsync((async) {
      late _FakeClient client;
      final manager = connectedManager((c) => client = c);
      manager.connect();
      async.flushMicrotasks();

      final first = <String>[];
      final sub =
          manager.subscribe('zigbee2mqtt/lamp').listen((m) => first.add(m.payload));
      client.emit('zigbee2mqtt/lamp', 'ON');
      async.flushMicrotasks();
      sub.cancel();
      manager.unsubscribe('zigbee2mqtt/lamp');

      async.elapse(const Duration(seconds: 1));
      final again = <String>[];
      manager.subscribe('zigbee2mqtt/lamp').listen((m) => again.add(m.payload));
      async.flushMicrotasks();
      expect(again, ['ON'], reason: 'last value replayed');

      async.elapse(const Duration(seconds: 10));
      expect(client.unsubscribed, isEmpty);
      client.emit('zigbee2mqtt/lamp', 'OFF');
      async.flushMicrotasks();
      expect(again, ['ON', 'OFF']);
      manager.dispose();
      async.flushMicrotasks();
    });
  });

  // Regression (found on the SMHUB, 1.13 device check): a tile off screen
  // past the grace (another tab open) came back with no value, and since
  // devices are asked for state once per connection it then read
  // "Not responding".
  test('a watcher returning after the grace gets this session\'s value', () {
    fakeAsync((async) {
      late _FakeClient client;
      final manager = connectedManager((c) => client = c);
      manager.connect();
      async.flushMicrotasks();

      final sub = manager.subscribe('zigbee2mqtt/cover').listen((_) {});
      client.emit('zigbee2mqtt/cover', '{"position":37}');
      async.flushMicrotasks();
      sub.cancel();
      manager.unsubscribe('zigbee2mqtt/cover');
      async.elapse(MqttManager.releaseGrace + const Duration(seconds: 1));
      expect(client.unsubscribed, ['zigbee2mqtt/cover']);

      final again = <String>[];
      manager
          .subscribe('zigbee2mqtt/cover')
          .listen((m) => again.add(m.payload));
      async.flushMicrotasks();
      expect(again, ['{"position":37}']);
      manager.dispose();
      async.flushMicrotasks();
    });
  });

  test('UNSUBSCRIBE bytes carry the QoS 1 flag (0xA2)', () {
    final msg = mc.MqttUnsubscribeMessage()
        .withMessageIdentifier(1)
        .fromTopic('zigbee2mqtt/lamp');
    final saved = mc.Protocol.version;
    mc.Protocol.version = mc.MqttClientConstants.mqttV311ProtocolVersion;
    final buf = mc.MqttByteBuffer(typed.Uint8Buffer());
    try {
      msg.writeTo(buf);
    } finally {
      mc.Protocol.version = saved;
    }
    expect(buf.buffer![0], 0xA2);
  });

  group('the relay hands back to the home broker (3.1)', () {
    test('at home a slow broker still wins over the relay', () {
      fakeAsync((async) {
        final relay = RemoteHome(homeId: 'h', url: 'wss://r/mqtt', username: 'u', password: 'p', key: Uint8List(32));
        final made = <String>[];
        final manager = MqttManager(
          config: BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp, relay: relay),
          password: '',
          clientFactory: (c, id, {host}) {
            made.add(host ?? c.host);
            return _FakeClient(host ?? c.host, _Behavior.succeed);
          },
        );
        manager.connect();
        async.flushMicrotasks();
        expect(manager.activeEndpoint, MqttEndpoint.local);
        expect(made, [localHost]);
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('on the relay, the home broker answering again switches back to it', () {
      fakeAsync((async) {
        final relay = RemoteHome(homeId: 'h', url: 'wss://r/mqtt', username: 'u', password: 'p', key: Uint8List(32));
        var homeUp = false;
        final manager = MqttManager(
          config: BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp, relay: relay),
          password: '',
          homeProbe: (host, port) async => homeUp,
          clientFactory: (c, id, {host}) => _FakeClient(host ?? c.host,
              (host ?? c.host) == relayCandidateHost || homeUp ? _Behavior.succeed : _Behavior.fail),
        );
        manager.connect();
        async.flushMicrotasks();
        expect(manager.activeEndpoint, MqttEndpoint.relay, reason: 'away: the broker refuses, the relay answers');
        async.elapse(const Duration(seconds: 61));
        expect(manager.activeEndpoint, MqttEndpoint.relay, reason: 'still away');
        homeUp = true;
        async.elapse(const Duration(seconds: 61));
        expect(manager.activeEndpoint, MqttEndpoint.local, reason: 'home again: back on the broker');
        expect(manager.status, MqttStatus.connected);
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('on the relay, the device list saved at home stands in (3.1.7)', () {
      fakeAsync((async) {
        final relay = RemoteHome(homeId: 'h', url: 'wss://r/mqtt', username: 'u', password: 'p', key: Uint8List(32));
        final manager = MqttManager(
          config: BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp, relay: relay),
          password: '',
          homeProbe: (host, port) async => false,
          clientFactory: (c, id, {host}) => _FakeClient(
              host ?? c.host, (host ?? c.host) == relayCandidateHost ? _Behavior.succeed : _Behavior.fail),
        );
        manager.seedLastKnown([
          MqttRxMessage(
              topic: 'zigbee2mqtt/bridge/devices',
              payload: '[{"friendly_name":"lamp"}]',
              receivedAt: DateTime(2026, 10, 24),
              connectionGeneration: -1),
        ]);
        final early = <MqttRxMessage>[];
        manager.subscribe('zigbee2mqtt/bridge/devices').listen(early.add);
        async.flushMicrotasks();
        expect(early, isEmpty, reason: 'not before the relay is known');
        manager.connect();
        async.flushMicrotasks();
        expect(manager.activeEndpoint, MqttEndpoint.relay);
        expect(early.single.payload, contains('lamp'), reason: 'a screen already waiting gets it');
        final late = <MqttRxMessage>[];
        manager.subscribe('zigbee2mqtt/bridge/devices').listen(late.add);
        async.flushMicrotasks();
        expect(late.single.payload, contains('lamp'));
        manager.dispose();
        async.flushMicrotasks();
      });
    });
  });

  group('subscribedOn: the SUBACK a gate list is timed from', () {
    final local = BrokerConfig(
      id: 'c1',
      host: 'local',
      port: 1883,
      protocol: MqttProtocol.tcp,
    );
    MqttClientFactory sequence(
      List<_Behavior> behaviors,
      List<_FakeClient> made,
    ) => (BrokerConfig c, String id, {String? host}) {
      final client = _FakeClient(host ?? c.host, behaviors.removeAt(0));
      made.add(client);
      return client;
    };
    const pattern = 'zigdash/gates/#';

    test('pending until the broker acknowledges, then at once', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
          config: local,
          password: '',
          clientFactory: sequence([_Behavior.succeed], made),
        );
        m.connect();
        async.flushMicrotasks();
        m.subscribe(pattern);
        var acked = false;
        m.subscribedOn(pattern).then((_) => acked = true);
        async.flushMicrotasks();
        expect(acked, isFalse);
        made.single.onSubscribed!(pattern);
        async.flushMicrotasks();
        expect(acked, isTrue);
        // Acknowledged on this connection: a later wait doesn't wait.
        var again = false;
        m.subscribedOn(pattern).then((_) => again = true);
        async.flushMicrotasks();
        expect(again, isTrue);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a new connection needs its own SUBACK', () {
      fakeAsync((async) {
        var now = DateTime(2026, 11, 29, 12);
        final made = <_FakeClient>[];
        final m = MqttManager(
          config: local,
          password: '',
          now: () => now,
          clientFactory: sequence([_Behavior.succeed, _Behavior.succeed], made),
        );
        m.connect();
        async.flushMicrotasks();
        m.subscribe(pattern);
        made.first.onSubscribed!(pattern);
        // The app was frozen: the connection is replaced.
        now = now.add(const Duration(minutes: 2));
        m.ensureConnected();
        async.elapse(const Duration(milliseconds: 50));
        async.flushMicrotasks();
        expect(m.connectionGeneration, 2);
        var acked = false;
        m.subscribedOn(pattern).then((_) => acked = true);
        async.flushMicrotasks();
        expect(acked, isFalse);
        made.last.onSubscribed!(pattern);
        async.flushMicrotasks();
        expect(acked, isTrue);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a SUBACK given inside the SUBSCRIBE (the relay) is recorded', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
          config: local,
          password: '',
          clientFactory: sequence([_Behavior.succeed], made),
        );
        m.connect();
        async.flushMicrotasks();
        made.single.ackAtOnce = true;
        // Subscribed while connected: the entry must exist when the
        // acknowledgement comes back from client.subscribe.
        m.subscribe('zigdash/gate/pong');
        var acked = false;
        m.subscribedOn('zigdash/gate/pong').then((_) => acked = true);
        async.flushMicrotasks();
        expect(acked, isTrue);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('never for a pattern nobody subscribed to', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
          config: local,
          password: '',
          clientFactory: sequence([_Behavior.succeed], made),
        );
        m.connect();
        async.flushMicrotasks();
        var acked = false;
        m.subscribedOn(pattern).then((_) => acked = true);
        made.single.onSubscribed!(pattern);
        async.flushMicrotasks();
        expect(acked, isFalse);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a late SUBACK from a replaced client completes nothing', () {
      fakeAsync((async) {
        var now = DateTime(2026, 11, 29, 12);
        final made = <_FakeClient>[];
        final m = MqttManager(
          config: local,
          password: '',
          now: () => now,
          clientFactory: sequence([_Behavior.succeed, _Behavior.succeed], made),
        );
        m.connect();
        async.flushMicrotasks();
        m.subscribe(pattern);
        now = now.add(const Duration(minutes: 2));
        m.ensureConnected();
        async.elapse(const Duration(milliseconds: 50));
        async.flushMicrotasks();
        var acked = false;
        m.subscribedOn(pattern).then((_) => acked = true);
        made.first.onSubscribed!(pattern);
        async.flushMicrotasks();
        expect(acked, isFalse);
        m.dispose();
        async.flushMicrotasks();
      });
    });

    test('a refused subscription fails the wait', () {
      fakeAsync((async) {
        final made = <_FakeClient>[];
        final m = MqttManager(
          config: local,
          password: '',
          clientFactory: sequence([_Behavior.succeed], made),
        );
        m.connect();
        async.flushMicrotasks();
        m.subscribe(pattern);
        Object? error;
        m.subscribedOn(pattern).catchError((Object e) => error = e);
        made.single.onSubscribeFail!(pattern);
        async.flushMicrotasks();
        expect(error, isA<StateError>());
        m.dispose();
        async.flushMicrotasks();
      });
    });
  });

  group('reconnectLocal (People\'s broker-login guide)', () {
    RemoteHome relayLogin() =>
        RemoteHome(homeId: 'h', url: 'wss://r/mqtt', username: 'u', password: 'p', key: Uint8List(32));
    BrokerConfig withRelay() =>
        BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp, relay: relayLogin());

    /// The local address answers with [local] in turn (the last one
    /// repeats); the relay always connects. [made] records every client.
    MqttClientFactory scripted(List<_Behavior> local, List<String> made) {
      var i = 0;
      return (c, id, {host}) {
        final h = host ?? c.host;
        made.add(h);
        if (h == relayCandidateHost) return _FakeClient(h, _Behavior.succeed);
        final b = local[i < local.length ? i : local.length - 1];
        i++;
        return _FakeClient(h, b);
      };
    }

    test('from the relay it reaches the local endpoint', () {
      fakeAsync((async) {
        final made = <String>[];
        final manager = MqttManager(
          config: withRelay(),
          password: '',
          homeProbe: (host, port) async => false,
          clientFactory: scripted([_Behavior.fail, _Behavior.succeed], made),
        );
        manager.connect();
        async.flushMicrotasks();
        expect(manager.activeEndpoint, MqttEndpoint.relay);
        made.clear();
        bool? ok;
        manager.reconnectLocal(const Duration(seconds: 10)).then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isTrue);
        expect(manager.activeEndpoint, MqttEndpoint.local);
        expect(manager.status, MqttStatus.connected);
        expect(made, [localHost], reason: 'only the broker\'s own address');
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('at the timeout it returns false, and a normal reconnect is scheduled', () {
      fakeAsync((async) {
        final made = <String>[];
        final manager = MqttManager(
          config: withRelay(),
          password: '',
          homeProbe: (host, port) async => false,
          clientFactory: scripted([_Behavior.fail, _Behavior.hang], made),
        );
        manager.connect();
        async.flushMicrotasks();
        expect(manager.activeEndpoint, MqttEndpoint.relay);
        bool? ok;
        manager.reconnectLocal(const Duration(seconds: 3)).then((v) => ok = v);
        async.elapse(const Duration(seconds: 2));
        expect(ok, isNull, reason: 'still trying');
        expect(manager.activeEndpoint, isNull, reason: 'the relay was dropped');
        async.elapse(const Duration(seconds: 1));
        expect(ok, isFalse);
        expect(manager.status, MqttStatus.error);
        expect(manager.lastFailure, FailureKind.timedOut);
        made.clear();
        // The usual backoff, then the usual race: the relay is back.
        async.elapse(const Duration(seconds: 4));
        expect(made, contains(relayCandidateHost));
        expect(manager.activeEndpoint, MqttEndpoint.relay);
        expect(manager.status, MqttStatus.connected);
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('the last try\'s failure wins', () {
      fakeAsync((async) {
        final made = <String>[];
        final manager = MqttManager(
          config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
          password: '',
          clientFactory: scripted([_Behavior.succeed, _Behavior.hang, _Behavior.fail], made),
        );
        manager.connect();
        async.flushMicrotasks();
        expect(manager.status, MqttStatus.connected);
        bool? ok;
        // A 5 s timeout, then a refusal after the 1 s pause.
        manager.reconnectLocal(const Duration(milliseconds: 6500)).then((v) => ok = v);
        async.elapse(const Duration(milliseconds: 6600));
        expect(ok, isFalse);
        expect(made.length, 3);
        expect(manager.lastFailure, failureKindFromError(Exception('connection refused')));
        expect(manager.lastFailure, isNot(FailureKind.timedOut));
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('a refused login stops at once', () {
      fakeAsync((async) {
        final made = <String>[];
        final manager = MqttManager(
          config: const BrokerConfig(
              id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp, username: 'zigdash'),
          password: 'old',
          clientFactory: scripted([_Behavior.succeed, _Behavior.refuseLogin], made),
        );
        manager.connect();
        async.flushMicrotasks();
        bool? ok;
        manager.reconnectLocal(const Duration(seconds: 15)).then((v) => ok = v);
        async.flushMicrotasks();
        expect(ok, isFalse);
        expect(made.length, 2, reason: 'no second try');
        expect(manager.lastFailure, FailureKind.loginRejected);
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('a disposed or user-disconnected manager returns false at once', () async {
      final made = <String>[];
      final disposed = MqttManager(
        config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
        password: '',
        clientFactory: scripted([_Behavior.succeed], made),
      );
      await disposed.dispose();
      expect(await disposed.reconnectLocal(const Duration(seconds: 10)), isFalse);
      final off = MqttManager(
        config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
        password: '',
        clientFactory: scripted([_Behavior.succeed], made),
      );
      off.disconnect();
      expect(await off.reconnectLocal(const Duration(seconds: 10)), isFalse);
      expect(made, isEmpty);
      await off.dispose();
    });

    test('an attempt in flight is dropped: the relay can\'t win it', () {
      fakeAsync((async) {
        final made = <String>[];
        final manager = MqttManager(
          config: withRelay(),
          password: '',
          homeProbe: (host, port) async => false,
          clientFactory: scripted([_Behavior.hang, _Behavior.succeed], made),
        );
        manager.connect(); // the local address hangs; the relay would join at 1.5 s
        async.elapse(const Duration(milliseconds: 100));
        bool? ok;
        manager.reconnectLocal(const Duration(seconds: 10)).then((v) => ok = v);
        async.elapse(const Duration(seconds: 3));
        expect(ok, isTrue);
        expect(manager.activeEndpoint, MqttEndpoint.local);
        expect(made, isNot(contains(relayCandidateHost)));
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('a disconnect() mid-flight: false, stays disconnected, nothing adopted or retried', () {
      fakeAsync((async) {
        final made = <String>[];
        final manager = MqttManager(
          config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
          password: '',
          clientFactory: scripted([_Behavior.succeed, _Behavior.slow], made),
        );
        manager.connect();
        async.flushMicrotasks();
        bool? ok;
        manager.reconnectLocal(const Duration(seconds: 10)).then((v) => ok = v);
        async.elapse(const Duration(seconds: 1));
        manager.disconnect();
        async.elapse(const Duration(seconds: 20));
        expect(ok, isFalse);
        expect(manager.status, MqttStatus.disconnected);
        expect(manager.isConnected, isFalse);
        expect(made.length, 2, reason: 'no retry after the disconnect');
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('a dispose() mid-flight: false, nothing adopted', () {
      fakeAsync((async) {
        final made = <String>[];
        final manager = MqttManager(
          config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
          password: '',
          clientFactory: scripted([_Behavior.succeed, _Behavior.slow], made),
        );
        manager.connect();
        async.flushMicrotasks();
        bool? ok;
        manager.reconnectLocal(const Duration(seconds: 10)).then((v) => ok = v);
        async.elapse(const Duration(seconds: 1));
        manager.dispose();
        async.elapse(const Duration(seconds: 20));
        expect(ok, isFalse);
        expect(manager.isConnected, isFalse);
        expect(made.length, 2);
      });
    });

    test('a second reconnectLocal mid-flight supersedes the first', () {
      fakeAsync((async) {
        final made = <String>[];
        final manager = MqttManager(
          config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
          password: '',
          clientFactory: scripted([_Behavior.succeed, _Behavior.hang, _Behavior.succeed], made),
        );
        manager.connect();
        async.flushMicrotasks();
        bool? first;
        bool? second;
        manager.reconnectLocal(const Duration(seconds: 3)).then((v) => first = v);
        async.elapse(const Duration(seconds: 1));
        manager.reconnectLocal(const Duration(seconds: 10)).then((v) => second = v);
        async.flushMicrotasks();
        expect(second, isTrue);
        async.elapse(const Duration(seconds: 10));
        expect(first, isFalse);
        expect(manager.status, MqttStatus.connected, reason: 'the first never says error over it');
        expect(manager.activeEndpoint, MqttEndpoint.local);
        expect(made.length, 3);
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('the home probes stop: the periodic one and the quick ones after Wi-Fi', () {
      fakeAsync((async) {
        var probes = 0;
        final made = <String>[];
        final manager = MqttManager(
          config: withRelay(),
          password: '',
          homeProbe: (host, port) async {
            probes++;
            return false;
          },
          clientFactory: scripted([_Behavior.fail, _Behavior.fail, _Behavior.hang], made),
        );
        manager.connect();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        expect(manager.activeEndpoint, MqttEndpoint.relay);
        async.elapse(const Duration(seconds: 50)); // the periodic probe is due at 60 s
        // Wi-Fi: the quick probes at 0.3, 2 and 5 s are set.
        manager.networkChanged(NetworkKind.wifiOrEthernet);
        manager.reconnectLocal(const Duration(seconds: 25));
        final before = probes;
        async.elapse(const Duration(seconds: 24));
        expect(probes, before);
        manager.dispose();
        async.flushMicrotasks();
      });
    });

    test('a socket still connecting at the deadline is closed when it lands', () {
      fakeAsync((async) {
        final clients = <_FakeClient>[];
        var i = 0;
        final manager = MqttManager(
          config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
          password: '',
          clientFactory: (c, id, {host}) {
            final client = _FakeClient(host ?? c.host, i++ == 0 ? _Behavior.succeed : _Behavior.slow);
            clients.add(client);
            return client;
          },
        );
        manager.connect();
        async.flushMicrotasks();
        bool? ok;
        manager.reconnectLocal(const Duration(seconds: 2)).then((v) => ok = v);
        async.elapse(const Duration(seconds: 2));
        expect(ok, isFalse);
        async.elapse(const Duration(seconds: 3)); // the late socket lands at 4 s
        expect(clients[1].connectionStatus!.state, mc.MqttConnectionState.disconnected);
        manager.dispose();
        async.flushMicrotasks();
      });
    });
    test('a socket landing after the 5 s try limit is closed too', () {
      fakeAsync((async) {
        final clients = <_FakeClient>[];
        var i = 0;
        final manager = MqttManager(
          config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
          password: '',
          clientFactory: (c, id, {host}) {
            final client = _FakeClient(host ?? c.host, i++ == 0 ? _Behavior.succeed : _Behavior.slower);
            clients.add(client);
            return client;
          },
        );
        manager.connect();
        async.flushMicrotasks();
        manager.reconnectLocal(const Duration(seconds: 10));
        async.elapse(const Duration(milliseconds: 7500)); // try 1 gave up at 5 s, its socket lands at 7 s
        expect(clients[1].connectionStatus!.state, mc.MqttConnectionState.disconnected);
        manager.dispose();
        async.elapse(const Duration(seconds: 10));
      });
    });
  });

  group('MqttHubLink over the manager', () {
    test('a password holding {value} arrives unchanged', () async {
      late _FakeClient client;
      final manager = MqttManager(
        config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
        password: '',
        clientFactory: (c, id, {host}) => client = _FakeClient(host ?? c.host, _Behavior.succeed),
      );
      await manager.connect();
      final payload = jsonEncode({
        'options': {
          'mqtt': {'user': 'zigdash', 'password': r'a{value}b$1'},
        },
      });
      MqttHubLink(manager).publish('zigbee2mqtt/bridge/request/options', payload);
      expect(client.sent.single, ('zigbee2mqtt/bridge/request/options', payload));
      await manager.dispose();
    });

    test('a failed publish prints the topic and the error, never the payload', () async {
      late _FakeClient client;
      final manager = MqttManager(
        config: const BrokerConfig(id: 'c', host: localHost, port: 1883, protocol: MqttProtocol.tcp),
        password: '',
        clientFactory: (c, id, {host}) => client = _FakeClient(host ?? c.host, _Behavior.succeed),
      );
      await manager.connect();
      client.publishFails = true;
      final lines = <String>[];
      runZoned(
        () => MqttHubLink(manager).publish('zigbee2mqtt/bridge/request/options', '{"password":"s3cret"}'),
        zoneSpecification: ZoneSpecification(print: (_, _, _, line) => lines.add(line)),
      );
      expect(lines.single, contains('zigbee2mqtt/bridge/request/options'));
      expect(lines.single, isNot(contains('s3cret')));
      await manager.dispose();
    });
  });
}

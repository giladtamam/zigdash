import 'dart:async';
import 'dart:math';

import 'package:meta/meta.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:rxdart/rxdart.dart';

import 'broker_config.dart';
import 'client_factory.dart';
import 'endpoint.dart';
import 'connection_failure.dart';
import 'hub_clock.dart';
import 'mqtt_status.dart';
import 'relay_link.dart';
import 'topic_matcher.dart';

class MqttRxMessage {
  const MqttRxMessage({
    required this.topic,
    required this.payload,
    required this.receivedAt,
    required this.connectionGeneration,
    this.retained = false,
  });
  final String topic;
  final String payload;
  final DateTime receivedAt;
  final int connectionGeneration;

  /// The broker handed it over as kept (on a subscribe), not as it was
  /// published: it says nothing about whether the sender is there now
  /// (docs/design/gate-press.md §4).
  final bool retained;
}

class _SubEntry {
  _SubEntry(this.pattern);
  final String pattern;
  final BehaviorSubject<MqttRxMessage> subject =
      BehaviorSubject<MqttRxMessage>();
  int refs = 0;

  /// Pending wire UNSUBSCRIBE after the last watcher left (see
  /// [MqttManager.releaseGrace]); cancelled if a watcher returns in time.
  Timer? release;

  /// The connection whose SUBACK for [pattern] last arrived; -1: none.
  int ackedGeneration = -1;

  /// Waiting for the next SUBACK ([MqttManager.subscribedOn]).
  final ackWaiters = <Completer<void>>[];
}

/// Builds the platform [mc.MqttClient] for a candidate host. Defaults to the
/// real [buildMqttClient]; tests inject a fake to exercise connect/timeout
/// behavior without a live broker.
typedef MqttClientFactory =
    mc.MqttClient Function(
      BrokerConfig config,
      String clientId, {
      String? host,
    });

typedef Now = DateTime Function();

/// Owns one MQTT client per [Connection]. Handles connect/disconnect, auto-reconnect
/// with exponential backoff, and ref-counted topic subscriptions multiplexed over a
/// single wire subscription per pattern.
class MqttManager {
  MqttManager({
    required this.config,
    required this.password,
    String? clientIdOverride,
    MqttClientFactory? clientFactory,
    BadCertWatcher? watchCert,
    Now? now,
    Future<bool> Function(String host, int port)? homeProbe,
    Duration homeProbeEvery = const Duration(seconds: 60),
    Duration Function()? elapsed,
  }) : _homeProbe = homeProbe,
       _elapsed = elapsed,
       _homeProbeEvery = homeProbeEvery,
       _clientIdOverride = clientIdOverride,
       _clientId = clientIdOverride ?? _shortClientId(config.id),
       _clientFactory = clientFactory ?? buildMqttClient,
       _watchCert = watchCert ?? watchBadCert,
       _now = now ?? DateTime.now;

  // MQTT 3.1 caps client identifiers at 23 chars and some broker builds
  // (notably the Mosquitto shipped on SMLIGHT SMHUB) reject longer IDs with
  // a "protocol error" disconnect even when negotiated as 3.1.1.
  //
  // The ID must also be unique per running client, not just per connection.
  // Two installs holding the same connection row (Android Auto Backup restored
  // onto a second phone or wall tablet, or two browser tabs of the web build)
  // used to send the same ID; the broker drops the older session on every
  // CONNECT, each side auto-reconnects, and both loop forever. Sessions are
  // clean, so a stable ID buys nothing: keep the connection tail for broker
  // logs and add a per-manager random part.
  //
  // Shape: "zd-" + 10 hex (connection) + 8 hex (instance) = 21 chars. The
  // "zd-" prefix is unchanged so prefix-based broker ACLs keep working.
  static final Random _idRandom = Random.secure();

  static String _shortClientId(String connectionId) {
    final clean = connectionId.replaceAll('-', '').toLowerCase();
    final tail = clean.length > 10 ? clean.substring(clean.length - 10) : clean;
    final rnd = _idRandom;
    final instance = List.generate(
      8,
      (_) => rnd.nextInt(16).toRadixString(16),
    ).join();
    return 'zd-$tail$instance';
  }

  /// Visible for tests: the client identifier this manager sends in CONNECT.
  String get clientId => _clientId;

  final BrokerConfig config;
  final String password;

  /// While connected through the ZigDash relay, asks every [_homeProbeEvery]
  /// whether the broker's own address answers again, and switches back to it
  /// (3.1): at home the broker wins.
  final Future<bool> Function(String host, int port)? _homeProbe;
  final Duration _homeProbeEvery;
  Timer? _homeProbeTimer;

  void _watchForHome(MqttEndpoint kind) {
    _homeProbeTimer?.cancel();
    _homeProbeTimer = null;
    final probe = _homeProbe;
    if (kind != MqttEndpoint.relay || probe == null) return;
    _homeProbeTimer = Timer.periodic(_homeProbeEvery, (_) async {
      if (_disposed || _endpoint.valueOrNull != MqttEndpoint.relay) return;
      if (!await probe(config.host, config.port)) return;
      if (_disposed || _endpoint.valueOrNull != MqttEndpoint.relay) return;
      _dropDeadConnection();
      unawaited(ensureConnected());
    });
  }
  /// The id of the current connection attempt. Each attempt gets a fresh
  /// random part: an abandoned attempt (see [ensureConnected]) can still
  /// reach the broker a moment later, and with the same id it would take over
  /// the session the command was just sent on (seen on Android after the
  /// app was frozen and thawed).
  String _clientId;
  final String? _clientIdOverride;
  final MqttClientFactory _clientFactory;

  /// Tells a broker certificate the phone doesn't trust apart from other
  /// failures (3.8.5); the real one is [watchBadCert].
  final BadCertWatcher _watchCert;
  final Now _now;

  /// The hub's clock for this connection (gate presses, the relay's seal
  /// time), made on first use (docs/design/gate-press.md §3.3).
  HubClock get hubClock =>
      _hubClock ??= HubClock(this, now: _now, elapsed: _elapsed);
  HubClock? _hubClock;
  final Duration Function()? _elapsed;

  /// The Home's gates ([ieees]) and this phone's gate id: with any gate,
  /// the hub's clock is asked on every connection.
  void setGates(Set<String> ieees, {required String from}) =>
      hubClock.setGates(ieees.isNotEmpty, from: from);

  /// The relay connection, while that is the one in use.
  RelayLink? get relayLink => switch (_client) {
    final RelayLink link => link,
    _ => null,
  };

  mc.MqttClient? _client;
  StreamSubscription<List<mc.MqttReceivedMessage<mc.MqttMessage>>>? _updatesSub;
  Timer? _reconnectTimer;
  bool _userInitiatedDisconnect = false;
  bool _connectInFlight = false;

  /// Bumped for every connect attempt; an attempt that finds it changed was
  /// abandoned by [ensureConnected] and must not touch any state.
  int _attempt = 0;

  /// Set once the current attempt has outlived its whole time budget (every
  /// candidate's timeout): only then does [ensureConnected] abandon it, which
  /// happens when Android froze the app mid-connect. A live attempt is waited
  /// for, so a tap away from home never cuts the remote try short, and two
  /// quick resumes don't start two connections.
  bool _attemptHung = false;
  Timer? _hungTimer;

  Duration get _attemptBudget => Duration(
      milliseconds: endpointCandidates(config)
              .fold<int>(0, (sum, c) => sum + c.timeoutMs) +
          500);

  /// When the broker last showed it's there (a message, a PINGRESP or the
  /// CONNACK). A connection silent for longer than the keep-alive is dead,
  /// usually because Android froze the app.
  DateTime? _lastActivity;
  bool _reconnectInProgress = false;
  bool _disposed = false;
  int _backoffMs = _initialBackoffMs;
  int _connectionGeneration = 0;

  int get connectionGeneration => _connectionGeneration;

  /// When the current connection came up (the phone's clock); null before
  /// the first one.
  DateTime? get connectedAt => _connectedAt;
  DateTime? _connectedAt;

  static const _initialBackoffMs = 1000;
  // Capped low for a foreground app: a 2-minute ceiling meant that after a few
  // failures the user could open the app and sit disconnected for minutes.
  static const _maxBackoffMs = 30000;

  final _status = BehaviorSubject<MqttStatus>.seeded(MqttStatus.disconnected);
  Stream<MqttStatus> get status$ => _status.stream;

  /// True only when the underlying client has a live connection — used by
  /// callers (e.g. AutomationConfigPublisher) that need to know whether a
  /// retained publish will actually reach the broker right now.
  bool get isConnected =>
      _client?.connectionStatus?.state == mc.MqttConnectionState.connected;

  MqttStatus get status => _status.value;

  final _endpoint = BehaviorSubject<MqttEndpoint?>.seeded(null);
  Stream<MqttEndpoint?> get endpoint$ => _endpoint.stream;
  MqttEndpoint? get activeEndpoint => _endpoint.valueOrNull;

  void _emitEndpoint(MqttEndpoint? e) {
    if (_disposed || _endpoint.isClosed) return;
    _endpoint.add(e);
    // 3.1.7: through the relay the device list never arrives; a screen
    // already waiting for it gets the one saved at home.
    if (e == MqttEndpoint.relay) {
      for (final entry in _subs.values) {
        final saved = _lastKnown[entry.pattern];
        if (saved != null && !entry.subject.hasValue && _replayable(entry.pattern)) {
          entry.subject.add(saved);
        }
      }
    }
  }

  /// Saved Zigbee2MQTT bridge data (the device list, 3.1.7) stands in only
  /// through the relay. At home the live list always wins: a saved one could
  /// miss a device paired since.
  bool _replayable(String topic) =>
      !topic.contains('/bridge/') || activeEndpoint == MqttEndpoint.relay;

  String? _lastError;
  String? get lastError => _lastError;

  /// Why the last connect attempt failed, as a fixed kind (never the error
  /// text, which names the host). The first candidate's failure wins, so a
  /// remote fallback doesn't hide why the local address failed. Null after a
  /// successful connect.
  FailureKind? _lastFailure;
  FailureKind? get lastFailure => _lastFailure;
  FailureKind? _attemptFailure;

  final Map<String, _SubEntry> _subs = {};

  /// Values saved from earlier sessions, by exact topic, until live data
  /// replaces them. They carry connection generation -1, so readers treat
  /// them as last known, never fresh.
  final Map<String, MqttRxMessage> _lastKnown = {};

  /// The newest message per topic received in this app session.
  final Map<String, MqttRxMessage> _latest = {};

  /// The newest message for every topic starting with [prefix]: this
  /// session's live messages, else saved last-known values. Lets a
  /// wildcard subscriber start from what is already known, since only
  /// exact-topic subscriptions replay.
  List<MqttRxMessage> latestUnder(String prefix) => [
        for (final m in _latest.values)
          if (m.topic.startsWith(prefix)) m,
        for (final m in _lastKnown.values)
          if (m.topic.startsWith(prefix) && !_latest.containsKey(m.topic) && !m.topic.contains('/bridge/')) m,
      ];

  /// The newest message for every topic starting with [prefix] received
  /// in this app session only, never a value saved from an earlier one
  /// (3.1.7). Through the relay every retained message arrives once, at
  /// connect, so a wildcard subscriber opened later starts from these.
  List<MqttRxMessage> liveUnder(String prefix) => [
        for (final m in _latest.values)
          if (m.topic.startsWith(prefix)) m,
      ];

  /// Seeds saved values (loaded before [connect]). A later subscription to
  /// an exact topic starts with its saved value. [asLive] (the demo, which
  /// never connects) seeds them as this session's values, so bridge topics
  /// such as the device list replay too (3.6.3).
  void seedLastKnown(Iterable<MqttRxMessage> messages, {bool asLive = false}) {
    for (final m in messages) {
      _lastKnown[m.topic] = m;
      if (asLive) _latest[m.topic] = m;
      final entry = _subs[m.topic];
      if (entry != null && !entry.subject.hasValue && (asLive || _replayable(m.topic))) entry.subject.add(m);
    }
  }

  final _commandsSent = StreamController<String>.broadcast();
  final _messages = StreamController<MqttRxMessage>.broadcast();

  /// Topics of commands published through [publish], as they are sent.
  Stream<String> get commandsSent => _commandsSent.stream;

  /// Every message received on this connection's subscriptions.
  Stream<MqttRxMessage> get messages => _messages.stream;

  // Guarded status emit. After [dispose] every call becomes a no-op so a
  // late-firing reconnect timer or an async tail of an in-flight connect()
  // cannot crash with "Cannot add new events after calling close".
  void _emit(MqttStatus s) {
    if (_disposed || _status.isClosed) return;
    _status.add(s);
    if (s == MqttStatus.connected) {
      for (final w in _connectedWaiters) {
        if (!w.isCompleted) w.complete(true);
      }
      _connectedWaiters.clear();
    }
  }

  /// [ensureConnected] callers, told directly (not through the stream) when
  /// the connection comes up, or that every candidate failed.
  final _connectedWaiters = <Completer<bool>>[];
  StreamSubscription<Object?>? _ackSub;

  void _failWaiters() {
    for (final w in _connectedWaiters) {
      if (!w.isCompleted) w.complete(false);
    }
    _connectedWaiters.clear();
  }

  Future<void> connect() async {
    if (_disposed) return;
    _userInitiatedDisconnect = false;
    if (_connectInFlight || _status.value == MqttStatus.connected) return;
    _connectInFlight = true;
    final attempt = ++_attempt;
    _attemptHung = false;
    _hungTimer?.cancel();
    _hungTimer = Timer(_attemptBudget, () => _attemptHung = true);
    _clientId = _clientIdOverride ?? _shortClientId(config.id);
    try {
      await _connect(attempt);
    } finally {
      if (attempt == _attempt) {
        _connectInFlight = false;
        _hungTimer?.cancel();
      }
    }
  }

  Future<void> _connect(int attempt) async {
    final attemptStatus = _reconnectInProgress
        ? MqttStatus.reconnecting
        : MqttStatus.connecting;
    if (_status.value != attemptStatus) _emit(attemptStatus);
    _emitEndpoint(null);
    _attemptFailure = null;

    for (final cand in endpointCandidates(config)) {
      final mc.MqttClient client;
      try {
        client = _buildClient(cand.host, cand.timeoutMs);
      } on UnsupportedError catch (e) {
        // Configuration mismatch (e.g. TCP requested in a browser) — not
        // transient, and the fallback host shares the same protocol, so abort
        // entirely without scheduling a reconnect.
        _lastError = e.toString();
        _emit(MqttStatus.error);
        _failWaiters();
        return;
      } catch (e) {
        _lastError = e.toString();
        _attemptFailure ??= failureKindFromError(e);
        continue; // transient build failure — try the next candidate
      }
      if (_disposed) {
        client.disconnect();
        return;
      }
      _client = client;
      // Fresh for each candidate: a remote try after a local TLS failure
      // starts clean (3.8.5).
      var sawBadCert = false;
      _watchCert(client, config, () => sawBadCert = true);

      try {
        // Hard wall on the whole connect. mqtt_client's connectTimeoutPeriod
        // only bounds the post-TCP CONNACK wait — the underlying Socket.connect
        // has NO timeout, so a remote host whose SYN goes unanswered (Tailscale
        // re-establishing, node asleep, blackholed LAN IP) would otherwise hang
        // for the OS default (tens of seconds), wedging us in `connecting` while
        // the guard above turns every reconnect into a no-op. Timing out here
        // makes the per-candidate budgets in endpoint.dart actually effective.
        await connectAsV31(client, config.username, password)
            .timeout(Duration(milliseconds: cand.timeoutMs));
      } on TimeoutException catch (_) {
        if (attempt != _attempt) {
          client.disconnect();
          return;
        }
        _lastError =
            'Connect timed out (${cand.timeoutMs} ms) for ${cand.host}';
        _attemptFailure ??= FailureKind.timedOut;
        client.disconnect();
        continue; // host unreachable within budget — try the next candidate
      } on Exception catch (e) {
        if (attempt != _attempt) {
          client.disconnect();
          return;
        }
        _lastError = e.toString();
        _attemptFailure ??= _failureOf(e, client, sawBadCert: sawBadCert);
        client.disconnect();
        continue; // unreachable / refused — try the next candidate
      }
      if (_disposed || attempt != _attempt) {
        client.disconnect();
        return;
      }
      if (client.connectionStatus?.state != mc.MqttConnectionState.connected) {
        _lastError = 'Connect failed (no CONNACK)';
        _attemptFailure ??= _failureOf(
          null,
          client,
          sawBadCert: sawBadCert,
        );
        client.disconnect();
        continue;
      }

      // Connected on this candidate. Only now wire the disconnect handler:
      // calling client.disconnect() on a *failed* candidate above fires
      // mqtt_client's onDisconnected (solicited) while _userInitiatedDisconnect
      // is false, which would otherwise schedule a phantom reconnect during
      // normal candidate fallback.
      client.onDisconnected = () => _onDisconnected(client);
      final connectionGeneration = ++_connectionGeneration;
      _lastError = null;
      _lastFailure = null;
      _lastActivity = _now();
      _connectedAt = _lastActivity;
      // Any sign the broker is there counts: PINGRESP, SUBACK, PUBACK.
      client.pongCallback = () => _lastActivity = _now();
      client.onSubscribed = (topic) {
        _lastActivity = _now();
        // A late SUBACK from a client already replaced isn't this
        // connection's.
        if (!identical(client, _client)) return;
        // Retained messages for the pattern follow this SUBACK.
        final e = _subs[topic];
        if (e == null) return;
        e.ackedGeneration = connectionGeneration;
        for (final w in e.ackWaiters) {
          if (!w.isCompleted) w.complete();
        }
        e.ackWaiters.clear();
      };
      // A refused subscription: nobody waits out a cap for it.
      client.onSubscribeFail = (topic) {
        if (!identical(client, _client)) return;
        final e = _subs[topic];
        if (e == null) return;
        for (final w in e.ackWaiters) {
          if (!w.isCompleted) {
            w.completeError(StateError('subscription to $topic refused'));
          }
        }
        e.ackWaiters.clear();
      };
      _ackSub?.cancel();
      _ackSub = client.published?.listen((_) => _lastActivity = _now());
      _emitEndpoint(cand.kind);
      _watchForHome(cand.kind);
      _backoffMs = _initialBackoffMs;
      await _updatesSub?.cancel();
      _updatesSub = client.updates?.listen(
        (events) => _onUpdates(events, connectionGeneration),
      );
      for (final pattern in _subs.keys) {
        client.subscribe(pattern, mc.MqttQos.atLeastOnce);
      }
      _emit(MqttStatus.connected);
      _reconnectInProgress = false;
      return;
    }

    // All candidates failed.
    if (attempt != _attempt) return;
    _lastFailure = _attemptFailure ?? FailureKind.unknown;
    _emit(MqttStatus.error);
    _failWaiters();
    _scheduleReconnect();
  }

  /// A refused login is the broker's CONNACK code; a certificate the phone
  /// doesn't trust, or another TLS failure, is said as such (3.8.5);
  /// anything else that got past TCP without a CONNACK isn't an MQTT broker
  /// we can talk to.
  static FailureKind _failureOf(
    Object? error,
    mc.MqttClient client, {
    bool sawBadCert = false,
  }) {
    final code = client.connectionStatus?.returnCode;
    if (code == mc.MqttConnectReturnCode.notAuthorized ||
        code == mc.MqttConnectReturnCode.badUsernameOrPassword) {
      return FailureKind.loginRejected;
    }
    if (sawBadCert) return FailureKind.tlsUntrusted;
    if (isTlsFailure(error)) return FailureKind.tlsFailed;
    if (error == null) return FailureKind.notMqtt;
    if (error is mc.NoConnectionException) {
      return failureKindFromMessage(error.toString());
    }
    return failureKindFromError(error);
  }

  /// Force an immediate reconnect, bypassing any pending backoff timer. Called
  /// when the app returns to the foreground: a backgrounded socket is usually
  /// dead and the next scheduled attempt may be up to [_maxBackoffMs] away, so
  /// we reset the backoff and retry now. No-op if already connected/connecting
  /// or if the user explicitly disconnected.
  void reconnectNow() {
    if (_disposed || _userInitiatedDisconnect) return;
    unawaited(ensureConnected());
    // Back in the foreground: the hub's clock may have moved (§3.3).
    _hubClock?.reping();
  }

  /// Connects now for a command (a shortcut tap) or a return to the app,
  /// never waiting on what came before: a connection silent for longer than
  /// the keep-alive is replaced, a hung attempt is abandoned, and a pending
  /// backoff is skipped. True once connected, false after [timeout].
  /// Measured on a real phone, this turns a 2.2 s tap into about 0.2 s
  /// (docs/design/roadmap-post-2.0.md, 2.1 §1).
  /// [maxSilence] tightens what counts as stale: a shortcut tap passes a few
  /// seconds, because Android freezes an idle background app within seconds
  /// and its socket dies without the manager hearing about it.
  Future<bool> ensureConnected({
    Duration timeout = const Duration(seconds: 8),
    Duration? maxSilence,
  }) async {
    if (_disposed || _userInitiatedDisconnect) return false;
    final status = _status.value;
    if (status == MqttStatus.connected) {
      if (!_isStale(maxSilence)) return true;
      _dropDeadConnection();
    } else if (_connectInFlight && !_attemptHung) {
      final waiter = Completer<bool>();
      _connectedWaiters.add(waiter);
      return waiter.future.timeout(timeout, onTimeout: () {
        _connectedWaiters.remove(waiter);
        return false;
      });
    } else if (_connectInFlight) {
      _attempt++; // the hung attempt bails at its next step
      _connectInFlight = false;
    }
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _backoffMs = _initialBackoffMs;
    final waiter = Completer<bool>();
    _connectedWaiters.add(waiter);
    unawaited(connect());
    return waiter.future.timeout(timeout, onTimeout: () {
      _connectedWaiters.remove(waiter);
      return false;
    });
  }

  bool _isStale([Duration? maxSilence]) {
    final last = _lastActivity;
    if (last == null) return false;
    final limit =
        maxSilence ?? Duration(milliseconds: config.keepAliveSeconds * 1500);
    return _now().difference(last) > limit;
  }

  void _dropDeadConnection() {
    final client = _client;
    _client = null;
    _updatesSub?.cancel();
    _updatesSub = null;
    client?.onDisconnected = null;
    client?.disconnect();
    _reconnectInProgress = true;
    _emitEndpoint(null);
    _emit(MqttStatus.reconnecting);
  }

  void disconnect() {
    _homeProbeTimer?.cancel();
    _homeProbeTimer = null;
    _userInitiatedDisconnect = true;
    _reconnectInProgress = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _updatesSub?.cancel();
    _updatesSub = null;
    _client?.disconnect();
    _client = null;
    _emitEndpoint(null);
    _emit(MqttStatus.disconnected);
  }

  Future<void> dispose() async {
    _homeProbeTimer?.cancel();
    _disposed = true;
    _hubClock?.dispose();
    _hungTimer?.cancel();
    _ackSub?.cancel();
    for (final w in _connectedWaiters) {
      if (!w.isCompleted) w.complete(false);
    }
    _connectedWaiters.clear();
    for (final e in _subs.values) {
      e.release?.cancel();
    }
    disconnect();
    // Iterate a copy: closing a subject runs listeners' onDone, which can
    // synchronously unsubscribe (and remove from _subs) — mutating the map
    // during iteration crashed with ConcurrentModificationError on shutdown
    // or broker switch.
    for (final e in _subs.values.toList()) {
      await e.subject.close();
    }
    _subs.clear();
    await _endpoint.close();
    await _status.close();
    await _commandsSent.close();
    await _messages.close();
  }

  /// Ref-counted. Returns a broadcast stream filtered to topics matching [pattern].
  /// First watcher triggers a wire SUBSCRIBE; subsequent watchers share it.
  Stream<MqttRxMessage> subscribe(String pattern) {
    final pending = _subs[pattern];
    if (pending != null && pending.release != null) {
      // A watcher came back within the grace period: keep the live wire
      // subscription and replay the last value from the subject.
      pending.release!.cancel();
      pending.release = null;
    }
    var entry = _subs[pattern];
    if (entry == null) {
      // In the map before the SUBSCRIBE: the relay acknowledges it at once,
      // inside client.subscribe, and the SUBACK must find its entry.
      final e = entry = _subs[pattern] = _SubEntry(pattern);
      final client = _client;
      if (client?.connectionStatus?.state == mc.MqttConnectionState.connected) {
        try {
          client!.subscribe(pattern, mc.MqttQos.atLeastOnce);
        } catch (e) {
          // ignore: avoid_print
          print('[MqttManager] subscribe failed for pattern "$pattern": $e');
        }
      }
      // A returning watcher starts from the newest value: this session's,
      // else one saved from an earlier session. Without this, a tile that
      // was off screen past the grace period came back empty, and since
      // devices are asked for state once per connection, stayed empty.
      final saved = _latest[pattern] ?? (_replayable(pattern) ? _lastKnown[pattern] : null);
      if (saved != null) e.subject.add(saved);
    }
    entry.refs++;
    return entry.subject.stream;
  }

  /// Completes once the broker has acknowledged [pattern]'s subscription
  /// (its SUBACK) on the current connection, at once when it already has
  /// (a watcher back within [releaseGrace] sends no new SUBSCRIBE). The
  /// broker sends the pattern's retained messages right after it, so a
  /// quiet time measured from here means "nothing retained", not "not
  /// arrived yet". Pending until a connection acknowledges it (never for a
  /// pattern nobody subscribed to); callers bound the wait. Fails with a
  /// [StateError] when the broker refuses the subscription.
  Future<void> subscribedOn(String pattern) {
    final e = _subs[pattern];
    if (e == null) return Completer<void>().future;
    if (isConnected && e.ackedGeneration == _connectionGeneration) {
      return Future<void>.value();
    }
    final c = Completer<void>();
    e.ackWaiters.add(c);
    return c.future;
  }

  /// How long a topic stays subscribed after its last watcher leaves.
  ///
  /// Screens rebuild and tiles re-subscribe within a frame. Sending
  /// UNSUBSCRIBE and SUBSCRIBE back to back loses live updates on aedes (the
  /// broker in Node-RED's aedes node): it applies the UNSUBSCRIBE after the
  /// new SUBSCRIBE. Waiting avoids that, keeps the last value for a returning
  /// tile, and saves SUBSCRIBE churn when navigating back and forth.
  static const releaseGrace = Duration(seconds: 3);

  /// Decrements the ref count. After the last release the topic keeps its
  /// wire subscription for [releaseGrace], then UNSUBSCRIBE is sent.
  void unsubscribe(String pattern) {
    final e = _subs[pattern];
    if (e == null || e.refs <= 0) return;
    e.refs--;
    if (e.refs > 0) return;
    e.release?.cancel();
    e.release = Timer(releaseGrace, () {
      if (_subs[pattern] != e || e.refs > 0) return;
      final client = _client;
      if (client?.connectionStatus?.state == mc.MqttConnectionState.connected) {
        sendUnsubscribe(client!, pattern);
      }
      e.subject.close();
      e.ackWaiters.clear();
      _subs.remove(pattern);
    });
  }

  /// Sends UNSUBSCRIBE with the QoS 1 flag the spec requires.
  ///
  /// mqtt_client only sets that flag in MQTT 3.1.1 mode, and ZigDash speaks
  /// MQTT 3.1 (MQIsdp) for SMLIGHT brokers, so the packet went out as 0xA0
  /// instead of 0xA2. Mosquitto 2 rejects that as a malformed packet and drops
  /// the connection, so every tile leaving the screen forced a reconnect.
  ///
  /// The library picks the header from the global [mc.Protocol.version] while
  /// it writes the packet, synchronously inside [mc.MqttClient.unsubscribe].
  /// Switching it for exactly that call fixes the header and changes nothing
  /// else: the rest of the UNSUBSCRIBE is identical in 3.1 and 3.1.1.
  @visibleForTesting
  static void sendUnsubscribe(mc.MqttClient client, String pattern) {
    final saved = mc.Protocol.version;
    mc.Protocol.version = mc.MqttClientConstants.mqttV311ProtocolVersion;
    try {
      client.unsubscribe(pattern);
    } finally {
      mc.Protocol.version = saved;
    }
  }

  /// Makes mqtt_client encode and decode under MQTT 3.1.1 rules.
  ///
  /// mqtt_client keeps the protocol version in a global and reads it for
  /// every packet. Under 3.1 it rejects topics with characters beyond ASCII
  /// (InvalidTopicException), and mis-measures received topics that have
  /// them, so a device named in Hebrew could be neither controlled nor read.
  /// 3.1.1 handles both. Only the CONNECT packet must still say 3.1, for the
  /// SMHUB's broker; [connectAsV31] does that.
  @visibleForTesting
  static void useProtocolRules() {
    mc.Protocol.version = mc.MqttClientConstants.mqttV311ProtocolVersion;
    mc.Protocol.name = mc.MqttClientConstants.mqttV311ProtocolName;
  }

  /// Connects [client] introducing itself as MQTT 3.1 (MQIsdp): the
  /// Mosquitto build on SMLIGHT SMHUB disconnects 3.1.1 CONNECT packets with
  /// "protocol error", even though they're spec-valid.
  ///
  /// [mc.MqttClient.connect] copies the global version into the CONNECT
  /// packet synchronously, before its first await, so switching the global
  /// for exactly that call is enough; everything after it, the CONNACK
  /// included, runs under [useProtocolRules].
  @visibleForTesting
  static Future<mc.MqttClientConnectionStatus?> connectAsV31(
      mc.MqttClient client, String? username, String? password) {
    mc.Protocol.version = mc.MqttClientConstants.mqttV31ProtocolVersion;
    mc.Protocol.name = mc.MqttClientConstants.mqttV31ProtocolName;
    try {
      return client.connect(username, password);
    } finally {
      useProtocolRules();
    }
  }

  /// Publishes [value] using [template], substituting `{value}` with [value]'s string form.
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    final client = _client;
    if (client == null ||
        client.connectionStatus?.state != mc.MqttConnectionState.connected) {
      return;
    }
    final payload = template.replaceAll('{value}', value.toString());
    // addUTF8String, NOT addString: addString delegates to addUTF16String,
    // which mangles any code unit > 255 (e.g. Hebrew device/panel names),
    // corrupting the published bytes. addUTF8String encodes proper UTF-8.
    final builder = mc.MqttClientPayloadBuilder()..addUTF8String(payload);
    try {
      client.publishMessage(topic, qos, builder.payload!, retain: retain);
      if (!_commandsSent.isClosed) _commandsSent.add(topic);
    } catch (e) {
      // Swallowed so a misconfigured panel doesn't crash the widget tree.
      // ignore: avoid_print
      print('[MqttManager] publish failed for topic "$topic": $e');
    }
  }

  mc.MqttClient _buildClient(String host, int timeoutMs) {
    final client = _clientFactory(config, _clientId, host: host);
    // Through the relay every command is sealed in hub time once known.
    if (client case final RelayLink link) link.sealTime = hubClock.sealTime;
    client.logging(on: false);
    // CONNECT says MQTT 3.1 (connectAsV31); every other packet follows
    // 3.1.1 rules, so topics may hold any language.
    useProtocolRules();
    client.keepAlivePeriod = config.keepAliveSeconds;
    client.connectTimeoutPeriod =
        timeoutMs; // ms; per-candidate (LAN probe vs standard)
    client.autoReconnect = false; // we manage reconnects ourselves
    // onDisconnected is wired in connect() only after a candidate reaches
    // `connected`, so failed-candidate disconnects don't trigger a reconnect.
    client.connectionMessage = mc.MqttConnectMessage()
        .withClientIdentifier(_clientId)
        .startClean();
    return client;
  }

  void _onUpdates(
    List<mc.MqttReceivedMessage<mc.MqttMessage>> events,
    int connectionGeneration,
  ) {
    _lastActivity = _now();
    for (final event in events) {
      final pub = event.payload;
      if (pub is! mc.MqttPublishMessage) continue;
      final payload = mc.MqttPublishPayload.bytesToStringAsString(
        pub.payload.message,
      );
      _fanOut(
        MqttRxMessage(
          topic: event.topic,
          payload: payload,
          receivedAt: _now(),
          connectionGeneration: connectionGeneration,
          retained: pub.header?.retain ?? false,
        ),
      );
    }
  }

  void _onDisconnected(mc.MqttClient client) {
    if (!identical(client, _client)) return;
    if (_userInitiatedDisconnect || _disposed) return;
    _reconnectInProgress = true;
    _emit(MqttStatus.reconnecting);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_userInitiatedDisconnect || _disposed) return;
    _reconnectTimer?.cancel();
    final delay = _backoffMs;
    _backoffMs = min(_backoffMs * 2, _maxBackoffMs);
    _reconnectTimer = Timer(Duration(milliseconds: delay), () {
      if (_userInitiatedDisconnect || _disposed) return;
      connect();
    });
  }

  void _fanOut(MqttRxMessage message) {
    _lastKnown.remove(message.topic);
    _latest[message.topic] = message;
    if (!_messages.isClosed) _messages.add(message);
    for (final entry in _subs.values) {
      if (topicMatches(entry.pattern, message.topic)) {
        entry.subject.add(message);
      }
    }
  }
}

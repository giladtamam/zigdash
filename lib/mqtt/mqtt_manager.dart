import 'dart:async';
import 'dart:math';

import 'package:meta/meta.dart';
import 'package:mqtt_client/mqtt_client.dart' as mc;
import 'package:rxdart/rxdart.dart';
import 'package:typed_data/typed_data.dart' as typed;

import 'broker_config.dart';
import 'client_factory.dart';
import 'endpoint.dart';
import 'connection_failure.dart';
import 'home_address.dart';
import 'hub_clock.dart';
import 'mqtt_status.dart';
import 'net_switch.dart';
import 'page_door.dart';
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

  /// The connection that refused [pattern]; -1: none. Remembered, so
  /// whoever asks after the refusal hears it at once instead of sitting
  /// out its limit (docs/design/plus-all-z2m.md §1). An acknowledgement
  /// clears it.
  int failedGeneration = -1;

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

/// Stands in for a hub in memory (the demo home, which has no broker): what
/// comes back for [payload] sent to [topic]
/// (docs/design/demo-home-taps.md).
typedef PretendHub =
    Iterable<MqttRxMessage> Function(
      String topic,
      String payload,
      DateTime now,
    );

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
    bool? oldNetSwitch,
    PretendHub? pretendHub,
  }) : _homeProbe = homeProbe,
       _pretendHub = pretendHub,
       _elapsed = elapsed,
       _old = oldNetSwitch ?? netSwitchOld,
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

  /// The manager's clock: the one [MqttRxMessage.receivedAt], [connectedAt]
  /// and [subscribeSentAt] are stamped with (a test's fake clock).
  DateTime now() => _now();

  /// Visible for tests: the client identifier this manager sends in CONNECT.
  String get clientId => _clientId;

  final BrokerConfig config;
  final String password;

  /// While connected through the ZigDash relay, asks every [_homeProbeEvery]
  /// whether the broker's own address answers again, and switches back to it
  /// (3.1): at home the broker wins. Also the race's TCP check: the relay
  /// doesn't join while the broker's address has taken a TCP connect.
  final Future<bool> Function(String host, int port)? _homeProbe;
  final Duration _homeProbeEvery;
  Timer? _homeProbeTimer;

  /// The quick probes after landing on Wi-Fi while on the relay: DHCP and
  /// routes take a few seconds to settle.
  static const homeProbeSoon = [
    Duration(milliseconds: 300),
    Duration(seconds: 2),
    Duration(seconds: 5),
  ];
  List<Timer> _homeProbeSoon = const [];

  void _watchForHome(MqttEndpoint kind) {
    _homeProbeTimer?.cancel();
    _homeProbeTimer = null;
    if (kind != MqttEndpoint.relay || _homeProbe == null) return;
    _homeProbeTimer = Timer.periodic(_homeProbeEvery, (_) => _probeHome());
  }

  void _probeHomeSoon() {
    for (final t in _homeProbeSoon) {
      t.cancel();
    }
    if (_homeProbe == null) return;
    _homeProbeSoon = [for (final d in homeProbeSoon) Timer(d, _probeHome)];
  }

  /// Whether a TCP answer from the home's own address means "at home". A
  /// broker's does, as ever. A Home Assistant or Zigbee2MQTT-page address
  /// that is not a home address (Nabu Casa, a tunnel) answers TCP from
  /// anywhere, also while it refuses the sign-in: such a home would leave
  /// the relay at every probe and land on it again.
  bool get _homeOnlyAtHome {
    if (!config.notBroker) return true;
    final at = homeTcpAddress(config);
    return at != null && isHomeAddress(at.host);
  }

  Future<void> _probeHome() async {
    final probe = _homeProbe;
    if (probe == null) return;
    if (_disposed || _endpoint.valueOrNull != MqttEndpoint.relay) return;
    // A Home Assistant address that doesn't parse is never probed, nor one
    // that answers from anywhere ([_homeOnlyAtHome]).
    final at = homeTcpAddress(config);
    if (at == null || !_homeOnlyAtHome) return;
    if (!await probe(at.host, at.port)) return;
    if (_disposed || _endpoint.valueOrNull != MqttEndpoint.relay) return;
    _log('home answers: leaving the relay');
    _dropDeadConnection();
    unawaited(ensureConnected());
  }

  /// [netSwitchOld]: reconnect as before the network-switch fix.
  final bool _old;

  /// The network the phone is on; null until first heard.
  NetworkKind? _network;
  NetworkKind? get network => _network;

  /// When the network last changed or the app came back: for a while
  /// after, a tap trusts only a connection that spoke recently.
  DateTime? _networkAt;

  /// The network the attempt in flight was planned for, and when it started.
  NetworkKind? _attemptNetwork;
  DateTime? _attemptStartedAt;
  /// The liveness check in flight ([_checkAlive]); a tap waits for it.
  Future<bool>? _aliveCheck;

  void _log(String line) => netLog?.call(
      '[net] ${config.id.length > 4 ? config.id.substring(0, 4) : config.id} $line');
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

  /// The page door, while the connection in use is Zigbee2MQTT's page
  /// (never through the relay, where a page home has no door).
  PageDoorLink? get pageDoor => switch (_client) {
    final PageDoorLink link => link,
    _ => null,
  };

  /// The door of whichever page connection is current: waiting before the
  /// first one, and again with every new one. A manager that never
  /// connects through a page stays waiting; ask [pageDoor] first.
  PageDoorState get doorState => _door.value;
  Stream<PageDoorState> get doorState$ => _door.stream;
  final _door = BehaviorSubject<PageDoorState>.seeded(
    PageDoorState.waiting,
    sync: true,
  );
  StreamSubscription<PageDoorState>? _doorSub;

  void _followDoor(mc.MqttClient client) {
    _doorSub?.cancel();
    _doorSub = null;
    if (client case final PageDoorLink link) {
      _onDoor(link.doorState);
      // Followed until the next connection replaces it: a socket that
      // closes ends as no door, which releases whoever waits on it.
      _doorSub = link.doorState$.listen(_onDoor);
    }
  }

  void _onDoor(PageDoorState state) {
    if (state == PageDoorState.waiting) {
      // A new hello: what the last one refused is asked again, so a caller
      // meanwhile waits for the answer.
      for (final e in _subs.values) {
        if (PageDoorTopics.sendsOut(e.pattern)) e.failedGeneration = -1;
      }
    }
    if (!_disposed && !_door.isClosed && _door.value != state) _door.add(state);
  }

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

  // Still the sum: in the worst case the relay starts only after the
  // broker's addresses failed (their TCP was up).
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

  /// When the last connection dropped (the phone's clock): set before the
  /// drop is told on [endpoint$] or [status$]; null while connected or
  /// before the first connection.
  DateTime? get droppedAt => _droppedAt;
  DateTime? _droppedAt;

  void _noteDrop() {
    if (_connectedAt != null && _droppedAt == null) _droppedAt = _now();
  }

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

  /// The demo home's stand-in for a hub; null in every real home.
  final PretendHub? _pretendHub;
  bool get hasPretendHub => _pretendHub != null;

  /// Whether a command sent now reaches something that answers: the broker,
  /// or the demo's pretend hub, which needs no connection.
  bool get takesCommands => !_disposed && (hasPretendHub || isConnected);

  /// The IP address the live connection reached, or null ([connectedAddress]).
  String? get connectedIp {
    final client = _client;
    return client == null || !isConnected ? null : connectedAddress(client);
  }

  MqttStatus get status => _status.value;

  final _endpoint = BehaviorSubject<MqttEndpoint?>.seeded(null);
  Stream<MqttEndpoint?> get endpoint$ => _endpoint.stream;
  MqttEndpoint? get activeEndpoint => _endpoint.valueOrNull;

  void _emitEndpoint(MqttEndpoint? e) {
    if (_disposed || _endpoint.isClosed) return;
    if (e == null) _noteDrop();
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

  /// When each pattern's SUBSCRIBE last went on the wire on the current
  /// connection ([subscribeSentAt]).
  final Map<String, DateTime> _subscribeSentAt = {};

  /// When [pattern]'s SUBSCRIBE last went on the wire on the current
  /// connection: set when [subscribe] sends one and when a new connection
  /// re-sends every pattern; null while not connected, or when no
  /// SUBSCRIBE went out (it threw). The broker's retained copies follow it,
  /// so a message received before it may be one the broker has since
  /// replaced (docs/design/automation-reliability.md 1.3).
  DateTime? subscribeSentAt(String pattern) =>
      isConnected ? _subscribeSentAt[pattern] : null;

  /// Values saved from earlier sessions, by exact topic, until live data
  /// replaces them. They carry connection generation -1, so readers treat
  /// them as last known, never fresh.
  final Map<String, MqttRxMessage> _lastKnown = {};

  /// The newest message per topic received in this app session.
  final Map<String, MqttRxMessage> _latest = {};

  /// The newest message per topic sent while a connection of this app
  /// session listened: never one the broker handed over as kept, nor one
  /// saved from an earlier session.
  final Map<String, MqttRxMessage> _lastLive = {};

  /// [topic]'s newest live message in this app session, whoever watched
  /// it then (a gate page's "Last seen"). A subscription replays only the
  /// newest message, which a kept copy handed over later replaces; this
  /// one stays.
  MqttRxMessage? lastLive(String topic) => _lastLive[topic];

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

  /// Topics of commands published through [publishRaw] (and [publish]), as
  /// they are sent.
  Stream<String> get commandsSent => _commandsSent.stream;

  /// Every message received on this connection's subscriptions.
  Stream<MqttRxMessage> get messages => _messages.stream;

  // Guarded status emit. After [dispose] every call becomes a no-op so a
  // late-firing reconnect timer or an async tail of an in-flight connect()
  // cannot crash with "Cannot add new events after calling close".
  void _emit(MqttStatus s) {
    if (_disposed || _status.isClosed) return;
    if (s != MqttStatus.connected) _noteDrop();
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
    _attemptNetwork = _network;
    _attemptStartedAt = _now();
    _log('attempt $attempt on ${_network?.name ?? 'unknown'}');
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
    if (!_old) return _race(attempt);

    for (final cand in endpointCandidates(config)) {
      final mc.MqttClient client;
      try {
        client = _buildClient(cand.host, cand.timeoutMs, _clientId);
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
      _log('trying ${cand.kind.name}');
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

      await _adopt(client, cand.kind);
      return;
    }

    // All candidates failed.
    if (attempt != _attempt) return;
    _lastFailure = _attemptFailure ?? FailureKind.unknown;
    _log('every address failed: ${_lastFailure!.name}');
    _emit(MqttStatus.error);
    _failWaiters();
    _scheduleReconnect();
  }

  /// [client] won the attempt on [kind]: it becomes the connection.
  Future<void> _adopt(mc.MqttClient client, MqttEndpoint kind) async {
    _client = client;
    // Only now wire the disconnect handler: calling client.disconnect() on a
    // *failed* candidate fires mqtt_client's onDisconnected (solicited)
    // while _userInitiatedDisconnect is false, which would otherwise
    // schedule a phantom reconnect during normal candidate fallback.
    client.onDisconnected = () => _onDisconnected(client);
    final connectionGeneration = ++_connectionGeneration;
    _lastError = null;
    _lastFailure = null;
    _lastActivity = _now();
    _connectedAt = _lastActivity;
    _droppedAt = null;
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
      e.failedGeneration = -1;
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
      e.failedGeneration = connectionGeneration;
      // An earlier acknowledgement on this connection no longer stands (a
      // page door that went away).
      e.ackedGeneration = -1;
      for (final w in e.ackWaiters) {
        if (!w.isCompleted) {
          w.completeError(StateError('subscription to $topic refused'));
        }
      }
      e.ackWaiters.clear();
    };
    _ackSub?.cancel();
    _ackSub = client.published?.listen((_) => _lastActivity = _now());
    final started = _attemptStartedAt;
    _log('connected: ${kind.name}'
        '${started == null ? '' : ' in ${_now().difference(started).inMilliseconds} ms'}');
    _emitEndpoint(kind);
    _watchForHome(kind);
    _backoffMs = _initialBackoffMs;
    await _updatesSub?.cancel();
    _updatesSub = client.updates?.listen(
      (events) => _onUpdates(events, connectionGeneration),
    );
    _followDoor(client);
    _subscribeSentAt.clear();
    for (final pattern in _subs.keys) {
      client.subscribe(pattern, mc.MqttQos.atLeastOnce);
      _subscribeSentAt[pattern] = _now();
    }
    _emit(MqttStatus.connected);
    _reconnectInProgress = false;
  }

  /// The broker's own addresses in order (local, then remote), with the
  /// relay racing them: it starts at once on mobile data, else when the
  /// broker's address hasn't taken a TCP connect within [relayGateMs], and
  /// at the latest when they all failed. Each candidate has its own client
  /// and id; the first to connect wins, and a later one is disconnected
  /// when its connect completes, before anything is wired to it.
  Future<void> _race(int attempt) async {
    final cands = endpointCandidates(config);
    final relay = cands.where((c) => c.kind == MqttEndpoint.relay).firstOrNull;
    final ladder = [
      for (final c in cands)
        if (c.kind != MqttEndpoint.relay) c,
    ];
    // The last connection is over; a late callback from it must not count.
    _client?.onDisconnected = null;
    _client = null;
    final race = _Race();
    var lanes = 1;
    void laneDone() {
      if (--lanes == 0) race.end();
    }

    var relayStarted = false;
    void startRelay() {
      // A dropped attempt ([reconnectLocal]) never starts the relay.
      if (relay == null || relayStarted || race.over || attempt != _attempt) return;
      relayStarted = true;
      lanes++;
      unawaited(_try(relay, attempt, race).whenComplete(laneDone));
    }

    unawaited(() async {
      try {
        for (final cand in ladder) {
          if (race.over) break;
          await _try(cand, attempt, race);
        }
        startRelay(); // nothing is skipped: after the broker's addresses
      } finally {
        laneDone();
      }
    }());
    Timer? gate;
    if (relay != null && ladder.isNotEmpty) {
      // On mobile data the home's own address can't answer, unless it is
      // one that answers from anywhere: that one keeps its head start.
      if (_relayAtOnce(_attemptNetwork) && _homeOnlyAtHome) {
        startRelay();
      } else {
        var tcpUp = false;
        final probe = _homeProbe;
        final at = homeTcpAddress(config);
        if (probe != null && at != null) {
          unawaited(probe(at.host, at.port).then((up) => tcpUp = up));
        }
        gate = Timer(const Duration(milliseconds: relayGateMs), () {
          if (!tcpUp) startRelay();
        });
      }
    }

    final won = await race.result;
    gate?.cancel();
    if (_disposed || attempt != _attempt || _userInitiatedDisconnect) {
      won?.client.disconnect();
      return;
    }
    final unsupported = race.unsupported;
    if (unsupported != null) {
      // Configuration mismatch (e.g. TCP requested in a browser) — not
      // transient, and every candidate shares the protocol, so abort
      // entirely without scheduling a reconnect.
      _lastError = unsupported.toString();
      _emit(MqttStatus.error);
      _failWaiters();
      return;
    }
    if (won != null) {
      _clientId = won.clientId;
      await _adopt(won.client, won.kind);
      return;
    }
    // All candidates failed: the local failure explains it best, and the
    // text is the last candidate's, as when they ran one after another.
    final failed = [
      for (final c in cands)
        if (race.failures[c.kind] != null) race.failures[c.kind]!,
    ];
    _lastError = failed.lastOrNull?.error;
    _lastFailure = failed.firstOrNull?.kind ?? FailureKind.unknown;
    _log('every address failed: ${_lastFailure!.name}');
    _emit(MqttStatus.error);
    _failWaiters();
    _scheduleReconnect();
  }

  static bool _relayAtOnce(NetworkKind? network) =>
      network == NetworkKind.mobile;

  /// One candidate's connect on its own client, reported to [race].
  Future<void> _try(MqttCandidate cand, int attempt, _Race race) async {
    final clientId = _clientIdOverride ?? _shortClientId(config.id);
    final mc.MqttClient client;
    try {
      client = _buildClient(cand.host, cand.timeoutMs, clientId);
    } on UnsupportedError catch (e) {
      race.unsupported = e;
      race.end();
      return;
    } catch (e) {
      race.fail(cand.kind, e.toString(), failureKindFromError(e));
      return; // transient build failure — the next candidate goes on
    }
    bool lost() =>
        _disposed || _userInitiatedDisconnect || attempt != _attempt || race.over;
    if (lost()) {
      client.disconnect();
      return;
    }
    _log('trying ${cand.kind.name}');
    // Fresh for each candidate: a remote try after a local TLS failure
    // starts clean (3.8.5).
    var sawBadCert = false;
    _watchCert(client, config, () => sawBadCert = true);
    try {
      // Hard wall on the whole connect: Socket.connect has no timeout (see
      // _connect).
      await connectAsV31(client, config.username, password)
          .timeout(Duration(milliseconds: cand.timeoutMs));
    } on TimeoutException catch (_) {
      client.disconnect();
      race.fail(cand.kind,
          'Connect timed out (${cand.timeoutMs} ms) for ${cand.host}', FailureKind.timedOut);
      return;
    } catch (e) {
      client.disconnect();
      race.fail(cand.kind, e.toString(), _failureOf(e, client, sawBadCert: sawBadCert));
      return;
    }
    if (client.connectionStatus?.state != mc.MqttConnectionState.connected) {
      client.disconnect();
      race.fail(cand.kind, 'Connect failed (no CONNACK)',
          _failureOf(null, client, sawBadCert: sawBadCert));
      return;
    }
    if (lost()) {
      client.disconnect(); // lost the race, or the attempt was abandoned
      return;
    }
    race.win((client: client, kind: cand.kind, clientId: clientId));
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
  /// or if the user explicitly disconnected. On a return to the app,
  /// [network] is the network read then; one that changed while away is
  /// handled as a change ([networkChanged]).
  void reconnectNow({NetworkKind? network}) {
    // Never asked to connect: the demo stays offline.
    if (_disposed || _userInitiatedDisconnect || _attempt == 0) return;
    if (network != null && !_old) {
      if (_network != null && network != _network) {
        networkChanged(network);
      } else {
        // Same network (also every pull of the notification shade): the
        // socket may still have died while the app was frozen, so a broker
        // is asked, but taps keep the keep-alive rule; a quiet healthy
        // home isn't replaced.
        _network = network;
        if (_status.value == MqttStatus.connected && _canProbe) {
          unawaited(_checkAlive());
        }
      }
    }
    unawaited(ensureConnected());
    // Back in the foreground: the hub's clock may have moved (§3.3).
    _hubClock?.reping();
  }

  /// The network read at a shortcut tap: the first one is taken as it is,
  /// a different one later is a change.
  void noteNetwork(NetworkKind kind) {
    if (_network == null) {
      _network = kind;
      // Offline at launch, a network by the time it's first heard: retry
      // now instead of waiting out the backoff.
      if (!_old &&
          kind != NetworkKind.none &&
          _attempt > 0 &&
          !_connectInFlight &&
          _status.value != MqttStatus.connected) {
        reconnectNow();
      }
    } else if (kind != _network) {
      networkChanged(kind);
    }
  }

  /// The phone moved to another kind of network (NetworkWatcher, debounced;
  /// [since] is when its first event arrived). Nothing waits for a socket
  /// error or the keep-alive: an attempt planned for the old network starts
  /// over, a pending backoff is skipped, a relay or remote connection
  /// reconnects (its socket was on the old network), and a local one is
  /// checked ([checkConnection]).
  void networkChanged(NetworkKind kind, {DateTime? since}) {
    final before = _network;
    _network = kind;
    _networkAt = _now();
    _log('network ${before?.name ?? 'unknown'} -> ${kind.name}');
    if (_old) return;
    _afterNetworkEvent(kind, since: since ?? _now(), changed: true);
  }

  /// The network flapped and came back as the same kind (e.g. home Wi-Fi to
  /// a car's hotspot): the connection is checked as after a change.
  void checkConnection() {
    final kind = _network;
    if (_old || kind == null) return;
    _networkAt = _now();
    _afterNetworkEvent(kind, since: _now(), changed: false);
  }

  void _afterNetworkEvent(
    NetworkKind kind, {
    required DateTime since,
    required bool changed,
  }) {
    // Never asked to connect (the demo), or no network to try.
    if (_disposed || _userInitiatedDisconnect || _attempt == 0) return;
    if (kind == NetworkKind.none) return;
    _backoffMs = _initialBackoffMs;
    if (_connectInFlight) {
      // An attempt that started after the change (Android's socket loss
      // usually starts one before the debounce ends) is left to finish, and
      // so is one whose plan the new network doesn't change.
      final started = _attemptStartedAt;
      if (!changed || started == null || !started.isBefore(since)) return;
      if (_relayAtOnce(_attemptNetwork) == _relayAtOnce(kind) ||
          !_racesRelay) {
        return;
      }
      _log('attempt $_attempt abandoned: planned for '
          '${_attemptNetwork?.name ?? 'unknown'}');
      _attempt++; // the old attempt bails at its next step
      _connectInFlight = false;
      _hungTimer?.cancel();
      unawaited(connect());
      return;
    }
    if (_status.value != MqttStatus.connected) {
      unawaited(ensureConnected()); // waiting out a backoff: go now
      return;
    }
    final endpoint = _endpoint.valueOrNull;
    if (endpoint == MqttEndpoint.relay || endpoint == MqttEndpoint.remote) {
      _log('reconnecting from ${endpoint!.name}');
      _dropDeadConnection();
      unawaited(ensureConnected());
      if (endpoint == MqttEndpoint.relay &&
          kind == NetworkKind.wifiOrEthernet) {
        _probeHomeSoon();
      }
      return;
    }
    unawaited(_checkAlive());
  }

  /// Whether the relay can race the broker's own addresses.
  bool get _racesRelay {
    final cands = endpointCandidates(config);
    return cands.any((c) => c.kind == MqttEndpoint.relay) &&
        cands.any((c) => c.kind != MqttEndpoint.relay);
  }

  /// How long the broker has to acknowledge the probe in [_checkAlive].
  static const aliveWithin = Duration(seconds: 2);

  /// Whether [_acked] can ask the broker itself: a real broker reached
  /// directly (the relay seals every publish into a command).
  bool get _canProbe {
    final endpoint = _endpoint.valueOrNull;
    return !config.notBroker &&
        (endpoint == MqttEndpoint.local || endpoint == MqttEndpoint.remote);
  }

  /// A local connection after a network event: a real broker must
  /// acknowledge a QoS 1 probe [within]; a Home Assistant or
  /// Zigbee2MQTT-page connection must have spoken in the last 5 s. Else it's
  /// dropped and replaced now. One check at a time; true when alive.
  Future<bool> _checkAlive({Duration within = aliveWithin}) =>
      _aliveCheck ??= _runAliveCheck(within).whenComplete(
        () => _aliveCheck = null,
      );

  Future<bool> _runAliveCheck(Duration within) async {
    final client = _client;
    if (client == null) return false;
    final alive = config.notBroker
        ? !_isStale(const Duration(seconds: 5))
        : await _acked(client, within);
    _log('local check: ${alive ? 'alive' : 'dead'}');
    if (alive) return true;
    if (!_disposed &&
        identical(client, _client) &&
        _status.value == MqttStatus.connected) {
      _dropDeadConnection();
      unawaited(ensureConnected());
    }
    return false;
  }

  /// Publishes an empty, non-retained QoS 1 message to
  /// `zigdash/probe/<clientId>` and waits for the broker's PUBACK. A broker
  /// whose ACL closes the client on a denied publish (HiveMQ, VerneMQ,
  /// aedes) just reconnects; Mosquitto acknowledges it either way.
  Future<bool> _acked(mc.MqttClient client, Duration within) async {
    final published = client.published;
    if (published == null) return !_isStale(const Duration(seconds: 5));
    final topic = 'zigdash/probe/$_clientId';
    final acked = Completer<bool>();
    final sub = published.listen((m) {
      if (m.variableHeader?.topicName == topic && !acked.isCompleted) {
        acked.complete(true);
      }
    });
    final timer = Timer(within, () {
      if (!acked.isCompleted) acked.complete(false);
    });
    try {
      client.publishMessage(topic, mc.MqttQos.atLeastOnce, typed.Uint8Buffer());
    } catch (_) {
      if (!acked.isCompleted) acked.complete(false); // the socket is gone
    }
    final ok = await acked.future;
    timer.cancel();
    unawaited(sub.cancel());
    return ok;
  }

  /// How long a control tap lets the connection have been silent: 5 s for
  /// 30 s after a network change or a return to the app, else the
  /// keep-alive rule (a quiet healthy home is often silent for longer, and
  /// replacing it would cost a reconnect and the retained burst).
  Duration? get tapSilence {
    final at = _networkAt;
    if (at == null || _now().difference(at) > const Duration(seconds: 30)) {
      return null;
    }
    return const Duration(seconds: 5);
  }

  /// For an in-app control tap: waits up to 4 s for a working connection
  /// instead of refusing while reconnecting.
  Future<bool> readyForTap() async {
    // The demo: nothing to connect to, and nothing to wait for.
    if (hasPretendHub) return takesCommands;
    // Never asked to connect.
    if (_old || _attempt == 0) return isConnected;
    final sw = Stopwatch()..start();
    final ok = await _readyForTap().timeout(
      const Duration(seconds: 4),
      onTimeout: () => false,
    );
    _log('tap ${ok ? 'sent' : 'refused'} after ${sw.elapsedMilliseconds} ms');
    return ok;
  }

  Future<bool> _readyForTap() async {
    // A check in flight (after a network event or a return to the app)
    // decides first: the socket may be the dead one.
    final checking = _aliveCheck;
    if (checking != null) await checking;
    if (isConnected) {
      final silence = tapSilence;
      if (silence == null) {
        // The keep-alive rule. A Zigbee2MQTT page has no keep-alive, so
        // its silence says nothing about the socket; through the relay a
        // page home is checked like any other.
        final page =
            config.viaZ2mPage && activeEndpoint != MqttEndpoint.relay;
        if (page || !_isStale()) return true;
      } else if (!_isStale(silence)) {
        return true;
      } else if (_canProbe) {
        // Quiet just after a change: ask the broker rather than replace a
        // healthy connection (a reconnect costs the retained burst).
        if (await _checkAlive(within: const Duration(seconds: 1))) {
          return true;
        }
      }
    }
    return ensureConnected(
      timeout: const Duration(seconds: 4),
      maxSilence: tapSilence,
    );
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

  /// How long [reconnectLocal] waits between two tries of the broker.
  static const localRetryEvery = Duration(seconds: 1);

  /// Drops whatever connection there is (the relay, a half-open socket)
  /// and connects to the broker's own address only, trying again until
  /// [timeout]: after the login changed, or the broker restarted (People's
  /// broker-login guide). The relay can't win, as it could in [connect].
  /// True once connected locally. False at once when disposed or
  /// disconnected by the user; else after [timeout], or at once when the
  /// broker refuses the login ([lastFailure] [FailureKind.loginRejected]).
  /// On failure the usual reconnect is scheduled, so the home never stays
  /// disconnected.
  Future<bool> reconnectLocal(Duration timeout) async {
    if (_disposed || _userInitiatedDisconnect) return false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _hungTimer?.cancel();
    _attemptHung = false;
    _homeProbeTimer?.cancel();
    _homeProbeTimer = null;
    for (final t in _homeProbeSoon) {
      t.cancel();
    }
    _homeProbeSoon = const [];
    // An attempt in flight (a race the relay could win) is dropped.
    final attempt = ++_attempt;
    _connectInFlight = true;
    _attemptStartedAt = _now();
    _attemptNetwork = _network;
    _log('attempt $attempt: local only');
    final old = _client;
    _client = null;
    _updatesSub?.cancel();
    _updatesSub = null;
    old?.onDisconnected = null;
    old?.disconnect();
    _reconnectInProgress = true;
    _emitEndpoint(null);
    _emit(MqttStatus.reconnecting);

    final cand = endpointCandidates(config)
            .where((c) => c.kind == MqttEndpoint.local)
            .firstOrNull ??
        (kind: MqttEndpoint.local, host: config.host, timeoutMs: standardConnectTimeoutMs);
    // A slow hub broker takes more than the short LAN probe.
    final tryMs = max(cand.timeoutMs, standardConnectTimeoutMs);
    final deadline = Completer<void>();
    final deadlineTimer = Timer(timeout, () {
      if (!deadline.isCompleted) deadline.complete();
    });
    bool lost() => _disposed || _userInitiatedDisconnect || attempt != _attempt;
    try {
      while (true) {
        final clientId = _clientIdOverride ?? _shortClientId(config.id);
        mc.MqttClient? client;
        FailureKind failure;
        try {
          client = _buildClient(cand.host, tryMs, clientId);
          var sawBadCert = false;
          _watchCert(client, config, () => sawBadCert = true);
          Object? error;
          final tried = client;
          // Set once this try is given up without adopting the client: a
          // socket still connecting then (the deadline won) is closed when
          // it lands, so no live session is left behind.
          var abandoned = false;
          final raw = connectAsV31(tried, config.username, password);
          // On the raw connect, not the timed one: a socket landing after
          // tryMs is closed too.
          unawaited(raw.then<void>((_) {
            if (abandoned) tried.disconnect();
          }, onError: (Object _) {
            if (abandoned) tried.disconnect();
          }));
          final connecting = raw
              .timeout(Duration(milliseconds: tryMs))
              .then((_) => true, onError: (Object e) {
            error = e;
            return false;
          });
          final done = await Future.any([connecting, deadline.future.then((_) => false)]);
          if (lost()) {
            abandoned = true;
            tried.disconnect();
            return false;
          }
          if (done && tried.connectionStatus?.state == mc.MqttConnectionState.connected) {
            _clientId = clientId;
            await _adopt(tried, MqttEndpoint.local);
            // A disconnect, dispose or newer attempt during the adopt wins.
            return !lost();
          }
          abandoned = true;
          failure = error is TimeoutException || (error == null && !done)
              ? FailureKind.timedOut
              : _failureOf(error, client, sawBadCert: sawBadCert);
          _lastError = error?.toString() ?? 'Connect failed (no CONNACK)';
          client.disconnect();
        } on UnsupportedError catch (e) {
          // Configuration mismatch (e.g. TCP in a browser): not transient.
          _lastError = e.toString();
          _lastFailure = FailureKind.unknown;
          _emit(MqttStatus.error);
          _failWaiters();
          return false;
        } catch (e) {
          client?.disconnect();
          _lastError = e.toString();
          failure = failureKindFromError(e);
        }
        // This try's failure, not the first one's.
        _lastFailure = failure;
        if (failure == FailureKind.loginRejected || deadline.isCompleted) break;
        await Future.any([Future<void>.delayed(localRetryEvery), deadline.future]);
        if (lost()) return false;
        if (deadline.isCompleted) break;
      }
      if (lost()) return false;
      _log('local only failed: ${_lastFailure?.name}');
      _emit(MqttStatus.error);
      _failWaiters();
      _scheduleReconnect();
      return false;
    } finally {
      deadlineTimer.cancel();
      if (attempt == _attempt) _connectInFlight = false;
    }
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
    for (final t in _homeProbeSoon) {
      t.cancel();
    }
    _disposed = true;
    _answering?.cancel();
    _answering = null;
    _answers.clear();
    _hubClock?.dispose();
    _hungTimer?.cancel();
    _ackSub?.cancel();
    unawaited(_doorSub?.cancel());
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
    await _door.close();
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
      // Unless this connection refused it: then it is asked again.
      if (pending.failedGeneration == _connectionGeneration) {
        pending.failedGeneration = -1;
        final client = _client;
        if (client?.connectionStatus?.state ==
            mc.MqttConnectionState.connected) {
          try {
            client!.subscribe(pattern, mc.MqttQos.atLeastOnce);
            _subscribeSentAt[pattern] = _now();
          } catch (_) {}
        }
      }
    }
    var entry = _subs[pattern];
    if (entry != null &&
        entry.refs > 0 &&
        entry.failedGeneration == _connectionGeneration &&
        pageDoor != null &&
        PageDoorTopics.isHistoryRecord(pattern)) {
      // Over the page a day of History is read once, by a get: one whose
      // get failed and is still held by another view is asked again for
      // whoever comes now, instead of answering with the old refusal.
      final client = _client;
      if (client?.connectionStatus?.state == mc.MqttConnectionState.connected) {
        entry.failedGeneration = -1;
        try {
          client!.subscribe(pattern, mc.MqttQos.atLeastOnce);
          _subscribeSentAt[pattern] = _now();
        } catch (_) {}
      }
    }
    if (entry == null) {
      // In the map before the SUBSCRIBE: the relay acknowledges it at once,
      // inside client.subscribe, and the SUBACK must find its entry.
      final e = entry = _subs[pattern] = _SubEntry(pattern);
      final client = _client;
      if (client?.connectionStatus?.state == mc.MqttConnectionState.connected) {
        try {
          client!.subscribe(pattern, mc.MqttQos.atLeastOnce);
          _subscribeSentAt[pattern] = _now();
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
    if (isConnected && e.failedGeneration == _connectionGeneration) {
      return Future<void>.error(
        StateError('subscription to $pattern refused'),
      );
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
    void drop() {
      if (_subs[pattern] != e || e.refs > 0) return;
      final client = _client;
      if (client?.connectionStatus?.state == mc.MqttConnectionState.connected) {
        sendUnsubscribe(client!, pattern);
      }
      e.subject.close();
      e.ackWaiters.clear();
      _subs.remove(pattern);
      _subscribeSentAt.remove(pattern);
    }

    // Nothing to keep warm: a refused subscription, and on a page home a
    // day of History (read once by a get), go at once, so the next
    // subscribe asks again (docs/design/plus-all-z2m.md §2b). Asked of the
    // home, not of the connection: a view that gave up while the page was
    // away must leave nothing for the reconnect to read.
    if (e.failedGeneration == _connectionGeneration ||
        (config.viaZ2mPage && PageDoorTopics.isHistoryRecord(pattern))) {
      e.release = null;
      drop();
      return;
    }
    e.release = Timer(releaseGrace, drop);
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
  /// included, runs under [useProtocolRules]. Also People's broker check.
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

  /// Publishes [value] using [template], substituting `{value}` with
  /// [value]'s string form. Only for a tile's own template (a slider, a
  /// cover's position, a text input); a finished payload goes through
  /// [publishRaw], so a `{value}` inside it arrives as it is.
  void publish(
    String topic,
    String template,
    Object value, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) =>
      publishRaw(topic, template.replaceAll('{value}', value.toString()),
          qos: qos, retain: retain);

  /// Publishes [payload] exactly as given (docs/design/automation-reliability.md
  /// 1.1): the Engine's code, alert texts and names may hold `{value}`.
  void publishRaw(
    String topic,
    String payload, {
    mc.MqttQos qos = mc.MqttQos.atLeastOnce,
    bool retain = false,
  }) {
    final pretendHub = _pretendHub;
    if (pretendHub != null) return _pretend(pretendHub, topic, payload);
    final client = _client;
    if (client == null ||
        client.connectionStatus?.state != mc.MqttConnectionState.connected) {
      return;
    }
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

  /// The pretend hub's answers on their way to the subscribers.
  final _answers = <MqttRxMessage>[];
  Timer? _answering;

  /// Asks [hub] at once and hands its answers out in the next turn of the
  /// event loop, as a socket would: a screen that sends first and listens a
  /// moment later (the scene form) would miss an answer given inside the
  /// send. Only subscribers hear them: [commandsSent] and [messages] are
  /// how the app counts and saves what real homes do.
  void _pretend(PretendHub hub, String topic, String payload) {
    if (_disposed) return;
    try {
      _answers.addAll(hub(topic, payload, _now()).toList());
    } catch (e) {
      // As a failed publish: the command is lost, the app goes on.
      // ignore: avoid_print
      print('[MqttManager] the pretend hub failed for topic "$topic": $e');
    }
    if (_answers.isEmpty) return;
    _answering ??= Timer(Duration.zero, () {
      _answering = null;
      final answers = _answers.toList();
      _answers.clear();
      for (final m in answers) {
        _fanOut(m, pretend: true);
      }
    });
  }

  mc.MqttClient _buildClient(String host, int timeoutMs, String clientId) {
    final client = _clientFactory(config, clientId, host: host);
    // Through the relay every command is sealed in hub time once known:
    // each relay candidate gets it before it connects.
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
        .withClientIdentifier(clientId)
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

  /// [pretend]: an answer of the demo's pretend hub, which [messages]
  /// doesn't hear of ([_pretend]).
  void _fanOut(MqttRxMessage message, {bool pretend = false}) {
    _lastKnown.remove(message.topic);
    _latest[message.topic] = message;
    if (!message.retained && message.connectionGeneration >= 0) {
      _lastLive[message.topic] = message;
    }
    if (!pretend && !_messages.isClosed) _messages.add(message);
    for (final entry in _subs.values) {
      if (topicMatches(entry.pattern, message.topic)) {
        entry.subject.add(message);
      }
    }
  }
}

typedef _Winner = ({mc.MqttClient client, MqttEndpoint kind, String clientId});

/// One connect attempt's candidates racing ([MqttManager._race]).
class _Race {
  final _result = Completer<_Winner?>();
  Future<_Winner?> get result => _result.future;
  bool get over => _result.isCompleted;

  final failures = <MqttEndpoint, ({String error, FailureKind kind})>{};
  UnsupportedError? unsupported;

  void fail(MqttEndpoint kind, String error, FailureKind failure) =>
      failures[kind] = (error: error, kind: failure);

  void win(_Winner winner) {
    if (!over) _result.complete(winner);
  }

  /// Every candidate is done without a winner.
  void end() {
    if (!over) _result.complete(null);
  }
}
